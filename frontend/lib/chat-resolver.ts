"use client";

import { toast } from "sonner";

import {
  chatWithAgent,
  createPurchaseRequest,
  getSeasonalPlan,
  getSkuAlerts,
  getSkuMetrics,
  getSkuWarnings,
  getSupplierReliability
} from "@/lib/api/procurement";
import { decisionThresholds } from "@/lib/config";
import { buildInsight, deriveRecommendedQty } from "@/lib/insights";
import { persistPurchaseRequest } from "@/lib/pr-store";
import { getErrorMessage } from "@/lib/utils";

export const starterPrompts = [
  "List risky SKUs",
  "Show seasonal plan for SKU0015",
  "Explain SKU0015",
  "Generate PR for SKU0015",
  "Show supplier reliability",
  "Show obsolete warnings"
];

export interface ChatResolveResult {
  content: string;
  citations?: string[];
  nextSkuId?: string | null;
  sourceKind: "ai" | "local";
}

export async function resolvePromptWithFallback(
  prompt: string,
  lastSkuId: string | null,
  manualToken: string
): Promise<ChatResolveResult> {
  try {
    const response = await chatWithAgent(prompt, manualToken.trim() || undefined);
    return {
      content: extractAgentReply(response.reply, response.raw),
      nextSkuId: prompt.match(/sku\d{4}/i)?.[0]?.toUpperCase() ?? lastSkuId,
      sourceKind: "ai"
    } satisfies ChatResolveResult;
  } catch (error) {
    toast.warning("Real agent unavailable, using local fallback", {
      description: getErrorMessage(error)
    });
    return resolvePromptLocally(prompt, lastSkuId);
  }
}

async function resolvePromptLocally(prompt: string, lastSkuId: string | null): Promise<ChatResolveResult> {
  const normalized = prompt.toLowerCase();
  const matchedSku = prompt.match(/sku\d{4}/i)?.[0]?.toUpperCase() ?? lastSkuId;

  if (/(historical sales|trend)/i.test(normalized)) {
    return {
      content:
        "That request needs a backend capability that does not exist yet. The current frontend cannot safely answer deep historical trend analysis from the current live endpoints alone.",
      citations: ["Required: /api/chat or dedicated analytics endpoints."],
      sourceKind: "local"
    };
  }

  if (/(seasonal|festive|promotion|cny|chinese new year|buffer)/i.test(normalized)) {
    if (!matchedSku) {
      return {
        content: "Name a SKU like SKU0015 and I will load its live seasonal plan.",
        citations: ["Supported: Show seasonal plan for SKU0015"],
        sourceKind: "local"
      };
    }

    const plan = await getSeasonalPlan(matchedSku, {
      horizonDays: 90,
      targetCoverMonths: 3
    });
    const topEvents = plan.matchedEvents.slice(0, 3);

    return {
      content:
        plan.matchedEvents.length > 0
          ? `${matchedSku} has ${plan.matchedEvents.length} matched seasonal event(s). Uplift is ${plan.upliftFactor.toFixed(
              2
            )}x and the live recommended quantity is ${plan.recommendedQty}.`
          : `${matchedSku} has no matched promotion in the 90-day horizon. The live seasonal planner stays at ${plan.upliftFactor.toFixed(
              2
            )}x uplift and recommends ${plan.recommendedQty} units.`,
      citations: [
        `Seasonal AMS 3M: ${plan.seasonalAms3m.toFixed(2)}`,
        `Target demand units: ${plan.targetDemandUnits.toFixed(2)}`,
        `Incoming in transit: ${plan.incomingInTransit}`
      ].concat(
        topEvents.map(
          (event) =>
            `${event.eventName}: ${event.startDate} to ${event.endDate}, scope ${event.categoryScope}, uplift ${event.upliftMultiplier.toFixed(
              2
            )}x`
        )
      ),
      nextSkuId: matchedSku,
      sourceKind: "local"
    };
  }

  if (/(supplier reliability|lead time|supplier score|supplier performance)/i.test(normalized)) {
    const suppliers = await getSupplierReliability(5);
    const top = suppliers.items.slice(0, 5);
    return {
      content: `Top live suppliers by reliability score: ${top
        .map(
          (item) =>
            `${item.supplierId} (score ${item.reliabilityScore.toFixed(2)}, fill ${(item.fillRate * 100).toFixed(2)}%)`
        )
        .join("; ")}.`,
      citations: top.map(
        (item) =>
          `${item.supplierId}: overdue ${(item.overdueRate * 100).toFixed(2)}%, backlog ${item.backlogUnits}, avg ETA ${
            item.avgEtaLeadDays?.toFixed(2) ?? "N/A"
          } days`
      ),
      sourceKind: "local"
    };
  }

  if (/(obsolete|warning|slow mover|overstock|stockout|quality risk|early warning|clearance|stop buy)/i.test(normalized)) {
    const warnings = await getSkuWarnings({
      obsoleteDays: decisionThresholds.obsoleteDays,
      slowDays: decisionThresholds.slowMoverDays,
      minLasting: decisionThresholds.minLastingMonths,
      maxFailure: decisionThresholds.maxFailureRate,
      overstockMonths: decisionThresholds.overstockMonths,
      limit: 10
    });

    let filtered = warnings.items;
    let label = "warning";

    if (/obsolete|clearance|stop buy/i.test(normalized)) {
      filtered = warnings.items.filter((item) => item.obsoleteRisk);
      label = "obsolete risk";
    } else if (/slow mover/i.test(normalized)) {
      filtered = warnings.items.filter((item) => item.slowMover);
      label = "slow mover";
    } else if (/overstock/i.test(normalized)) {
      filtered = warnings.items.filter((item) => item.overstock);
      label = "overstock";
    } else if (/stockout/i.test(normalized)) {
      filtered = warnings.items.filter((item) => item.stockoutRisk);
      label = "stockout risk";
    } else if (/quality risk/i.test(normalized)) {
      filtered = warnings.items.filter((item) => item.qualityRisk);
      label = "quality risk";
    } else if (/early warning/i.test(normalized)) {
      label = "early warning";
    }

    const top = filtered.slice(0, 5);

    if (!top.length) {
      return {
        content: `No live ${label} items matched the current thresholds from /api/sku/warnings.`,
        citations: [
          `Thresholds: obsolete ${decisionThresholds.obsoleteDays}d, slow mover ${decisionThresholds.slowMoverDays}d, min lasting ${decisionThresholds.minLastingMonths}m, max failure ${(
            decisionThresholds.maxFailureRate * 100
          ).toFixed(1)}%, overstock ${decisionThresholds.overstockMonths}m.`
        ],
        sourceKind: "local"
      };
    }

    return {
      content: `I found ${filtered.length} ${label} SKU(s). Top items: ${top
        .map((item) => `${item.skuId} (${item.recommendedAction}, ${item.stockLasting3m?.toFixed(2) ?? "N/A"}m lasting)`)
        .join("; ")}.`,
      citations: top.map(
        (item) =>
          `${item.skuId}: last sale ${item.daysSinceLastSale ?? "N/A"}d ago, sales 90d ${item.sales90d}, failure ${(
            (item.failureRate12m ?? 0) * 100
          ).toFixed(2)}%, action ${item.recommendedAction}`
      ),
      nextSkuId: top[0]?.skuId ?? matchedSku,
      sourceKind: "local"
    };
  }

  if (/(list|show).*(risky|risk|alert)|risky sku/.test(normalized)) {
    const alerts = await getSkuAlerts();
    const top = alerts.items.slice(0, 5);
    return {
      content: `I found ${alerts.items.length} live risky SKUs. Top items: ${top
        .map((item) => `${item.skuId} (${item.category}, ${item.stockLasting3m?.toFixed(2) ?? "N/A"}m lasting)`)
        .join("; ")}.`,
      citations: top.map(
        (item) =>
          `${item.skuId}: lasting ${item.stockLasting3m?.toFixed(2) ?? "N/A"}m, failure ${(
            (item.failureRate12m ?? 0) * 100
          ).toFixed(2)}%`
      ),
      nextSkuId: top[0]?.skuId,
      sourceKind: "local"
    };
  }

  if (/(explain|why|detail)/.test(normalized) || (!!matchedSku && !/(generate|create).*(pr)/.test(normalized))) {
    if (!matchedSku) {
      return {
        content: "Name a SKU like SKU0015 and I will explain it using the live metrics endpoint.",
        citations: ["Supported: Explain SKU0015"],
        sourceKind: "local"
      };
    }

    const metrics = await getSkuMetrics(matchedSku);
    const insight = buildInsight(metrics);
    return {
      content: `${matchedSku}: ${insight.headline}. ${insight.summary}`,
      citations: insight.bullets,
      nextSkuId: matchedSku,
      sourceKind: "local"
    };
  }

  if (/(generate|create).*(pr)/.test(normalized)) {
    if (!matchedSku) {
      return {
        content: "I need a SKU id to create a PR. Example: Generate PR for SKU0015.",
        citations: ["Supported: Generate PR for SKU0015"],
        sourceKind: "local"
      };
    }

    const metrics = await getSkuMetrics(matchedSku);
    const insight = buildInsight(metrics);
    const parsedQty = prompt.match(/qty\s*(\d+)/i)?.[1] ?? prompt.match(/(\d+)\s*(units|pcs|pieces)/i)?.[1];
    const quantity = parsedQty ? Number(parsedQty) : deriveRecommendedQty(metrics);
    const becauseIndex = normalized.indexOf("because");
    const reason =
      becauseIndex >= 0 ? prompt.slice(becauseIndex).trim() : `${insight.headline}. ${insight.summary}`;

    const record = await createPurchaseRequest({
      skuId: matchedSku,
      recommendedQty: quantity,
      reason
    });
    persistPurchaseRequest(record);

    return {
      content: `PR ${record.prId} created for ${matchedSku} with quantity ${record.recommendedQty}. Status: ${record.status}.`,
      citations: [
        `Reason: ${reason}`,
        `3M lasting: ${metrics.stockLasting3m?.toFixed(2) ?? "N/A"} months`,
        `Failure rate: ${((metrics.failureRate12m ?? 0) * 100).toFixed(2)}%`
      ],
      nextSkuId: matchedSku,
      sourceKind: "local"
    };
  }

  return {
    content:
      "I can help with five live intents right now: list risky SKUs, show seasonal plans, show obsolete or warning signals, explain a SKU, and generate a PR. Anything broader still needs a dedicated /api/chat or analytics endpoint.",
    citations: [
      "Try: List risky SKUs",
      "Try: Show seasonal plan for SKU0015",
      "Try: Show obsolete warnings",
      "Try: Explain SKU0015",
      "Try: Generate PR for SKU0015"
    ],
    sourceKind: "local"
  };
}

function extractAgentReply(reply: string | null, raw: unknown) {
  if (reply && reply.trim()) {
    return reply.trim();
  }

  const fallback = tryExtractRawText(raw);
  if (fallback) {
    return fallback;
  }

  return "The agent returned a response payload, but no readable reply text was extracted.";
}

function tryExtractRawText(raw: unknown): string | null {
  if (typeof raw === "string" && raw.trim()) {
    return raw.trim();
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
  if (Array.isArray(output)) {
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

    if (textParts.length) {
      return textParts.join("\n\n");
    }
  }

  return null;
}
