"use client";

import { useQuery } from "@tanstack/react-query";
import { AlertTriangle, CalendarRange, ClipboardList, ShieldAlert } from "lucide-react";

import { AlertsTable } from "@/components/alerts-table";
import { PendingPrList } from "@/components/pending-pr-list";
import { PlaceholderCapabilityCard } from "@/components/placeholder-capability-card";
import { ErrorState, LoadingState } from "@/components/section-state";
import { SkuWarningCard } from "@/components/sku-warning-card";
import { StatusCard } from "@/components/status-card";
import { SupplierReliabilityCard } from "@/components/supplier-reliability-card";
import { getPurchaseRequests, getSeasonalPlan, getSkuAlerts, getSkuWarnings, getSupplierReliability } from "@/lib/api/procurement";
import type { PurchaseRequestRecord } from "@/lib/api/types";
import { decisionThresholds } from "@/lib/config";
import { usePurchaseRequests } from "@/lib/pr-store";
import { formatInteger, formatNumber, getErrorMessage } from "@/lib/utils";

export default function DashboardPage() {
  const fallbackRequests = usePurchaseRequests();
  const { data, isLoading, error } = useQuery({
    queryKey: ["sku-alerts", decisionThresholds.minLastingMonths, decisionThresholds.maxFailureRate],
    queryFn: () => getSkuAlerts()
  });
  const purchaseRequestQuery = useQuery({
    queryKey: ["purchase-requests", "dashboard"],
    queryFn: () => getPurchaseRequests({ limit: 100 })
  });
  const supplierReliabilityQuery = useQuery({
    queryKey: ["supplier-reliability", 10],
    queryFn: () => getSupplierReliability(10)
  });
  const warningQuery = useQuery({
    queryKey: [
      "sku-warnings",
      decisionThresholds.obsoleteDays,
      decisionThresholds.slowMoverDays,
      decisionThresholds.minLastingMonths,
      decisionThresholds.maxFailureRate,
      decisionThresholds.overstockMonths,
      8
    ],
    queryFn: () =>
      getSkuWarnings({
        obsoleteDays: decisionThresholds.obsoleteDays,
        slowDays: decisionThresholds.slowMoverDays,
        minLasting: decisionThresholds.minLastingMonths,
        maxFailure: decisionThresholds.maxFailureRate,
        overstockMonths: decisionThresholds.overstockMonths,
        limit: 8
      })
  });
  const alerts = data?.items ?? [];
  const seasonalSkuId = alerts[0]?.skuId ?? null;
  const seasonalSummaryQuery = useQuery({
    queryKey: ["dashboard-seasonal-summary", seasonalSkuId, 90, 3],
    queryFn: () =>
      getSeasonalPlan(seasonalSkuId!, {
        horizonDays: 90,
        targetCoverMonths: 3
      }),
    enabled: Boolean(seasonalSkuId)
  });

  const requestRecords = purchaseRequestQuery.isError ? fallbackRequests : purchaseRequestQuery.data?.items ?? [];
  const pendingRequests = requestRecords.filter((item) => item.status === "PENDING").slice(0, 12);
  const latestRequestBySku = buildLatestRequestBySku(requestRecords);
  const lowCoverageCount = alerts.filter(
    (item) => item.stockLasting3m !== null && item.stockLasting3m < decisionThresholds.minLastingMonths
  ).length;
  const highFailureCount = alerts.filter(
    (item) => item.failureRate12m !== null && item.failureRate12m > decisionThresholds.maxFailureRate
  ).length;
  const seasonalPlan = seasonalSummaryQuery.data;
  const leadEvent = seasonalPlan?.matchedEvents[0] ?? null;
  const seasonalValue = seasonalSummaryQuery.isLoading
    ? "..."
    : seasonalPlan
      ? `${formatNumber(seasonalPlan.upliftFactor, 2)}x`
      : "--";
  const seasonalDescription = seasonalSummaryQuery.isLoading
    ? "Loading seasonal uplift summary for the highest-priority risk SKU."
    : seasonalSummaryQuery.isError
      ? `Seasonal summary unavailable: ${getErrorMessage(seasonalSummaryQuery.error)}`
      : seasonalPlan
        ? leadEvent
          ? `${leadEvent.eventName} for ${seasonalPlan.skuId}. ${formatInteger(seasonalPlan.recommendedQty)} units recommended in the current horizon.`
          : `No upcoming uplift for ${seasonalPlan.skuId} in the current horizon. Baseline recommendation is ${formatInteger(
              seasonalPlan.recommendedQty
            )} units.`
        : "Seasonal summary is waiting for the live alert list.";

  return (
    <div className="space-y-6">
      <section className="grid gap-4 xl:grid-cols-4 md:grid-cols-2">
        <StatusCard
          label="Low coverage count"
          value={String(lowCoverageCount)}
          description={`Live alerts breaching the ${decisionThresholds.minLastingMonths}-month stock lasting threshold.`}
          tone="critical"
          icon={<AlertTriangle className="h-5 w-5" />}
        />
        <StatusCard
          label="High failure count"
          value={String(highFailureCount)}
          description={`Risk SKUs where the 12-month failure rate is above ${(decisionThresholds.maxFailureRate * 100).toFixed(1)}%.`}
          tone="watch"
          icon={<ShieldAlert className="h-5 w-5" />}
        />
        <StatusCard
          label="Pending PR count"
          value={String(pendingRequests.length)}
          description="Pending purchase requests from the live backend, with local cache as fallback."
          tone="success"
          icon={<ClipboardList className="h-5 w-5" />}
        />
        <StatusCard
          label="Seasonal summary"
          value={seasonalValue}
          description={seasonalDescription}
          tone={leadEvent ? "watch" : "default"}
          icon={<CalendarRange className="h-5 w-5" />}
        />
      </section>

      <div className="grid gap-6 xl:grid-cols-[65fr_35fr]">
        <div className="min-w-0">
          {isLoading ? (
            <LoadingState title="Loading live risk alerts" description="The dashboard is waiting for Azure Function data." />
          ) : error ? (
            <ErrorState title="Unable to load live alerts" description={getErrorMessage(error)} />
          ) : (
            <AlertsTable
              alerts={alerts}
              title="Risk SKU Table"
              description="Live Azure Function output using Total Stock / AMS plus quality feedback from service tickets."
              latestRequestBySku={latestRequestBySku}
            />
          )}
        </div>

        <div className="min-w-0">
          <PendingPrList
            requests={pendingRequests}
            title="Pending PR Quick List"
            description=""
          />
        </div>
      </div>

      <div className="grid gap-6 xl:grid-cols-[65fr_35fr]">
        <div className="min-w-0">
          {warningQuery.isLoading ? (
            <LoadingState
              title="Loading warning engine"
              description="Querying live obsolete, slow mover, overstock, stockout, and quality signals from Azure Functions."
            />
          ) : warningQuery.isError ? (
            <PlaceholderCapabilityCard
              title="Obsolete and early warning engine"
              description={`The new warning endpoint did not return successfully yet. Error: ${getErrorMessage(
                warningQuery.error
              )}`}
              requiredEndpoint="GET /api/sku/warnings"
            />
          ) : (
            <SkuWarningCard warnings={warningQuery.data?.items ?? []} />
          )}
        </div>

        <div className="min-w-0">
          {supplierReliabilityQuery.isLoading ? (
            <LoadingState
              title="Loading supplier reliability"
              description="Querying the live vw_supplier_reliability view through Azure Functions."
            />
          ) : supplierReliabilityQuery.isError ? (
            <PlaceholderCapabilityCard
              title="Supplier reliability scorecard"
              description={`The new supplier reliability endpoint did not return successfully yet. Error: ${getErrorMessage(
                supplierReliabilityQuery.error
              )}`}
              requiredEndpoint="GET /api/suppliers/reliability"
            />
          ) : (
            <SupplierReliabilityCard suppliers={supplierReliabilityQuery.data?.items ?? []} />
          )}
        </div>
      </div>
    </div>
  );
}

function buildLatestRequestBySku(records: PurchaseRequestRecord[]) {
  const map = new Map<string, Pick<PurchaseRequestRecord, "prId" | "status">>();
  const sorted = [...records].sort((left, right) => Date.parse(right.createdAt) - Date.parse(left.createdAt));

  for (const record of sorted) {
    if (!map.has(record.skuId)) {
      map.set(record.skuId, {
        prId: record.prId,
        status: record.status
      });
    }
  }

  return map;
}
