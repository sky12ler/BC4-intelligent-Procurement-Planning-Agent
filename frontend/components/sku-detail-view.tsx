"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Activity, Archive, ArrowLeft, CircleAlert, PackagePlus, TrendingUp, Truck } from "lucide-react";
import { toast } from "sonner";

import { MetricCard } from "@/components/metric-card";
import { MarkdownContent } from "@/components/markdown-content";
import { SeasonalPlanCard } from "@/components/seasonal-plan-card";
import { ErrorState, LoadingState } from "@/components/section-state";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Textarea } from "@/components/ui/textarea";
import { ApiError } from "@/lib/api/client";
import type { SeasonalPlan, SkuMetrics } from "@/lib/api/types";
import { useAgentTokenStore } from "@/lib/agent-token";
import {
  chatWithAgent,
  createPurchaseRequest,
  deletePurchaseRequest,
  editPurchaseRequest,
  getPurchaseRequests,
  getSeasonalPlan,
  getSkuMetrics
} from "@/lib/api/procurement";
import { buildInsight, deriveRecommendedQty, formatMonths, formatPercentage } from "@/lib/insights";
import { persistPurchaseRequest, removePurchaseRequest, usePurchaseRequests } from "@/lib/pr-store";
import { formatInteger, formatNumber, getErrorMessage } from "@/lib/utils";

export function SkuDetailView({ skuId }: { skuId: string }) {
  const queryClient = useQueryClient();
  const requests = usePurchaseRequests();
  const fallbackPendingRequest = requests.find((item) => item.skuId === skuId && item.status === "PENDING");
  const { activeToken, stateVersion } = useAgentTokenStore();
  const { data: metrics, isLoading, error } = useQuery({
    queryKey: ["sku-metrics", skuId],
    queryFn: () => getSkuMetrics(skuId)
  });
  const pendingPrQuery = useQuery({
    queryKey: ["purchase-requests", "sku-detail", "PENDING", skuId],
    queryFn: () => getPurchaseRequests({ status: "PENDING", skuId, limit: 1 })
  });
  const seasonalPlanQuery = useQuery({
    queryKey: ["seasonal-plan", skuId, 90, 3],
    queryFn: () =>
      getSeasonalPlan(skuId, {
        horizonDays: 90,
        targetCoverMonths: 3
      })
  });
  const realInsightQuery = useQuery({
    queryKey: [
      "sku-agent-insight",
      skuId,
      stateVersion,
      seasonalPlanQuery.data?.recommendedQty ?? "no-seasonal-plan"
    ],
    queryFn: async () => {
      if (!metrics) {
        return null;
      }

      const response = await chatWithAgent(
        buildSkuInsightPrompt({
          metrics,
          seasonalPlan: seasonalPlanQuery.data ?? null
        }),
        activeToken
      );

      return {
        authMode: response.auth_mode ?? "manual_bearer",
        content: extractAgentReply(response.reply, response.raw)
      };
    },
    enabled: Boolean(
      metrics &&
        activeToken &&
        (seasonalPlanQuery.isSuccess || seasonalPlanQuery.isError)
    ),
    retry: false,
    refetchOnWindowFocus: false,
    staleTime: 5 * 60 * 1000
  });

  const insight = metrics ? buildInsight(metrics) : null;
  const realInsight = realInsightQuery.data;
  const livePendingRequestCandidate = pendingPrQuery.data?.items[0] ?? null;
  const livePendingRequest =
    livePendingRequestCandidate && livePendingRequestCandidate.skuId === skuId
      ? livePendingRequestCandidate
      : null;
  const usingPendingFallback = pendingPrQuery.isError && Boolean(fallbackPendingRequest);
  const existingPendingRequest = pendingPrQuery.isError ? fallbackPendingRequest ?? null : livePendingRequest;
  const [quantity, setQuantity] = useState("");
  const [reason, setReason] = useState("");
  const [hasManualEdits, setHasManualEdits] = useState(false);
  const [lastAppliedPrefillKey, setLastAppliedPrefillKey] = useState<string | null>(null);
  const [syncedPendingPrId, setSyncedPendingPrId] = useState<number | null>(null);

  useEffect(() => {
    if (existingPendingRequest) {
      return;
    }

    if (hasManualEdits) {
      return;
    }

    if (realInsight?.content) {
      const prefillKey = `real:${realInsight.content}`;
      if (lastAppliedPrefillKey === prefillKey) {
        return;
      }

      setQuantity(String(parseRecommendedQtyFromInsight(realInsight.content) ?? insight?.recommendedQty ?? 1));
      setReason(buildReasonFromAgentInsight(realInsight.content));
      setLastAppliedPrefillKey(prefillKey);
      return;
    }

    if (insight) {
      const prefillKey = `rule:${insight.headline}:${insight.summary}`;
      if (lastAppliedPrefillKey === prefillKey) {
        return;
      }

      setQuantity(String(insight.recommendedQty));
      setReason(`${insight.headline}. ${insight.summary}`);
      setLastAppliedPrefillKey(prefillKey);
    }
  }, [existingPendingRequest, hasManualEdits, insight, lastAppliedPrefillKey, realInsight?.content]);

  useEffect(() => {
    if (!existingPendingRequest) {
      if (syncedPendingPrId !== null) {
        setSyncedPendingPrId(null);
      }
      return;
    }

    if (syncedPendingPrId === existingPendingRequest.prId) {
      return;
    }

    setQuantity(String(existingPendingRequest.recommendedQty));
    setReason(existingPendingRequest.reason);
    setHasManualEdits(false);
    setLastAppliedPrefillKey(`pending:${existingPendingRequest.prId}`);
    setSyncedPendingPrId(existingPendingRequest.prId);
  }, [existingPendingRequest, syncedPendingPrId]);

  const createMutation = useMutation({
    mutationFn: createPurchaseRequest,
    onSuccess: (record) => {
      persistPurchaseRequest(record);
      queryClient.invalidateQueries({ queryKey: ["purchase-requests"] });
      toast.success(`PR ${record.prId} created`, {
        description: `Status: ${record.status}. The request is now visible in the local approver queue.`
      });
    },
    onError: (mutationError) => {
      toast.error("Failed to create PR", {
        description: getCreatePrErrorMessage(mutationError)
      });
    }
  });

  const editMutation = useMutation({
    mutationFn: editPurchaseRequest,
    onSuccess: (record) => {
      persistPurchaseRequest(record);
      queryClient.invalidateQueries({ queryKey: ["purchase-requests"] });
      setQuantity(String(record.recommendedQty));
      setReason(record.reason);
      setSyncedPendingPrId(record.prId);
      toast.success(`PR ${record.prId} updated`, {
        description: "The pending PR was edited successfully. You can continue the approver flow with the updated request."
      });
    },
    onError: (mutationError) => {
      toast.error("Failed to edit PR", {
        description: getErrorMessage(mutationError)
      });
    }
  });

  const deleteMutation = useMutation({
    mutationFn: deletePurchaseRequest,
    onSuccess: ({ prId }) => {
      removePurchaseRequest(prId);
      queryClient.invalidateQueries({ queryKey: ["purchase-requests"] });
      if (insight) {
        const preferredQty = realInsight?.content
          ? parseRecommendedQtyFromInsight(realInsight.content) ?? insight.recommendedQty
          : insight.recommendedQty;
        setQuantity(String(preferredQty));
        setReason(realInsight?.content ? buildReasonFromAgentInsight(realInsight.content) : `${insight.headline}. ${insight.summary}`);
      }
      setHasManualEdits(false);
      setLastAppliedPrefillKey(null);
      setSyncedPendingPrId(null);
      toast.success(`PR ${prId} deleted`, {
        description: "The pending request was removed, so you can create a fresh PR for this SKU."
      });
    },
    onError: (mutationError) => {
      toast.error("Failed to delete PR", {
        description: getErrorMessage(mutationError)
      });
    }
  });

  const handleSubmit = async () => {
    if (!metrics) {
      return;
    }

    if (pendingPrQuery.isLoading && !usingPendingFallback) {
      toast.message("Checking existing pending PR", {
        description: "Please wait until the SKU detail page finishes checking for an existing pending request."
      });
      return;
    }

    const recommendedQty = Number(quantity);
    if (!Number.isFinite(recommendedQty) || recommendedQty <= 0) {
      toast.error("Enter a valid quantity greater than zero.");
      return;
    }

    if (metrics.stockLasting6m !== null && metrics.stockLasting6m > 12) {
      const proceed = window.confirm(
        "This SKU is above 12 months of stock lasting on the 6M view. Continue and still submit the real PR?"
      );
      if (!proceed) {
        return;
      }
    }

    if (existingPendingRequest) {
      await editMutation.mutateAsync({
        prId: existingPendingRequest.prId,
        recommendedQty,
        reason
      });
      return;
    }

    await createMutation.mutateAsync({
      skuId,
      recommendedQty,
      reason
    });
  };

  const handleDeletePending = async () => {
    if (!existingPendingRequest) {
      return;
    }

    const confirmed = window.confirm(
      `Delete pending PR #${existingPendingRequest.prId} for ${skuId}? This only removes PENDING requests.`
    );

    if (!confirmed) {
      return;
    }

    await deleteMutation.mutateAsync(existingPendingRequest.prId);
  };

  const applySeasonalPlan = () => {
    const plan = seasonalPlanQuery.data;
    if (!plan) {
      return;
    }

    const eventNames = plan.matchedEvents.map((item) => item.eventName).join(", ");
    const seasonalReason =
      plan.matchedEvents.length > 0
        ? `Seasonal plan for ${skuId}: uplift ${plan.upliftFactor.toFixed(2)}x from ${eventNames}. Target demand ${plan.targetDemandUnits.toFixed(
            2
          )} units over 3 months.`
        : `Seasonal plan for ${skuId}: no active promotion matched, using baseline seasonal target demand ${plan.targetDemandUnits.toFixed(
            2
          )} units over 3 months.`;

    setQuantity(String(plan.recommendedQty));
    setReason(seasonalReason);
    setHasManualEdits(true);
    toast.success("Seasonal plan applied to PR form", {
      description:
        plan.recommendedQty > 0
          ? `Recommended seasonal quantity: ${plan.recommendedQty}.`
          : "The live seasonal planner recommends 0 units. Review before submitting a PR."
    });
  };

  if (isLoading) {
    return <LoadingState title="Loading SKU metrics" description={`Fetching live metrics for ${skuId}.`} />;
  }

  if (error || !metrics) {
    return <ErrorState title="Unable to load SKU metrics" description={getErrorMessage(error)} />;
  }

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <Link href="/skus" className="inline-flex items-center gap-2 text-sm font-semibold text-chrome-900 hover:underline">
            <ArrowLeft className="h-4 w-4" />
            Back to SKU list
          </Link>
          <h3 className="mt-3 text-3xl font-semibold text-slate-900">{metrics.skuId}</h3>
          <div className="mt-2 flex flex-wrap items-center gap-2">
            <Badge>{metrics.category}</Badge>
            <Badge>{metrics.supplierId}</Badge>
            <Badge className="border-chrome-200 bg-chrome-50 text-chrome-800">
              {realInsight?.content ? "Real agent insight active" : insight?.headline ?? "Insight pending"}
            </Badge>
          </div>
        </div>
        <div className="rounded-3xl border border-black/5 bg-white/70 px-4 py-3 text-sm text-slate-600">
          Live endpoint: <span className="font-semibold text-slate-900">GET /api/sku/{skuId}/metrics</span>
        </div>
      </div>

      {metrics.stockLasting6m !== null && metrics.stockLasting6m > 12 ? (
        <Card className="rounded-[28px] border border-amber-200 bg-amber-50">
          <div className="flex items-start gap-3">
            <CircleAlert className="mt-1 h-5 w-5 text-amber-700" />
            <div>
              <h4 className="text-lg font-semibold text-amber-900">Manual review required before replenishment</h4>
              <p className="mt-2 text-sm leading-6 text-amber-800">
                The 6M coverage exceeds 12 months. The frontend warns before PR creation, but it does not block the real API call.
                Phase-out and lifecycle validation still require backend support.
              </p>
            </div>
          </div>
        </Card>
      ) : null}

      {existingPendingRequest ? (
        <Card className="rounded-[28px] border border-sky-200 bg-sky-50">
          <div className="flex items-start justify-between gap-4">
            <div>
              <div className="text-xs uppercase tracking-[0.2em] text-sky-700">Pending PR lock active</div>
              <h4 className="mt-2 text-lg font-semibold text-sky-950">
                PR #{existingPendingRequest.prId} already exists for this SKU
              </h4>
              <p className="mt-2 text-sm leading-6 text-sky-900/80">
                A pending PR already exists for this SKU, so this page is now in edit mode. You can update or delete
                the existing request here.
              </p>
            </div>
            <Badge className="border-sky-300 bg-white text-sky-800">{existingPendingRequest.status}</Badge>
          </div>
        </Card>
      ) : null}

      <section className="grid gap-4 xl:grid-cols-4 md:grid-cols-2">
        <MetricCard label="Sellable on hand" value={formatInteger(metrics.sellableOnHand)} hint="Reserved and excluded stock is not counted into total stock." icon={<Archive className="h-5 w-5" />} />
        <MetricCard label="Incoming in transit" value={formatInteger(metrics.incomingInTransit)} hint="Open PO quantity that is currently in transit." icon={<Truck className="h-5 w-5" />} />
        <MetricCard label="Total stock" value={formatInteger(metrics.totalStock)} hint="Sellable on hand plus incoming in transit." icon={<PackagePlus className="h-5 w-5" />} />
        <MetricCard label="Excluded stock" value={formatInteger(metrics.excludedOnHand)} hint="Visible for context but excluded from the live total stock formula." icon={<Archive className="h-5 w-5" />} />
        <MetricCard label="AMS 3M" value={formatNumber(metrics.ams3m, 2)} hint="Average monthly sales over the latest 3 months." icon={<TrendingUp className="h-5 w-5" />} />
        <MetricCard label="AMS 6M" value={formatNumber(metrics.ams6m, 2)} hint="Average monthly sales over the latest 6 months." icon={<TrendingUp className="h-5 w-5" />} />
        <MetricCard label="Stock lasting 3M" value={formatMonths(metrics.stockLasting3m)} hint="Primary coverage threshold used by the alert dashboard." icon={<Activity className="h-5 w-5" />} />
        <MetricCard label="Stock lasting 6M" value={formatMonths(metrics.stockLasting6m)} hint="Used for overstock and obsolete-risk warning." icon={<Activity className="h-5 w-5" />} />
        <MetricCard label="Failure rate 12M" value={formatPercentage(metrics.failureRate12m)} hint="Quality feedback loop from service tickets and sales history." icon={<CircleAlert className="h-5 w-5" />} />
      </section>

      <div className="grid gap-6 xl:grid-cols-[1.15fr_0.85fr]">
        <Card className="rounded-[28px]">
          <div className="flex items-start justify-between gap-4">
            <div>
              <div className="text-xs uppercase tracking-[0.24em] text-slate-500">AI Insight</div>
              <h4 className="mt-2 text-2xl font-semibold text-slate-900">
                {realInsight?.content ? "Live procurement agent insight" : insight?.headline}
              </h4>
              <p className="mt-3 text-sm leading-6 text-slate-600">
                {realInsight?.content
                  ? "This response came from the real /api/chat bridge using the saved session token."
                  : insight?.summary}
              </p>
            </div>
            <Badge
              className={
                realInsight?.content
                  ? "border-emerald-200 bg-emerald-100 text-emerald-800"
                : insight?.severity === "critical"
                  ? "border-rose-200 bg-rose-100 text-rose-800"
                  : insight?.severity === "watch"
                    ? "border-amber-200 bg-amber-100 text-amber-800"
                    : "border-emerald-200 bg-emerald-100 text-emerald-800"
              }
            >
              {realInsight?.content ? `Agent generated (${humanizeAuthMode(realInsight.authMode)})` : "Rule generated"}
            </Badge>
          </div>

          {activeToken ? (
            realInsightQuery.isLoading ? (
              <div className="mt-6 rounded-3xl border border-sky-200 bg-sky-50 px-4 py-4 text-sm leading-6 text-sky-800">
                Loading real agent insight for {skuId}...
              </div>
            ) : realInsightQuery.isError ? (
              <div className="mt-6 rounded-3xl border border-rose-200 bg-rose-50 px-4 py-4 text-sm leading-6 text-rose-800">
                Real agent insight failed: {getInsightErrorMessage(realInsightQuery.error)}. The rule-based fallback remains
                available below.
              </div>
            ) : realInsight?.content ? (
              <div className="mt-6 rounded-3xl border border-black/5 bg-white/70 px-4 py-4 text-sm leading-7 text-slate-700">
                <MarkdownContent
                  content={realInsight.content}
                  className="space-y-4"
                  paragraphClassName="whitespace-pre-wrap text-slate-700 leading-7"
                  fallbackClassName="whitespace-pre-wrap text-slate-700 leading-7"
                />
              </div>
            ) : null
          ) : (
            <div className="mt-6 rounded-3xl border border-dashed border-black/10 bg-slate-50 px-4 py-4 text-sm leading-6 text-slate-600">
              Save a manual token in the left sidebar to unlock live agent insight for this SKU. Until then, the card
              stays on the deterministic rules below.
            </div>
          )}

          {!realInsight?.content ? (
            <div className="mt-6 grid gap-3">
              {insight?.bullets.map((bullet) => (
                <div key={bullet} className="rounded-3xl border border-black/5 bg-white/70 px-4 py-4 text-sm leading-6 text-slate-700">
                  {bullet}
                </div>
              ))}
            </div>
          ) : null}

          <div className="mt-6 rounded-3xl bg-chrome-900 px-5 py-5 text-white">
            <div className="text-xs uppercase tracking-[0.2em] text-white/65">Suggested next move</div>
            <div className="mt-2 text-lg font-semibold">
              Recommended PR qty:{" "}
              {formatInteger(realInsight?.content ? parseRecommendedQtyFromInsight(realInsight.content) ?? deriveRecommendedQty(metrics) : deriveRecommendedQty(metrics))}
            </div>
            <p className="mt-2 text-sm leading-6 text-white/75">
              {realInsight?.content
                ? "This recommendation came from the real procurement agent through /api/chat."
                : "This explanation is deterministic and based only on the live metrics endpoint. Save a session token to promote the card to real agent output."}
            </p>
          </div>
        </Card>

        <div className="space-y-6">
          {seasonalPlanQuery.isLoading ? (
            <LoadingState
              title="Loading seasonal demand plan"
              description={`Fetching promotion-aware demand uplift for ${skuId}.`}
            />
          ) : seasonalPlanQuery.isError ? (
            <ErrorState
              title="Unable to load seasonal plan"
              description={getErrorMessage(seasonalPlanQuery.error)}
            />
          ) : seasonalPlanQuery.data ? (
            <SeasonalPlanCard
              plan={seasonalPlanQuery.data}
              description="This live endpoint adjusts target demand using matched promotion uplift inside the selected horizon."
              action={
                <Button variant="outline" onClick={applySeasonalPlan}>
                  Use seasonal quantity
                </Button>
              }
            />
          ) : null}

          <Card className="rounded-[28px]">
            <div className="text-xs uppercase tracking-[0.24em] text-slate-500">
              {existingPendingRequest ? "Edit pending PR" : "Generate PR"}
            </div>
            <h4 className="mt-2 text-2xl font-semibold text-slate-900">
              {existingPendingRequest ? `Update PR #${existingPendingRequest.prId}` : "Submit a purchase request"}
            </h4>
            <p className="mt-2 text-sm leading-6 text-slate-600">
              {existingPendingRequest ? (
                <>
                  This SKU already has a pending request, so this form now calls the live{" "}
                  <span className="font-semibold text-slate-900">PATCH /api/pr/{existingPendingRequest.prId}/edit</span>{" "}
                  endpoint. Delete the pending PR first if you want to create a new one from scratch.
                </>
              ) : (
                <>
                  This action calls the live <span className="font-semibold text-slate-900">POST /api/pr</span> endpoint
                  and stores the returned PR locally for the demo approver queue.
                </>
              )}
            </p>

            <div className="mt-6 space-y-4">
              <label className="block">
                <div className="mb-2 text-xs uppercase tracking-[0.2em] text-slate-500">Recommended Qty</div>
                <Input
                  type="number"
                  min={1}
                  value={quantity}
                  onChange={(event) => {
                    setHasManualEdits(true);
                    setQuantity(event.target.value);
                  }}
                />
              </label>

              <label className="block">
                <div className="mb-2 text-xs uppercase tracking-[0.2em] text-slate-500">Reason</div>
                <Textarea
                  value={reason}
                  onChange={(event) => {
                    setHasManualEdits(true);
                    setReason(event.target.value);
                  }}
                />
              </label>
            </div>

            <div className="mt-5 flex flex-wrap gap-3">
              <Button
                onClick={handleSubmit}
                disabled={
                  createMutation.isPending ||
                  editMutation.isPending ||
                  deleteMutation.isPending ||
                  (pendingPrQuery.isLoading && !usingPendingFallback)
                }
              >
                {createMutation.isPending
                  ? "Creating PR..."
                  : editMutation.isPending
                    ? "Saving changes..."
                    : pendingPrQuery.isLoading && !usingPendingFallback
                      ? "Checking pending PR..."
                    : existingPendingRequest
                      ? "Save changes"
                      : "Create PR"}
              </Button>
              <Button
                variant="outline"
                onClick={() => {
                  if (insight) {
                    const preferredQty = realInsight?.content
                      ? parseRecommendedQtyFromInsight(realInsight.content) ?? insight.recommendedQty
                      : insight.recommendedQty;
                    setQuantity(String(preferredQty));
                    setReason(realInsight?.content ? buildReasonFromAgentInsight(realInsight.content) : `${insight.headline}. ${insight.summary}`);
                    setHasManualEdits(false);
                    setLastAppliedPrefillKey(realInsight?.content ? `real:${realInsight.content}` : `rule:${insight.headline}:${insight.summary}`);
                  }
                }}
                disabled={
                  createMutation.isPending ||
                  editMutation.isPending ||
                  deleteMutation.isPending ||
                  (pendingPrQuery.isLoading && !usingPendingFallback)
                }
              >
                Refill with AI default
              </Button>
              {existingPendingRequest ? (
                <Button
                  variant="danger"
                  onClick={handleDeletePending}
                  disabled={
                    createMutation.isPending ||
                    editMutation.isPending ||
                    deleteMutation.isPending ||
                    (pendingPrQuery.isLoading && !usingPendingFallback)
                  }
                >
                  {deleteMutation.isPending ? "Deleting..." : "Delete pending PR"}
                </Button>
              ) : null}
            </div>
          </Card>
        </div>
      </div>
    </div>
  );
}

function getCreatePrErrorMessage(error: unknown) {
  if (error instanceof ApiError) {
    const detail =
      typeof error.payload === "object" && error.payload && "detail" in error.payload
        ? String((error.payload as { detail?: string }).detail ?? "")
        : "";

    if (/ux_pending_pr_per_sku|duplicate key value/i.test(detail)) {
      return "A pending PR already exists for this SKU. You can edit or delete the existing request here.";
    }
  }

  return getErrorMessage(error);
}

function buildSkuInsightPrompt(input: {
  metrics: SkuMetrics;
  seasonalPlan: SeasonalPlan | null;
}) {
  const { metrics, seasonalPlan } = input;
  const seasonalSummary = seasonalPlan
    ? `Seasonal plan: uplift ${seasonalPlan.upliftFactor.toFixed(2)}x, target demand ${seasonalPlan.targetDemandUnits.toFixed(
        2
      )}, recommended seasonal qty ${seasonalPlan.recommendedQty}, matched events ${seasonalPlan.matchedEvents.map((item) => item.eventName).join(", ") || "none"}.`
    : "Seasonal plan: not available.";

  return [
    `Analyze SKU ${metrics.skuId} for procurement decision support.`,
    "Return concise markdown with these sections: ### Decision, ### Recommended Qty, ### Why, ### Evidence.",
    `Category: ${metrics.category}; supplier: ${metrics.supplierId}.`,
    `Sellable on hand: ${metrics.sellableOnHand}; incoming in transit: ${metrics.incomingInTransit}; total stock: ${metrics.totalStock}.`,
    `AMS 3M: ${metrics.ams3m.toFixed(2)}; AMS 6M: ${metrics.ams6m.toFixed(2)}.`,
    `Stock lasting 3M: ${metrics.stockLasting3m ?? "N/A"}; stock lasting 6M: ${metrics.stockLasting6m ?? "N/A"}.`,
    `Failure rate 12M: ${metrics.failureRate12m ?? "N/A"}.`,
    seasonalSummary,
    "Recommend BUY, HOLD, or STOP-BUY with one concrete quantity and short evidence."
  ].join("\n");
}

function extractAgentReply(reply: string | null, raw: unknown) {
  if (reply && reply.trim()) {
    return reply.trim();
  }

  if (!raw || typeof raw !== "object") {
    return null;
  }

  const record = raw as Record<string, unknown>;
  const directKeys = ["output_text", "response", "text"];

  for (const key of directKeys) {
    const value = record[key];
    if (typeof value === "string" && value.trim()) {
      return value.trim();
    }
  }

  const output = record.output;
  if (!Array.isArray(output)) {
    return null;
  }

  const textParts = output
    .flatMap((entry) => {
      if (!entry || typeof entry !== "object") {
        return [];
      }

      const content = (entry as { content?: unknown }).content;
      if (!Array.isArray(content)) {
        return [];
      }

      return content.flatMap((item) => {
        if (!item || typeof item !== "object") {
          return [];
        }

        const text = (item as { text?: unknown }).text;
        return typeof text === "string" && text.trim() ? [text.trim()] : [];
      });
    })
    .filter(Boolean);

  return textParts.length ? textParts.join("\n\n") : null;
}

function parseRecommendedQtyFromInsight(content: string) {
  const explicitMatch = content.match(/recommended qty[^0-9]*(\d+)/i) ?? content.match(/recommended quantity[^0-9]*(\d+)/i);
  if (explicitMatch?.[1]) {
    return Number(explicitMatch[1]);
  }

  const headerMatch = content.match(/###\s*Recommended Qty[\s\S]*?(\d+)/i);
  if (headerMatch?.[1]) {
    return Number(headerMatch[1]);
  }

  return null;
}

function buildReasonFromAgentInsight(content: string) {
  const decision = sanitizeMarkdownText(extractMarkdownSection(content, "Decision"));
  const why = sanitizeMarkdownText(extractMarkdownSection(content, "Why"));

  if (decision && why) {
    return `Decision: ${decision}\nWhy: ${why}`;
  }

  if (why) {
    return why;
  }

  if (decision) {
    return decision;
  }

  return sanitizeMarkdownText(content);
}

function extractMarkdownSection(content: string, heading: string) {
  const escapedHeading = heading.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const sectionMatch = content.match(new RegExp(`#+\\s*${escapedHeading}\\s*([\\s\\S]*?)(?=\\n#+\\s*[A-Za-z]|$)`, "i"));
  return sectionMatch?.[1]?.trim() ?? "";
}

function sanitizeMarkdownText(content: string) {
  return content
    .replace(/^#{1,6}\s*/gm, "")
    .replace(/\*\*/g, "")
    .replace(/`/g, "")
    .replace(/^\s*[-*]\s+/gm, "")
    .replace(/\n{2,}/g, "\n")
    .trim();
}

function humanizeAuthMode(authMode: string) {
  switch (authMode) {
    case "forwarded_bearer":
      return "manual bearer token";
    case "default_azure_credential":
      return "backend DefaultAzureCredential";
    default:
      return authMode;
  }
}

function getInsightErrorMessage(error: unknown) {
  if (error instanceof ApiError) {
    const payload = error.payload as
      | {
          error?: string;
          status?: number;
          detail?: string;
          auth_mode?: string;
        }
      | null;

    if (payload && typeof payload === "object") {
      const details: string[] = [];

      if (typeof payload.error === "string" && payload.error) {
        details.push(payload.error);
      }

      if (typeof payload.status === "number") {
        details.push(`upstream ${payload.status}`);
      }

      if (typeof payload.auth_mode === "string" && payload.auth_mode) {
        details.push(humanizeAuthMode(payload.auth_mode));
      }

      if (typeof payload.detail === "string" && payload.detail) {
        const trimmedDetail = payload.detail.length > 180 ? `${payload.detail.slice(0, 180)}...` : payload.detail;
        details.push(trimmedDetail);
      }

      if (details.length) {
        return details.join(" | ");
      }
    }
  }

  return getErrorMessage(error);
}
