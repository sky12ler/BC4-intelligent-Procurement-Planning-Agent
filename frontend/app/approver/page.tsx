"use client";

import { ReactNode, useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { CheckCircle2, ClipboardCheck, Mail, XCircle } from "lucide-react";
import { toast } from "sonner";

import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { EmptyState, ErrorState } from "@/components/section-state";
import { getPurchaseRequests, getSkuMetrics, updatePurchaseRequest } from "@/lib/api/procurement";
import {
  buildApprovalDraftEmail,
  buildMailtoHref,
  type DraftEmailPayload,
  resolveAuthorityRoute,
  serializeDraftEmail
} from "@/lib/authority-routing";
import { MANAGER_SESSION_COOKIE, publicConfig } from "@/lib/config";
import { persistPurchaseRequest, usePurchaseRequests } from "@/lib/pr-store";
import { formatInteger, formatPercent, getErrorMessage } from "@/lib/utils";

type PreparedDraft = {
  prId: number;
  routeLabel: string;
  payload: DraftEmailPayload;
};

export default function ApproverPage() {
  const router = useRouter();
  const queryClient = useQueryClient();
  const fallbackRecords = usePurchaseRequests();
  const [statusFilter, setStatusFilter] = useState<"ALL" | "PENDING" | "APPROVED" | "REJECTED">("PENDING");
  const [selectedPrId, setSelectedPrId] = useState<number | null>(null);
  const [comment, setComment] = useState("");
  const [preparedDraft, setPreparedDraft] = useState<PreparedDraft | null>(null);
  const prQuery = useQuery({
    queryKey: ["purchase-requests", "approver"],
    queryFn: () => getPurchaseRequests({ limit: 100 })
  });

  const records = prQuery.isError ? fallbackRecords : prQuery.data?.items ?? [];
  const filtered = records.filter((record) => (statusFilter === "ALL" ? true : record.status === statusFilter));
  const selected = filtered.find((record) => record.prId === selectedPrId) ?? filtered[0] ?? null;

  useEffect(() => {
    if (!filtered.length) {
      setSelectedPrId(null);
      return;
    }

    if (!selectedPrId || !filtered.some((record) => record.prId === selectedPrId)) {
      setSelectedPrId(filtered[0].prId);
    }
  }, [filtered, selectedPrId]);

  useEffect(() => {
    setComment(selected?.comment ?? "");
  }, [selected?.comment, selected?.prId]);

  const metricsQuery = useQuery({
    queryKey: ["approver-sku-metrics", selected?.skuId],
    queryFn: () => getSkuMetrics(selected!.skuId),
    enabled: Boolean(selected?.skuId)
  });
  const routePreview = selected
    ? resolveAuthorityRoute({
        skuId: selected.skuId,
        category: metricsQuery.data?.category,
        supplierId: metricsQuery.data?.supplierId
      })
    : null;
  const draftPayload =
    selected && routePreview
      ? buildApprovalDraftEmail({
          pr: selected,
          metrics: metricsQuery.data ?? null,
          route: routePreview,
          approver: publicConfig.managerUser,
          comment
        })
      : null;

  const mutation = useMutation({
    mutationFn: updatePurchaseRequest,
    onSuccess: (updatedRecord) => {
      persistPurchaseRequest(updatedRecord);
      queryClient.invalidateQueries({ queryKey: ["purchase-requests"] });
    },
    onError: (error) => {
      toast.error("Failed to update PR", {
        description: getErrorMessage(error)
      });
    }
  });

  const counts = {
    pending: records.filter((item) => item.status === "PENDING").length,
    approved: records.filter((item) => item.status === "APPROVED").length,
    rejected: records.filter((item) => item.status === "REJECTED").length
  };

  const handleLogout = () => {
    document.cookie = `${MANAGER_SESSION_COOKIE}=; path=/; max-age=0; SameSite=Lax`;
    toast.success("Manager access cleared", {
      description: "Approver access is now locked for this browser session."
    });
    router.push("/dashboard");
    router.refresh();
  };

  const applyDecision = async (status: "APPROVED" | "REJECTED") => {
    if (!selected || selected.status !== "PENDING") {
      return;
    }

    const selectedRecord = selected;
    const selectedRoute = resolveAuthorityRoute({
      skuId: selectedRecord.skuId,
      category: metricsQuery.data?.category,
      supplierId: metricsQuery.data?.supplierId
    });
    const metricsSnapshot = metricsQuery.data ?? null;
    const updatedRecord = await mutation.mutateAsync({
      prId: selected.prId,
      status,
      approver: publicConfig.managerUser,
      comment
    });

    if (status === "REJECTED") {
      setPreparedDraft(null);
      toast.success(`PR ${updatedRecord.prId} rejected`, {
        description: "The live backend status is now REJECTED."
      });
      return;
    }

    const approvalDraft = buildApprovalDraftEmail({
      pr: updatedRecord,
      metrics: metricsSnapshot,
      route: selectedRoute,
      approver: publicConfig.managerUser,
      comment
    });
    setPreparedDraft({
      prId: updatedRecord.prId,
      routeLabel: selectedRoute.label,
      payload: approvalDraft
    });
    setStatusFilter("APPROVED");
    setSelectedPrId(updatedRecord.prId);
    const opened = openMailDraft(approvalDraft);

    if (!opened) {
      await copyEmailDraftToClipboard(approvalDraft);
      toast.success(`PR ${updatedRecord.prId} approved`, {
        description: "Email draft could not be opened automatically, so the draft content was copied instead."
      });
      return;
    }

    toast.success(`PR ${updatedRecord.prId} approved`, {
      description: "An email draft was attempted and the prepared draft is also shown below."
    });
  };

  return (
    <div className="space-y-6">
      <div className="flex justify-end">
        <Button variant="outline" onClick={handleLogout}>
          Logout manager
        </Button>
      </div>

      <div className="grid gap-4 md:grid-cols-3">
        <SummaryStat label="Pending" value={counts.pending} icon={<ClipboardCheck className="h-5 w-5" />} />
        <SummaryStat label="Approved" value={counts.approved} icon={<CheckCircle2 className="h-5 w-5" />} />
        <SummaryStat label="Rejected" value={counts.rejected} icon={<XCircle className="h-5 w-5" />} />
      </div>

      {prQuery.isError ? (
        <Card className="rounded-[28px] border border-amber-200 bg-amber-50">
          <div className="text-sm leading-6 text-amber-900">
            Live PR list could not be loaded, so the page is temporarily showing local fallback records instead. Error: {getErrorMessage(prQuery.error)}
          </div>
        </Card>
      ) : null}

      {preparedDraft ? (
        <Card className="rounded-[28px] border border-emerald-200 bg-emerald-50">
          <div className="flex flex-wrap items-start justify-between gap-4">
            <div>
              <div className="text-xs uppercase tracking-[0.2em] text-emerald-700">Email draft ready</div>
              <h3 className="mt-2 text-xl font-semibold text-emerald-950">
                PR #{preparedDraft.prId} is approved and ready to route
              </h3>
              <p className="mt-2 text-sm leading-6 text-emerald-900/80">
                The draft is prepared for <span className="font-semibold">{preparedDraft.routeLabel}</span>. If your
                mail app did not open automatically, use the controls on the right.
              </p>
            </div>
            <div className="flex flex-wrap gap-3">
              <Button
                variant="secondary"
                onClick={() => {
                  openMailDraft(preparedDraft.payload);
                }}
              >
                Open in mail app
              </Button>
              <Button
                variant="outline"
                onClick={() => void copyEmailDraftToClipboard(preparedDraft.payload)}
              >
                Copy email body
              </Button>
              <Button variant="ghost" onClick={() => setPreparedDraft(null)}>
                Dismiss
              </Button>
            </div>
          </div>

          <div className="mt-5 grid gap-4 lg:grid-cols-[0.9fr_1.1fr]">
            <div className="rounded-3xl border border-emerald-200 bg-white/80 px-4 py-4 text-sm leading-6 text-slate-700">
              <div>
                <span className="font-semibold text-slate-900">To:</span> {preparedDraft.payload.to.join(", ")}
              </div>
              <div className="mt-2">
                <span className="font-semibold text-slate-900">CC:</span> {preparedDraft.payload.cc.join(", ")}
              </div>
              <div className="mt-2">
                <span className="font-semibold text-slate-900">Subject:</span> {preparedDraft.payload.subject}
              </div>
            </div>

            <div className="rounded-3xl border border-emerald-200 bg-white/80 px-4 py-4 text-sm leading-6 text-slate-700">
              <div className="mb-2 font-semibold text-slate-900">Draft body</div>
              <div className="max-h-56 overflow-y-auto whitespace-pre-wrap pr-1">{preparedDraft.payload.body}</div>
            </div>
          </div>
        </Card>
      ) : null}

      <div className="grid gap-6 xl:grid-cols-[0.85fr_1.15fr]">
        <Card className="rounded-[28px]">
          <div className="flex flex-wrap items-center gap-2">
            {(["PENDING", "APPROVED", "REJECTED", "ALL"] as const).map((value) => (
              <Button
                key={value}
                variant={statusFilter === value ? "default" : "outline"}
                onClick={() => setStatusFilter(value)}
              >
                {value}
              </Button>
            ))}
          </div>

          <div className="mt-6 space-y-3">
            {filtered.length === 0 ? (
              <EmptyState
                title="No PRs available for this filter"
                description="Create a PR from the SKU detail page first, then return here to review it."
              />
            ) : (
              filtered.map((record) => (
                <button
                  key={record.prId}
                  type="button"
                  onClick={() => setSelectedPrId(record.prId)}
                  className={`w-full rounded-3xl border px-4 py-4 text-left transition ${
                    selected?.prId === record.prId
                      ? "border-chrome-400 bg-chrome-50"
                      : "border-black/5 bg-white/70 hover:bg-white"
                  }`}
                >
                  <div className="flex flex-wrap items-center justify-between gap-3">
                    <div>
                      <div className="font-semibold text-slate-900">
                        PR #{record.prId} for {record.skuId}
                      </div>
                      <div className="mt-1 text-sm text-slate-600">{record.reason}</div>
                    </div>
                    <Badge>{record.status}</Badge>
                  </div>
                </button>
              ))
            )}
          </div>
        </Card>

        <Card className="rounded-[28px]">
          {!selected ? (
            <EmptyState title="Select a PR" description="Pick one item from the list to inspect its detail." />
          ) : (
            <div className="space-y-6">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <div className="text-xs uppercase tracking-[0.2em] text-slate-500">PR Detail</div>
                  <h3 className="mt-2 text-2xl font-semibold text-slate-900">
                    PR #{selected.prId} for {selected.skuId}
                  </h3>
                </div>
                <Badge className="border-slate-200 bg-white text-slate-700">{selected.status}</Badge>
              </div>

              <div className="grid gap-4 md:grid-cols-2">
                <DetailCard label="Requested qty" value={formatInteger(selected.recommendedQty)} />
                <DetailCard label="Current status" value={selected.status} />
              </div>

              <div className="rounded-3xl border border-black/5 bg-white/80 px-4 py-4">
                <div className="text-xs uppercase tracking-[0.2em] text-slate-500">AI Reason</div>
                <div className="mt-2 text-sm leading-6 text-slate-700">{selected.reason}</div>
              </div>

              {routePreview ? (
                <div className="rounded-3xl border border-black/5 bg-white/80 px-4 py-4">
                  <div className="flex flex-wrap items-start justify-between gap-3">
                    <div>
                      <div className="text-xs uppercase tracking-[0.2em] text-slate-500">Route preview</div>
                      <div className="mt-2 text-lg font-semibold text-slate-900">{routePreview.label}</div>
                      <div className="mt-3 space-y-2 text-sm leading-6 text-slate-600">
                        <div>
                          <span className="font-semibold text-slate-900">Resolved by:</span> {routePreview.source} ({routePreview.matchKey})
                        </div>
                        <div>
                          <span className="font-semibold text-slate-900">To:</span> {routePreview.to.join(", ")}
                        </div>
                        <div>
                          <span className="font-semibold text-slate-900">CC:</span> {routePreview.cc.join(", ")}
                        </div>
                        {draftPayload ? (
                          <div>
                            <span className="font-semibold text-slate-900">Subject:</span> {draftPayload.subject}
                          </div>
                        ) : null}
                      </div>
                    </div>
                    <div className="rounded-2xl border border-black/5 bg-slate-50 px-3 py-2 text-right text-xs uppercase tracking-[0.16em] text-slate-500">
                      Email route
                    </div>
                  </div>
                </div>
              ) : null}

              {metricsQuery.isError ? (
                <ErrorState title="Unable to load related metrics" description={getErrorMessage(metricsQuery.error)} />
              ) : metricsQuery.data ? (
                <div className="grid gap-4 md:grid-cols-3">
                  <DetailCard label="Total stock" value={formatInteger(metricsQuery.data.totalStock)} />
                  <DetailCard label="Stock lasting 3M" value={String(metricsQuery.data.stockLasting3m?.toFixed(2) ?? "N/A")} />
                  <DetailCard label="Failure rate 12M" value={formatPercent(metricsQuery.data.failureRate12m)} />
                </div>
              ) : (
                <div className="rounded-3xl border border-dashed border-slate-200 bg-white/70 px-4 py-5 text-sm text-slate-500">
                  Loading live metrics for the selected SKU.
                </div>
              )}

              <label className="block">
                <div className="mb-2 text-xs uppercase tracking-[0.2em] text-slate-500">Approver comment</div>
                <Input value={comment} onChange={(event) => setComment(event.target.value)} placeholder="Reason for approve or reject" />
              </label>

              <div className="flex flex-wrap gap-3">
                <Button
                  onClick={() => void applyDecision("APPROVED")}
                  disabled={mutation.isPending || selected.status !== "PENDING"}
                >
                  {mutation.isPending ? "Saving..." : "Approve & Draft Email"}
                </Button>
                <Button
                  variant="danger"
                  onClick={() => void applyDecision("REJECTED")}
                  disabled={mutation.isPending || selected.status !== "PENDING"}
                >
                  Reject
                </Button>
                <Button
                  variant="outline"
                  onClick={() => void (draftPayload ? copyEmailDraftToClipboard(draftPayload) : Promise.resolve())}
                  disabled={!draftPayload}
                >
                  <Mail className="mr-2 h-4 w-4" />
                  Copy email body
                </Button>
              </div>
            </div>
          )}
        </Card>
      </div>
    </div>
  );
}

function SummaryStat({ label, value, icon }: { label: string; value: number; icon: ReactNode }) {
  return (
    <Card className="rounded-[24px] bg-white/75">
      <div className="flex items-start justify-between gap-4">
        <div>
          <div className="text-xs uppercase tracking-[0.2em] text-slate-500">{label}</div>
          <div className="mt-4 text-4xl font-semibold text-slate-900">{value}</div>
        </div>
        <div className="rounded-2xl bg-chrome-50 p-3 text-chrome-900">{icon}</div>
      </div>
    </Card>
  );
}

function DetailCard({ label, value }: { label: string; value: string }) {
  return (
    <div className="rounded-3xl border border-black/5 bg-white/80 px-4 py-4">
      <div className="text-xs uppercase tracking-[0.2em] text-slate-500">{label}</div>
      <div className="mt-2 text-lg font-semibold text-slate-900">{value}</div>
    </div>
  );
}

function openMailDraft(payload: { to: string[]; cc: string[]; subject: string; body: string }) {
  try {
    window.location.href = buildMailtoHref(payload);
    return true;
  } catch {
    return false;
  }
}

async function copyEmailDraftToClipboard(payload: { to: string[]; cc: string[]; subject: string; body: string }) {
  const serialized = serializeDraftEmail(payload);

  try {
    await navigator.clipboard.writeText(serialized);
  } catch {
    const textarea = document.createElement("textarea");
    textarea.value = serialized;
    textarea.style.position = "fixed";
    textarea.style.opacity = "0";
    document.body.appendChild(textarea);
    textarea.focus();
    textarea.select();
    document.execCommand("copy");
    document.body.removeChild(textarea);
  }

  toast.success("Email draft copied", {
    description: "The To, CC, subject, and body were copied for manual paste."
  });
}
