import type { PurchaseRequestRecord, SkuAlert, SkuMetrics } from "@/lib/api/types";
import { decisionThresholds } from "@/lib/config";

export interface InsightCardState {
  headline: string;
  summary: string;
  bullets: string[];
  recommendedQty: number;
  severity: "critical" | "watch" | "healthy";
}

export function buildInsight(metrics: SkuMetrics): InsightCardState {
  const recommendedQty = deriveRecommendedQty(metrics);
  const bullets = [
    `Sellable stock: ${metrics.sellableOnHand}; incoming in transit: ${metrics.incomingInTransit}.`,
    `3M AMS: ${metrics.ams3m.toFixed(2)}; 6M AMS: ${metrics.ams6m.toFixed(2)}.`,
    `3M stock lasting: ${formatMonths(metrics.stockLasting3m)}; 6M stock lasting: ${formatMonths(metrics.stockLasting6m)}.`,
    `Failure rate over 12 months: ${formatPercentage(metrics.failureRate12m)}.`
  ];

  if (metrics.stockLasting3m !== null && metrics.stockLasting3m < decisionThresholds.minLastingMonths) {
    return {
      headline: "Critical replenishment signal",
      summary: "Coverage is below the 1.5-month safety threshold, so the cockpit should prioritize replenishment planning.",
      bullets,
      recommendedQty,
      severity: "critical"
    };
  }

  if (metrics.failureRate12m !== null && metrics.failureRate12m > decisionThresholds.maxFailureRate) {
    return {
      headline: "Quality caution before replenishment",
      summary: "Demand remains active, but after-sales failure is above the BC4 threshold. Procurement should verify root cause before scaling buys.",
      bullets,
      recommendedQty,
      severity: "watch"
    };
  }

  if (metrics.stockLasting6m !== null && metrics.stockLasting6m > 12) {
    return {
      headline: "Potential obsolete or overstock warning",
      summary: "Coverage exceeds 12 months on the 6M view. This is flagged for manual review before another PR is released.",
      bullets,
      recommendedQty,
      severity: "watch"
    };
  }

  return {
    headline: "Stable replenishment posture",
    summary: "The SKU is not breaching the low-coverage or quality thresholds, but the cockpit keeps the metrics available for decision support.",
    bullets,
    recommendedQty,
    severity: "healthy"
  };
}

export function deriveRecommendedQty(metrics: SkuMetrics) {
  const targetCoverageMonths =
    metrics.failureRate12m !== null && metrics.failureRate12m > decisionThresholds.maxFailureRate ? 2 : 3;
  const targetUnits = metrics.ams3m * targetCoverageMonths;
  return Math.max(1, Math.ceil(targetUnits - metrics.totalStock));
}

export function buildPrJustification(record: PurchaseRequestRecord, metrics?: SkuMetrics | null) {
  if (!metrics) {
    return `PR ${record.prId} was created from the live Azure Function API. Metrics lookup is unavailable until the selected SKU is loaded.`;
  }

  const insight = buildInsight(metrics);
  return `${insight.headline}. Suggested quantity: ${insight.recommendedQty}. PR reason: ${record.reason}`;
}

export function getAlertStatusLabel(alert: SkuAlert) {
  switch (alert.riskType) {
    case "DUAL":
      return "Coverage + Quality";
    case "LOW_COVERAGE":
      return "Low Coverage";
    case "HIGH_FAILURE":
      return "High Failure";
    default:
      return "Watch";
  }
}

export function formatMonths(value: number | null) {
  if (value === null || Number.isNaN(value)) {
    return "N/A";
  }

  return `${value.toFixed(2)} months`;
}

export function formatPercentage(value: number | null) {
  if (value === null || Number.isNaN(value)) {
    return "N/A";
  }

  return `${(value * 100).toFixed(2)}%`;
}
