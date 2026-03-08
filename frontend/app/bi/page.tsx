"use client";

import { useQuery } from "@tanstack/react-query";
import {
  AlertTriangle,
  ArchiveX,
  BarChart3,
  ClipboardList,
  PackageSearch,
  ShieldAlert,
  ShoppingCart,
  Truck
} from "lucide-react";

import { MarkdownContent } from "@/components/markdown-content";
import { EmptyState, ErrorState, LoadingState } from "@/components/section-state";
import { RiskBarChart } from "@/components/risk-bar-chart";
import { StatusCard } from "@/components/status-card";
import { Badge } from "@/components/ui/badge";
import { Card } from "@/components/ui/card";
import { useAgentTokenStore } from "@/lib/agent-token";
import {
  chatWithAgent,
  getPurchaseRequests,
  getSkuAlerts,
  getSkuWarnings,
  getSupplierReliability
} from "@/lib/api/procurement";
import type { PurchaseRequestRecord, SkuAlert, SkuWarning, SupplierReliability } from "@/lib/api/types";
import { decisionThresholds } from "@/lib/config";
import { usePurchaseRequests } from "@/lib/pr-store";
import { cn, formatInteger, formatNumber, formatPercent, getErrorMessage } from "@/lib/utils";

type InsightRow = {
  label: string;
  value: number;
  valueLabel: string;
  meta: string;
  tone: "rose" | "amber" | "sky" | "emerald" | "slate";
};

const actionLabels: Record<string, string> = {
  "CLEARANCE / STOP_BUY": "Stop-buy / clearance",
  REORDER: "Reorder",
  QA_REVIEW: "QA review",
  SLOW_DOWN_BUY: "Slow-down buy",
  OK: "Monitor"
};

export default function BiPage() {
  const fallbackRequests = usePurchaseRequests();
  const alertsQuery = useQuery({
    queryKey: ["bi", "alerts", decisionThresholds.minLastingMonths, decisionThresholds.maxFailureRate],
    queryFn: () => getSkuAlerts()
  });
  const warningsQuery = useQuery({
    queryKey: [
      "bi",
      "warnings",
      decisionThresholds.obsoleteDays,
      decisionThresholds.slowMoverDays,
      decisionThresholds.minLastingMonths,
      decisionThresholds.maxFailureRate,
      decisionThresholds.overstockMonths
    ],
    queryFn: () =>
      getSkuWarnings({
        obsoleteDays: decisionThresholds.obsoleteDays,
        slowDays: decisionThresholds.slowMoverDays,
        minLasting: decisionThresholds.minLastingMonths,
        maxFailure: decisionThresholds.maxFailureRate,
        overstockMonths: decisionThresholds.overstockMonths,
        limit: 40
      })
  });
  const supplierQuery = useQuery({
    queryKey: ["bi", "supplier-reliability", 10],
    queryFn: () => getSupplierReliability(10)
  });
  const purchaseRequestQuery = useQuery({
    queryKey: ["bi", "purchase-requests"],
    queryFn: () => getPurchaseRequests({ limit: 40 })
  });
  const { activeToken, stateVersion } = useAgentTokenStore();

  const alerts = alertsQuery.data?.items ?? [];
  const warnings = warningsQuery.data?.items ?? [];
  const suppliers = supplierQuery.data?.items ?? [];
  const requests = purchaseRequestQuery.isError ? fallbackRequests : purchaseRequestQuery.data?.items ?? [];

  const categoryRows = buildCategoryRows(alerts);
  const actionRows = buildActionRows(warnings);
  const weakSuppliers = [...suppliers]
    .sort((left, right) => left.reliabilityScore - right.reliabilityScore)
    .slice(0, 6);
  const pendingRequests = requests
    .filter((item) => item.status === "PENDING")
    .sort((left, right) => Date.parse(right.createdAt) - Date.parse(left.createdAt));
  const totalPendingQty = pendingRequests.reduce((sum, item) => sum + item.recommendedQty, 0);
  const stopBuyCount = warnings.filter((item) => item.recommendedAction === "CLEARANCE / STOP_BUY").length;
  const reorderCount = warnings.filter((item) => item.recommendedAction === "REORDER").length;
  const requestStatusCounts = {
    pending: requests.filter((item) => item.status === "PENDING").length,
    approved: requests.filter((item) => item.status === "APPROVED").length,
    rejected: requests.filter((item) => item.status === "REJECTED").length
  };
  const topCategory = categoryRows[0];
  const dominantAction = actionRows[0];
  const weakestSupplier = weakSuppliers[0];
  const usingLocalPrFallback = purchaseRequestQuery.isError && fallbackRequests.length > 0;
  const fallbackAiSummary =
    stripEvidenceSection(
    buildOperationalSummary({
      alerts,
      warnings,
      suppliers,
      requests,
      topCategory,
      dominantAction,
      weakestSupplier,
      requestStatusCounts,
      totalPendingQty
    })
  ) ?? "";
  const aiSummaryQuery = useQuery({
    queryKey: [
      "bi",
      "ai-summary",
      stateVersion,
      alerts.length,
      warnings.length,
      suppliers.length,
      requests.length,
      totalPendingQty
    ],
    queryFn: async () => {
      const response = await chatWithAgent(
        buildOperationalSummaryPrompt({
          alerts,
          warnings,
          suppliers,
          requests,
          topCategory,
          dominantAction,
          weakestSupplier,
          requestStatusCounts,
          totalPendingQty
        }),
        activeToken
      );

      return stripEvidenceSection(extractAgentReply(response.reply, response.raw));
    },
    enabled:
      Boolean(activeToken) &&
      (alertsQuery.isSuccess || alertsQuery.isError) &&
      (warningsQuery.isSuccess || warningsQuery.isError) &&
      (supplierQuery.isSuccess || supplierQuery.isError) &&
      (purchaseRequestQuery.isSuccess || purchaseRequestQuery.isError),
    retry: false,
    refetchOnWindowFocus: false,
    staleTime: 5 * 60 * 1000
  });

  return (
    <div className="space-y-6">
      <section className="grid gap-4 md:grid-cols-2 xl:grid-cols-4">
        <StatusCard
          label="Risk universe"
          value={formatInteger(alerts.length)}
          description="Live risky SKUs across low coverage and quality pressure."
          tone="critical"
          icon={<AlertTriangle className="h-5 w-5" />}
        />
        <StatusCard
          label="Reorder signals"
          value={formatInteger(reorderCount)}
          description="Warning engine recommendations that still favor replenishment."
          tone="watch"
          icon={<ShoppingCart className="h-5 w-5" />}
        />
        <StatusCard
          label="Stop-buy candidates"
          value={formatInteger(stopBuyCount)}
          description="SKUs where obsolete or lifecycle pressure is steering toward clearance."
          tone="critical"
          icon={<ArchiveX className="h-5 w-5" />}
        />
        <StatusCard
          label="Pending PR volume"
          value={formatInteger(totalPendingQty)}
          description={`${formatInteger(requestStatusCounts.pending)} pending PRs currently waiting in the cockpit.`}
          tone="success"
          icon={<ClipboardList className="h-5 w-5" />}
        />
      </section>

      <Card className="rounded-[28px]">
        <div className="flex items-start justify-between gap-4">
          <div>
            <div className="text-xs uppercase tracking-[0.24em] text-slate-500">AI summary</div>
            <h3 className="mt-2 text-2xl font-semibold text-slate-900">What the cockpit should focus on now</h3>
          </div>
          <Badge
            className={
              aiSummaryQuery.data
                ? "border-cyan-200 bg-cyan-100 text-cyan-800"
                : "border-amber-200 bg-amber-100 text-amber-800"
            }
          >
            {aiSummaryQuery.data ? "AI answered" : "Local fallback"}
          </Badge>
        </div>

        <div className="mt-4 rounded-3xl border border-black/5 bg-white/75 px-5 py-5">
          {aiSummaryQuery.isLoading ? (
            <div className="rounded-3xl border border-sky-200 bg-sky-50 px-4 py-4 text-sm leading-6 text-sky-800">
              Loading operational AI summary...
            </div>
          ) : aiSummaryQuery.data ? (
            <MarkdownContent
              content={aiSummaryQuery.data}
              className="space-y-4"
              paragraphClassName="whitespace-pre-wrap text-slate-700 leading-7"
              fallbackClassName="whitespace-pre-wrap text-slate-700 leading-7"
            />
          ) : (
            <MarkdownContent
              content={fallbackAiSummary}
              className="space-y-4"
              paragraphClassName="whitespace-pre-wrap text-slate-700 leading-7"
              fallbackClassName="whitespace-pre-wrap text-slate-700 leading-7"
            />
          )}
        </div>
      </Card>

      <section className="grid gap-6 xl:grid-cols-[1.1fr_0.9fr]">
        <Card className="rounded-[28px]">
          <div className="flex items-start justify-between gap-4">
            <div>
              <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Live insight stack</div>
              <h3 className="mt-2 text-2xl font-semibold text-slate-900">What needs attention first</h3>
            </div>
            <Badge className="border-cyan-200 bg-cyan-100 text-cyan-800">Live API derived</Badge>
          </div>

          <div className="mt-6 grid gap-4 md:grid-cols-3">
            <InsightCallout
              icon={<PackageSearch className="h-4 w-4" />}
              title="Top category cluster"
              body={
                topCategory
                  ? `${topCategory.label} is carrying ${formatInteger(topCategory.value)} flagged SKUs with average coverage at ${topCategory.meta}.`
                  : "Waiting for live alert data to identify the dominant risk cluster."
              }
            />
            <InsightCallout
              icon={<ShieldAlert className="h-4 w-4" />}
              title="Main intervention"
              body={
                dominantAction
                  ? `${dominantAction.label} is the current leading response across ${formatInteger(dominantAction.value)} warning(s).`
                  : "Waiting for the warning engine to determine the current intervention mix."
              }
            />
            <InsightCallout
              icon={<Truck className="h-4 w-4" />}
              title="Supplier watch"
              body={
                weakestSupplier
                  ? `${weakestSupplier.supplierId} is the weakest live supplier at score ${formatNumber(weakestSupplier.reliabilityScore, 2)} with ${formatInteger(weakestSupplier.backlogUnits)} backlog units.`
                  : "Waiting for supplier reliability data to identify the weakest partner."
              }
            />
          </div>
        </Card>

        <Card className="rounded-[28px]">
          <div className="flex items-start justify-between gap-4">
            <div>
              <div className="text-xs uppercase tracking-[0.24em] text-slate-500">PR pipeline</div>
              <h3 className="mt-2 text-2xl font-semibold text-slate-900">Approval flow snapshot</h3>
            </div>
            {usingLocalPrFallback ? (
              <Badge className="border-amber-200 bg-amber-100 text-amber-800">Local fallback</Badge>
            ) : (
              <Badge className="border-emerald-200 bg-emerald-100 text-emerald-800">Live PR API</Badge>
            )}
          </div>

          <div className="mt-6 grid gap-3 sm:grid-cols-3">
            <MiniMetric label="Pending" value={requestStatusCounts.pending} />
            <MiniMetric label="Approved" value={requestStatusCounts.approved} />
            <MiniMetric label="Rejected" value={requestStatusCounts.rejected} />
          </div>

          <div className="mt-5 rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
            <div className="text-xs uppercase tracking-[0.2em] text-slate-500">Pending volume</div>
            <div className="mt-2 text-3xl font-semibold text-slate-900">{formatInteger(totalPendingQty)} units</div>
            <p className="mt-2 text-sm leading-6 text-slate-600">
              The current queue is concentrated in {formatInteger(requestStatusCounts.pending)} pending request(s).
            </p>
          </div>
        </Card>
      </section>

      <section className="grid gap-6 xl:grid-cols-2">
        {alertsQuery.isLoading ? (
          <LoadingState
            title="Loading category concentration"
            description="Reading the live alert universe before plotting the category mix."
          />
        ) : alertsQuery.isError ? (
          <ErrorState
            title="Unable to load category concentration"
            description={getErrorMessage(alertsQuery.error)}
          />
        ) : categoryRows.length === 0 ? (
          <EmptyState
            title="No category risk concentration available"
            description="The alert endpoint returned no risky SKU data for the current thresholds."
          />
        ) : (
          <InsightBarCard
            title="Category risk concentration"
            badgeText={`${categoryRows.length} active categories`}
            rows={categoryRows}
          />
        )}

        {warningsQuery.isLoading ? (
          <LoadingState
            title="Loading action recommendation mix"
            description="Reading the warning engine before summarizing intervention actions."
          />
        ) : warningsQuery.isError ? (
          <ErrorState
            title="Unable to load action recommendation mix"
            description={getErrorMessage(warningsQuery.error)}
          />
        ) : actionRows.length === 0 ? (
          <EmptyState
            title="No warning actions available"
            description="The warning engine returned no live action recommendations."
          />
        ) : (
          <InsightBarCard
            title="Action recommendation mix"
            badgeText={`${warnings.length} warning records`}
            rows={actionRows}
          />
        )}
      </section>

      <section className="grid gap-6 xl:grid-cols-[0.9fr_1.1fr]">
        {supplierQuery.isLoading ? (
          <LoadingState
            title="Loading supplier pressure board"
            description="Reading the live supplier reliability view from Azure Functions."
          />
        ) : supplierQuery.isError ? (
          <ErrorState
            title="Unable to load supplier pressure board"
            description={getErrorMessage(supplierQuery.error)}
          />
        ) : weakSuppliers.length === 0 ? (
          <EmptyState
            title="No supplier pressure data available"
            description="The supplier reliability endpoint returned no rows."
          />
        ) : (
          <SupplierPressureCard suppliers={weakSuppliers} />
        )}

        {purchaseRequestQuery.isLoading && !fallbackRequests.length ? (
          <LoadingState
            title="Loading request backlog"
            description="Reading purchase requests before summarizing the queue."
          />
        ) : pendingRequests.length === 0 ? (
          <EmptyState
            title="No pending PR backlog"
            description="There are no purchase requests waiting for action at the moment."
          />
        ) : (
          <RequestBacklogCard requests={pendingRequests.slice(0, 6)} usingLocalPrFallback={usingLocalPrFallback} />
        )}
      </section>

      {alertsQuery.isLoading ? (
        <LoadingState
          title="Loading top-risk watchlist"
          description="Ranking the shortest lasting live SKUs into a watchlist view."
        />
      ) : alertsQuery.isError ? (
        <ErrorState title="Unable to load top-risk watchlist" description={getErrorMessage(alertsQuery.error)} />
      ) : alerts.length === 0 ? (
        <EmptyState
          title="No top-risk watchlist available"
          description="The alert endpoint returned no risky SKUs for the current thresholds."
        />
      ) : (
        <Card className="rounded-[28px]">
          <div className="flex items-start justify-between gap-4">
            <div>
              <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Risk watchlist</div>
              <h3 className="mt-2 text-2xl font-semibold text-slate-900">Top-risk SKU intensity</h3>
            </div>
            <Badge>{Math.min(alerts.length, 10)} SKU(s)</Badge>
          </div>
          <p className="mt-3 max-w-3xl text-sm leading-6 text-slate-600">
            The shortest stock-lasting items get the heaviest bars, so planners can spot the next escalation candidates fast.
          </p>

          <div className="mt-6 rounded-3xl border border-black/5 bg-white/75 px-5 py-5">
            <RiskBarChart alerts={alerts} />
          </div>
        </Card>
      )}
    </div>
  );
}

function InsightBarCard({
  title,
  badgeText,
  rows
}: {
  title: string;
  badgeText: string;
  rows: InsightRow[];
}) {
  const maxValue = Math.max(...rows.map((row) => row.value), 1);

  return (
    <Card className="rounded-[28px]">
      <div className="flex items-start justify-between gap-4">
        <div>
          <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Live analytics</div>
          <h3 className="mt-2 text-2xl font-semibold text-slate-900">{title}</h3>
        </div>
        <Badge>{badgeText}</Badge>
      </div>

      <div className="mt-6 space-y-4">
        {rows.map((row) => (
          <div key={row.label} className="rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
            <div className="flex items-start justify-between gap-4">
              <div>
                <div className="font-semibold text-slate-900">{row.label}</div>
                <div className="mt-1 text-sm text-slate-600">{row.meta}</div>
              </div>
              <Badge className={barTone(row.tone)}>{row.valueLabel}</Badge>
            </div>

            <div className="mt-4 h-3 rounded-full bg-slate-200">
              <div
                className={cn("h-3 rounded-full", barFillTone(row.tone))}
                style={{ width: `${Math.max(10, (row.value / maxValue) * 100)}%` }}
              />
            </div>
          </div>
        ))}
      </div>
    </Card>
  );
}

function SupplierPressureCard({ suppliers }: { suppliers: SupplierReliability[] }) {
  return (
    <Card className="rounded-[28px]">
      <div className="flex items-start justify-between gap-4">
        <div>
          <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Supplier pressure board</div>
          <h3 className="mt-2 text-2xl font-semibold text-slate-900">Weakest suppliers by live score</h3>
        </div>
        <Badge>{suppliers.length} supplier(s)</Badge>
      </div>

      <div className="mt-6 space-y-4">
        {suppliers.map((supplier) => (
          <div key={supplier.supplierId} className="rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
            <div className="flex items-start justify-between gap-3">
              <div>
                <div className="flex flex-wrap items-center gap-2">
                  <span className="font-semibold text-slate-900">{supplier.supplierId}</span>
                  <Badge className={supplierTone(supplier.reliabilityScore)}>
                    Score {formatNumber(supplier.reliabilityScore, 2)}
                  </Badge>
                </div>
                <div className="mt-3 grid gap-2 text-sm text-slate-600 sm:grid-cols-2">
                  <span>Backlog: {formatInteger(supplier.backlogUnits)} units</span>
                  <span>Fill rate: {formatPercent(supplier.fillRate)}</span>
                  <span>Overdue rate: {formatPercent(supplier.overdueRate)}</span>
                  <span>Open POs: {formatInteger(supplier.openPoCount)}</span>
                </div>
              </div>
              <div className="rounded-2xl border border-black/5 bg-slate-50 px-3 py-2 text-right text-xs uppercase tracking-[0.16em] text-slate-500">
                {formatInteger(supplier.poCount)} PO(s)
              </div>
            </div>
          </div>
        ))}
      </div>
    </Card>
  );
}

function RequestBacklogCard({
  requests,
  usingLocalPrFallback
}: {
  requests: PurchaseRequestRecord[];
  usingLocalPrFallback: boolean;
}) {
  return (
    <Card className="rounded-[28px]">
      <div className="flex items-start justify-between gap-4">
        <div>
          <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Request backlog</div>
          <h3 className="mt-2 text-2xl font-semibold text-slate-900">Pending PR queue detail</h3>
        </div>
        <Badge className={usingLocalPrFallback ? "border-amber-200 bg-amber-100 text-amber-800" : ""}>
          {usingLocalPrFallback ? "Local fallback" : "Live ordered queue"}
        </Badge>
      </div>

      <div className="mt-6 space-y-4">
        {requests.map((request) => (
          <div key={request.prId} className="rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
            <div className="flex items-start justify-between gap-3">
              <div>
                <div className="flex flex-wrap items-center gap-2">
                  <span className="font-semibold text-slate-900">{request.skuId}</span>
                  <Badge className="border-amber-200 bg-amber-100 text-amber-800">{request.status}</Badge>
                  <Badge className="border-black/5 bg-slate-100 text-slate-700">PR #{request.prId}</Badge>
                </div>
                <p className="mt-3 line-clamp-2 text-sm leading-6 text-slate-600">{request.reason}</p>
              </div>
              <div className="rounded-2xl border border-black/5 bg-slate-50 px-3 py-2 text-right text-xs uppercase tracking-[0.16em] text-slate-500">
                Qty {formatInteger(request.recommendedQty)}
              </div>
            </div>
          </div>
        ))}
      </div>
    </Card>
  );
}

function InsightCallout({
  icon,
  title,
  body
}: {
  icon: React.ReactNode;
  title: string;
  body: string;
}) {
  return (
    <div className="rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
      <div className="flex items-center gap-2 text-slate-700">
        <span className="rounded-2xl bg-slate-100 p-2">{icon}</span>
        <span className="text-sm font-semibold uppercase tracking-[0.16em]">{title}</span>
      </div>
      <p className="mt-4 text-sm leading-6 text-slate-600">{body}</p>
    </div>
  );
}

function MiniMetric({ label, value }: { label: string; value: number }) {
  return (
    <div className="rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
      <div className="text-xs uppercase tracking-[0.18em] text-slate-500">{label}</div>
      <div className="mt-3 text-2xl font-semibold text-slate-900">{formatInteger(value)}</div>
    </div>
  );
}

function buildCategoryRows(alerts: SkuAlert[]): InsightRow[] {
  const grouped = new Map<
    string,
    {
      count: number;
      lastingValues: number[];
      failureValues: number[];
    }
  >();

  for (const alert of alerts) {
    const bucket = grouped.get(alert.category) ?? { count: 0, lastingValues: [], failureValues: [] };
    bucket.count += 1;

    if (alert.stockLasting3m !== null) {
      bucket.lastingValues.push(alert.stockLasting3m);
    }

    if (alert.failureRate12m !== null) {
      bucket.failureValues.push(alert.failureRate12m);
    }

    grouped.set(alert.category, bucket);
  }

  return [...grouped.entries()]
    .map(([category, bucket]) => {
      const avgLasting = average(bucket.lastingValues);
      const avgFailure = average(bucket.failureValues);

      return {
        label: category,
        value: bucket.count,
        valueLabel: `${formatInteger(bucket.count)} SKU(s)`,
        meta: `Avg lasting ${formatNumber(avgLasting, 2)} m, avg failure ${formatPercent(avgFailure)}`,
        tone: avgFailure !== null && avgFailure > decisionThresholds.maxFailureRate ? "rose" : "amber"
      } satisfies InsightRow;
    })
    .sort((left, right) => right.value - left.value || compareNullableNumbers(left.meta, right.meta))
    .slice(0, 6);
}

function buildActionRows(warnings: SkuWarning[]): InsightRow[] {
  const grouped = new Map<
    string,
    {
      count: number;
      skuIds: string[];
    }
  >();

  for (const warning of warnings) {
    const label = actionLabels[warning.recommendedAction] ?? warning.recommendedAction;
    const bucket = grouped.get(label) ?? { count: 0, skuIds: [] };
    bucket.count += 1;
    bucket.skuIds.push(warning.skuId);
    grouped.set(label, bucket);
  }

  return [...grouped.entries()]
    .map(([label, bucket]) => ({
      label,
      value: bucket.count,
      valueLabel: `${formatInteger(bucket.count)} action(s)`,
      meta: `Examples: ${bucket.skuIds.slice(0, 3).join(", ")}`,
      tone: actionTone(label)
    }))
    .sort((left, right) => right.value - left.value)
    .slice(0, 5);
}

function average(values: number[]) {
  if (!values.length) {
    return null;
  }

  return values.reduce((sum, value) => sum + value, 0) / values.length;
}

function compareNullableNumbers(left: string, right: string) {
  return left.localeCompare(right);
}

function barTone(tone: InsightRow["tone"]) {
  if (tone === "rose") {
    return "border-rose-200 bg-rose-100 text-rose-800";
  }

  if (tone === "amber") {
    return "border-amber-200 bg-amber-100 text-amber-800";
  }

  if (tone === "sky") {
    return "border-sky-200 bg-sky-100 text-sky-800";
  }

  if (tone === "emerald") {
    return "border-emerald-200 bg-emerald-100 text-emerald-800";
  }

  return "border-black/5 bg-slate-100 text-slate-700";
}

function barFillTone(tone: InsightRow["tone"]) {
  if (tone === "rose") {
    return "bg-gradient-to-r from-rose-300 to-rose-500";
  }

  if (tone === "amber") {
    return "bg-gradient-to-r from-amber-300 to-amber-500";
  }

  if (tone === "sky") {
    return "bg-gradient-to-r from-sky-300 to-sky-500";
  }

  if (tone === "emerald") {
    return "bg-gradient-to-r from-emerald-300 to-emerald-500";
  }

  return "bg-gradient-to-r from-slate-300 to-slate-500";
}

function actionTone(label: string): InsightRow["tone"] {
  if (label === "Stop-buy / clearance") {
    return "rose";
  }

  if (label === "Reorder") {
    return "amber";
  }

  if (label === "QA review") {
    return "sky";
  }

  if (label === "Slow-down buy") {
    return "slate";
  }

  return "emerald";
}

function supplierTone(score: number) {
  if (score >= 80) {
    return "border-cyan-200 bg-cyan-100 text-cyan-800";
  }

  if (score >= 70) {
    return "border-amber-200 bg-amber-100 text-amber-800";
  }

  return "border-rose-200 bg-rose-100 text-rose-800";
}

function buildOperationalSummary(input: {
  alerts: SkuAlert[];
  warnings: SkuWarning[];
  suppliers: SupplierReliability[];
  requests: PurchaseRequestRecord[];
  topCategory?: InsightRow;
  dominantAction?: InsightRow;
  weakestSupplier?: SupplierReliability;
  requestStatusCounts: {
    pending: number;
    approved: number;
    rejected: number;
  };
  totalPendingQty: number;
}) {
  const { alerts, warnings, requests, topCategory, dominantAction, weakestSupplier, requestStatusCounts, totalPendingQty } =
    input;
  const lowCoverageCount = alerts.filter((item) => item.riskType === "LOW_COVERAGE" || item.riskType === "DUAL").length;
  const stopBuyCount = warnings.filter((item) => item.recommendedAction === "CLEARANCE / STOP_BUY").length;

  return [
    "### Decision",
    requestStatusCounts.pending > 0 ? "Prioritize open procurement risk and manager throughput." : "Monitor risk universe and supplier pressure; no PR queue pressure right now.",
    "",
    "### Insight Summary",
    `- ${formatInteger(alerts.length)} risky SKU(s) are live, with ${formatInteger(lowCoverageCount)} under direct coverage pressure.`,
    dominantAction
      ? `- ${dominantAction.label} is the dominant intervention pattern across ${dominantAction.valueLabel.toLowerCase()}.`
      : "- No warning action cluster is dominant right now.",
    weakestSupplier
      ? `- Supplier ${weakestSupplier.supplierId} is the weakest live partner at score ${formatNumber(weakestSupplier.reliabilityScore, 2)}.`
      : "- No supplier pressure hotspot is currently identified.",
    requestStatusCounts.pending > 0
      ? `- ${formatInteger(requestStatusCounts.pending)} pending PR(s) are waiting, totaling ${formatInteger(totalPendingQty)} units.`
      : "- No pending PR backlog is currently blocking the queue.",
    topCategory
      ? `- Top category cluster remains ${topCategory.label}.`
      : "- No category cluster available.",
    stopBuyCount > 0 ? `- ${formatInteger(stopBuyCount)} SKU(s) are already in stop-buy / clearance mode.` : "- No active stop-buy cluster."
  ].join("\n");
}

function buildOperationalSummaryPrompt(input: {
  alerts: SkuAlert[];
  warnings: SkuWarning[];
  suppliers: SupplierReliability[];
  requests: PurchaseRequestRecord[];
  topCategory?: InsightRow;
  dominantAction?: InsightRow;
  weakestSupplier?: SupplierReliability;
  requestStatusCounts: {
    pending: number;
    approved: number;
    rejected: number;
  };
  totalPendingQty: number;
}) {
  const { alerts, warnings, topCategory, dominantAction, weakestSupplier, requestStatusCounts, totalPendingQty } = input;
  const lowCoverageCount = alerts.filter((item) => item.riskType === "LOW_COVERAGE" || item.riskType === "DUAL").length;
  const stopBuyCount = warnings.filter((item) => item.recommendedAction === "CLEARANCE / STOP_BUY").length;
  const reorderCount = warnings.filter((item) => item.recommendedAction === "REORDER").length;

  return [
    "Summarize the current BC4 operational insights for an approver-friendly dashboard card.",
    "Return concise markdown with sections: ### Decision and ### Insight Summary only.",
    "Use short bullets only. Focus on what needs attention now across risks, suppliers, and PR queue.",
    `Risky SKU count: ${alerts.length}.`,
    `Low coverage count: ${lowCoverageCount}.`,
    `Warning count: ${warnings.length}.`,
    `Reorder recommendation count: ${reorderCount}.`,
    `Stop-buy count: ${stopBuyCount}.`,
    topCategory ? `Top category cluster: ${topCategory.label} (${topCategory.valueLabel}).` : "Top category cluster: none.",
    dominantAction ? `Dominant intervention: ${dominantAction.label} (${dominantAction.valueLabel}).` : "Dominant intervention: none.",
    weakestSupplier
      ? `Weakest supplier: ${weakestSupplier.supplierId}, score ${weakestSupplier.reliabilityScore.toFixed(2)}, backlog ${weakestSupplier.backlogUnits}.`
      : "Weakest supplier: none.",
    `PR counts -> pending ${requestStatusCounts.pending}, approved ${requestStatusCounts.approved}, rejected ${requestStatusCounts.rejected}.`,
    `Pending volume: ${totalPendingQty} units.`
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

  for (const key of ["output_text", "response", "text"]) {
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

function stripEvidenceSection(content: string | null) {
  if (!content) {
    return null;
  }

  return content
    .replace(/\n#+\s*Evidence[\s\S]*$/i, "")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}
