"use client";

import { useEffect, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";

import { AlertsTable } from "@/components/alerts-table";
import { PendingSkuActionsTable } from "@/components/pending-sku-actions-table";
import { EmptyState, ErrorState, LoadingState } from "@/components/section-state";
import { Card } from "@/components/ui/card";
import { deletePurchaseRequest, getPurchaseRequests, getSkuAlerts } from "@/lib/api/procurement";
import { decisionThresholds } from "@/lib/config";
import { removePurchaseRequest, usePurchaseRequests } from "@/lib/pr-store";
import type { PurchaseRequestRecord, SkuAlert } from "@/lib/api/types";
import { getErrorMessage } from "@/lib/utils";

export default function SkuListPage() {
  const pageSize = 15;
  const queryClient = useQueryClient();
  const fallbackRequests = usePurchaseRequests();
  const [category, setCategory] = useState("ALL");
  const [supplier, setSupplier] = useState("ALL");
  const [riskType, setRiskType] = useState("ALL");
  const [sortBy, setSortBy] = useState("lasting-asc");
  const [page, setPage] = useState(1);

  const { data, isLoading, error } = useQuery({
    queryKey: ["sku-alerts", decisionThresholds.minLastingMonths, decisionThresholds.maxFailureRate],
    queryFn: () => getSkuAlerts()
  });
  const pendingPrQuery = useQuery({
    queryKey: ["purchase-requests", "skus", "PENDING"],
    queryFn: () => getPurchaseRequests({ status: "PENDING", limit: 100 })
  });

  const deleteMutation = useMutation({
    mutationFn: deletePurchaseRequest,
    onSuccess: ({ prId }) => {
      removePurchaseRequest(prId);
      queryClient.invalidateQueries({ queryKey: ["purchase-requests"] });
      toast.success(`PR ${prId} deleted`, {
        description: "The pending PR was removed. You can now create a new request for that SKU."
      });
    },
    onError: (mutationError) => {
      toast.error("Failed to delete PR", {
        description: getErrorMessage(mutationError)
      });
    }
  });

  const alerts = data?.items ?? [];
  const fallbackPendingRecords = fallbackRequests.filter((item) => item.status === "PENDING");
  const pendingRecords = pendingPrQuery.isError ? fallbackPendingRecords : pendingPrQuery.data?.items ?? [];
  const categories = ["ALL", ...new Set(alerts.map((item) => item.category))];
  const suppliers = ["ALL", ...new Set(alerts.map((item) => item.supplierId))];

  const filtered = alerts
    .filter((item) => (category === "ALL" ? true : item.category === category))
    .filter((item) => (supplier === "ALL" ? true : item.supplierId === supplier))
    .filter((item) => (riskType === "ALL" ? true : item.riskType === riskType))
    .sort((left, right) => sortAlerts(left, right, sortBy));
  const pendingBySku = new Map(pendingRecords.map((item) => [item.skuId, item]));
  const pendingAlertItems = filtered
    .filter((item) => pendingBySku.has(item.skuId))
    .map((alert) => ({
      alert,
      record: pendingBySku.get(alert.skuId)!
    }));
  const availableAlerts = filtered.filter((item) => !pendingBySku.has(item.skuId));
  const totalPages = Math.max(1, Math.ceil(availableAlerts.length / pageSize));
  const pageStart = (page - 1) * pageSize;
  const paginatedAlerts = availableAlerts.slice(pageStart, pageStart + pageSize);

  useEffect(() => {
    setPage(1);
  }, [category, supplier, riskType, sortBy]);

  useEffect(() => {
    if (page > totalPages) {
      setPage(totalPages);
    }
  }, [page, totalPages]);

  const handleDeletePending = async (record: PurchaseRequestRecord) => {
    const confirmed = window.confirm(
      `Delete pending PR #${record.prId} for ${record.skuId}? This will remove the current pending record.`
    );

    if (!confirmed) {
      return;
    }

    await deleteMutation.mutateAsync(record.prId);
  };

  return (
    <div className="space-y-6">
      <Card className="rounded-[28px]">
        <div className="grid gap-4 lg:grid-cols-4">
          <FilterSelect label="Category" value={category} onChange={setCategory} options={categories} />
          <FilterSelect label="Supplier" value={supplier} onChange={setSupplier} options={suppliers} />
          <FilterSelect
            label="Risk Type"
            value={riskType}
            onChange={setRiskType}
            options={["ALL", "LOW_COVERAGE", "HIGH_FAILURE", "DUAL", "WATCH"]}
          />
          <FilterSelect
            label="Sort"
            value={sortBy}
            onChange={setSortBy}
            options={["lasting-asc", "lasting-desc", "failure-desc"]}
            optionLabels={{
              "lasting-asc": "Stock lasting 3M asc",
              "lasting-desc": "Stock lasting 3M desc",
              "failure-desc": "Failure rate 12M desc"
            }}
          />
        </div>
      </Card>

      {isLoading ? (
        <LoadingState title="Loading SKU alerts" description="This page reuses the live risk list and adds client-side filtering." />
      ) : error ? (
        <ErrorState title="Unable to load SKU list" description={getErrorMessage(error)} />
      ) : filtered.length === 0 ? (
        <EmptyState
          title="No SKU matches the current filter"
          description="Reset one or more filter values to see the live alert list again."
        />
      ) : (
        <div className="space-y-6">
          {pendingPrQuery.isError ? (
            <Card className="rounded-[28px] border border-amber-200 bg-amber-50">
              <div className="text-sm leading-6 text-amber-900">
                Live pending PRs could not be loaded, so this section is temporarily using local fallback records instead. Error:{" "}
                {getErrorMessage(pendingPrQuery.error)}
              </div>
            </Card>
          ) : null}

          {pendingAlertItems.length > 0 ? (
            <PendingSkuActionsTable
              items={pendingAlertItems}
              deletingPrId={deleteMutation.isPending ? deleteMutation.variables ?? null : null}
              onDelete={(record) => void handleDeletePending(record)}
            />
          ) : null}

          {availableAlerts.length > 0 ? (
            <div className="space-y-4">
              <AlertsTable
                alerts={paginatedAlerts}
                title="SKU List"
                description="Live alerts that do not already have a pending PR. Pending SKUs are separated above to avoid duplicate PR creation."
                scrollBody={false}
              />

              <Card className="rounded-[24px] px-5 py-4">
                <div className="flex flex-col gap-3 text-sm text-slate-600 sm:flex-row sm:items-center sm:justify-between">
                  <div>
                    Showing {availableAlerts.length === 0 ? 0 : pageStart + 1}-{Math.min(pageStart + pageSize, availableAlerts.length)} of{" "}
                    {availableAlerts.length} SKU alerts
                  </div>

                  <div className="flex items-center gap-3">
                    <span className="text-xs uppercase tracking-[0.18em] text-slate-500">
                      Page {page} / {totalPages}
                    </span>
                    <button
                      type="button"
                      onClick={() => setPage((current) => Math.max(1, current - 1))}
                      disabled={page === 1}
                      className="rounded-full border border-slate-200 px-4 py-2 text-sm font-medium text-slate-700 transition hover:border-chrome-300 hover:text-chrome-900 disabled:cursor-not-allowed disabled:opacity-40"
                    >
                      Previous
                    </button>
                    <button
                      type="button"
                      onClick={() => setPage((current) => Math.min(totalPages, current + 1))}
                      disabled={page === totalPages}
                      className="rounded-full border border-slate-200 px-4 py-2 text-sm font-medium text-slate-700 transition hover:border-chrome-300 hover:text-chrome-900 disabled:cursor-not-allowed disabled:opacity-40"
                    >
                      Next
                    </button>
                  </div>
                </div>
              </Card>
            </div>
          ) : (
            <EmptyState
              title="All matching alert SKUs already have pending PRs"
              description="Use the pending section above to edit or delete the existing requests before creating new ones."
            />
          )}
        </div>
      )}
    </div>
  );
}

function FilterSelect({
  label,
  value,
  onChange,
  options,
  optionLabels
}: {
  label: string;
  value: string;
  onChange: (value: string) => void;
  options: string[];
  optionLabels?: Record<string, string>;
}) {
  return (
    <label className="block">
      <div className="mb-2 text-xs uppercase tracking-[0.2em] text-slate-500">{label}</div>
      <select
        value={value}
        onChange={(event) => onChange(event.target.value)}
        className="w-full rounded-2xl border border-slate-200 bg-white px-4 py-3 text-sm text-slate-900 outline-none focus:border-chrome-500 focus:ring-2 focus:ring-chrome-100"
      >
        {options.map((option) => (
          <option key={option} value={option}>
            {optionLabels?.[option] ?? option}
          </option>
        ))}
      </select>
    </label>
  );
}

function sortAlerts(left: SkuAlert, right: SkuAlert, mode: string) {
  if (mode === "lasting-desc") {
    return (right.stockLasting3m ?? -1) - (left.stockLasting3m ?? -1);
  }

  if (mode === "failure-desc") {
    return (right.failureRate12m ?? -1) - (left.failureRate12m ?? -1);
  }

  return (left.stockLasting3m ?? Number.POSITIVE_INFINITY) - (right.stockLasting3m ?? Number.POSITIVE_INFINITY);
}
