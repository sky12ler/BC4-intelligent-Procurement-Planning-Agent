import { ApiError, apiRequest } from "@/lib/api/client";
import type {
  ChatProxyResponse,
  DeletePurchaseRequestResponseApi,
  SeasonalPlan,
  SeasonalPlanApi,
  SeasonalPlanEventApi,
  PurchaseRequestInput,
  PurchaseRequestListResponseApi,
  PurchaseRequestRecord,
  PurchaseRequestResponseApi,
  RiskType,
  SkuAlert,
  SkuAlertApi,
  SkuAlertsResponseApi,
  SkuMetrics,
  SkuMetricsApi,
  SkuWarning,
  SkuWarningApi,
  SkuWarningsResponseApi,
  SupplierReliability,
  SupplierReliabilityApi,
  SupplierReliabilityResponseApi
} from "@/lib/api/types";
import { decisionThresholds, publicConfig } from "@/lib/config";

export async function getSkuAlerts(
  minLasting = decisionThresholds.minLastingMonths,
  maxFailure = decisionThresholds.maxFailureRate
) {
  const response = await apiRequest<SkuAlertsResponseApi>(
    `/api/sku/alerts?min_lasting=${minLasting}&max_failure=${maxFailure}`
  );

  return {
    minLasting: parseNumber(response.min_lasting) ?? minLasting,
    maxFailure: parseNumber(response.max_failure) ?? maxFailure,
    items: response.items.map(normalizeAlert)
  };
}

export async function getSkuMetrics(skuId: string) {
  const response = await apiRequest<SkuMetricsApi>(`/api/sku/${skuId}/metrics`);
  return normalizeMetrics(response);
}

export async function createPurchaseRequest(input: PurchaseRequestInput): Promise<PurchaseRequestRecord> {
  const response = await apiRequest<PurchaseRequestResponseApi>("/api/pr", {
    method: "POST",
    body: JSON.stringify({
      sku_id: input.skuId,
      recommended_qty: input.recommendedQty,
      reason: input.reason
    })
  });

  return normalizePurchaseRequest(response, input.reason);
}

export async function getPurchaseRequests(options?: {
  status?: "PENDING" | "APPROVED" | "REJECTED";
  skuId?: string;
  limit?: number;
  offset?: number;
}) {
  const search = new URLSearchParams();

  if (options?.status) {
    search.set("status", options.status);
  }

  if (options?.skuId) {
    search.set("sku_id", options.skuId);
  }

  if (options?.limit) {
    search.set("limit", String(options.limit));
  }

  if (options?.offset) {
    search.set("offset", String(options.offset));
  }

  const query = search.toString();
  const response = await apiRequest<PurchaseRequestListResponseApi>(`/api/pr${query ? `?${query}` : ""}`);

  return {
    items: response.items.map((item) => normalizePurchaseRequest(item)),
    limit: response.limit,
    offset: response.offset
  };
}

export async function getSupplierReliability(limit = 10) {
  const response = await apiRequest<SupplierReliabilityResponseApi>(`/api/suppliers/reliability?limit=${limit}`);

  return {
    items: response.items.map((item) => normalizeSupplierReliability(item)),
    limit: response.limit
  };
}

export async function getSkuWarnings(options?: {
  obsoleteDays?: number;
  slowDays?: number;
  minLasting?: number;
  maxFailure?: number;
  overstockMonths?: number;
  limit?: number;
}) {
  const search = new URLSearchParams();

  if (options?.obsoleteDays !== undefined) {
    search.set("obsolete_days", String(options.obsoleteDays));
  }

  if (options?.slowDays !== undefined) {
    search.set("slow_days", String(options.slowDays));
  }

  if (options?.minLasting !== undefined) {
    search.set("min_lasting", String(options.minLasting));
  }

  if (options?.maxFailure !== undefined) {
    search.set("max_failure", String(options.maxFailure));
  }

  if (options?.overstockMonths !== undefined) {
    search.set("overstock_months", String(options.overstockMonths));
  }

  if (options?.limit !== undefined) {
    search.set("limit", String(options.limit));
  }

  const query = search.toString();
  const response = await apiRequest<SkuWarningsResponseApi>(`/api/sku/warnings${query ? `?${query}` : ""}`);

  return {
    items: response.items.map((item) => normalizeWarning(item))
  };
}

export async function getSeasonalPlan(
  skuId: string,
  options?: {
    horizonDays?: number;
    targetCoverMonths?: number;
  }
) {
  const search = new URLSearchParams();

  if (options?.horizonDays !== undefined) {
    search.set("horizon_days", String(options.horizonDays));
  }

  if (options?.targetCoverMonths !== undefined) {
    search.set("target_cover_months", String(options.targetCoverMonths));
  }

  const query = search.toString();
  const response = await apiRequest<SeasonalPlanApi>(`/api/sku/${skuId}/seasonal_plan${query ? `?${query}` : ""}`);
  return normalizeSeasonalPlan(response);
}

export async function updatePurchaseRequest(input: {
  prId: number;
  status: "APPROVED" | "REJECTED";
  approver: string;
  comment?: string;
}) {
  if (!publicConfig.managerKey) {
    throw new ApiError("Missing NEXT_PUBLIC_MANAGER_KEY. The approver PATCH request cannot be authorized.");
  }

  const response = await apiRequest<PurchaseRequestResponseApi>(`/api/pr/${input.prId}`, {
    method: "PATCH",
    headers: {
      "x-manager-key": publicConfig.managerKey
    },
    body: JSON.stringify({
      status: input.status,
      approver: input.approver,
      comment: input.comment ?? ""
    })
  });

  return normalizePurchaseRequest(response);
}

export async function editPurchaseRequest(input: {
  prId: number;
  recommendedQty?: number;
  reason?: string;
}) {
  if (!publicConfig.requesterKey) {
    throw new ApiError(
      "Missing NEXT_PUBLIC_REQUESTER_KEY. The requester edit request cannot be authorized."
    );
  }

  const response = await apiRequest<PurchaseRequestResponseApi>(`/api/pr/${input.prId}/edit`, {
    method: "PATCH",
    headers: {
      "x-requester-key": publicConfig.requesterKey
    },
    body: JSON.stringify({
      recommended_qty: input.recommendedQty,
      reason: input.reason
    })
  });

  return normalizePurchaseRequest(response);
}

export async function deletePurchaseRequest(prId: number) {
  if (!publicConfig.requesterKey) {
    throw new ApiError(
      "Missing NEXT_PUBLIC_REQUESTER_KEY. The requester delete request cannot be authorized."
    );
  }

  const response = await apiRequest<DeletePurchaseRequestResponseApi>(`/api/pr/${prId}`, {
    method: "DELETE",
    headers: {
      "x-requester-key": publicConfig.requesterKey
    }
  });

  return {
    deleted: response.deleted,
    prId: response.pr_id
  };
}

export async function chatWithAgent(message: string, bearerToken?: string) {
  return apiRequest<ChatProxyResponse>("/api/chat", {
    method: "POST",
    timeoutMs: 60_000,
    headers: bearerToken
      ? {
          Authorization: `Bearer ${bearerToken.trim()}`
        }
      : undefined,
    body: JSON.stringify({ message })
  });
}

export function parseNumber(value: number | string | null | undefined) {
  if (value === null || value === undefined || value === "") {
    return null;
  }

  const parsed = typeof value === "number" ? value : Number(value);
  return Number.isFinite(parsed) ? parsed : null;
}

function parseBoolean(value: boolean | string | null | undefined) {
  if (typeof value === "boolean") {
    return value;
  }

  if (typeof value === "string") {
    return value.toLowerCase() === "true";
  }

  return false;
}

function normalizeAlert(item: SkuAlertApi): SkuAlert {
  const stockLasting3m = parseNumber(item.stock_lasting_3m);
  const failureRate12m = parseNumber(item.failure_rate_12m);

  return {
    skuId: item.sku_id,
    category: item.category,
    supplierId: item.supplier_id,
    totalStock: parseNumber(item.total_stock) ?? 0,
    ams3m: parseNumber(item.ams_3m) ?? 0,
    stockLasting3m,
    failureRate12m,
    riskType: deriveRiskType(stockLasting3m, failureRate12m)
  };
}

function normalizeMetrics(item: SkuMetricsApi): SkuMetrics {
  return {
    skuId: item.sku_id,
    category: item.category,
    supplierId: item.supplier_id,
    sellableOnHand: parseNumber(item.sellable_on_hand) ?? 0,
    excludedOnHand: parseNumber(item.excluded_on_hand) ?? 0,
    incomingInTransit: parseNumber(item.incoming_in_transit) ?? 0,
    totalStock: parseNumber(item.total_stock) ?? 0,
    ams3m: parseNumber(item.ams_3m) ?? 0,
    ams6m: parseNumber(item.ams_6m) ?? 0,
    stockLasting3m: parseNumber(item.stock_lasting_3m),
    stockLasting6m: parseNumber(item.stock_lasting_6m),
    failureRate12m: parseNumber(item.failure_rate_12m)
  };
}

function deriveRiskType(stockLasting3m: number | null, failureRate12m: number | null): RiskType {
  const lowCoverage = stockLasting3m !== null && stockLasting3m < decisionThresholds.minLastingMonths;
  const highFailure = failureRate12m !== null && failureRate12m > decisionThresholds.maxFailureRate;

  if (lowCoverage && highFailure) {
    return "DUAL";
  }

  if (lowCoverage) {
    return "LOW_COVERAGE";
  }

  if (highFailure) {
    return "HIGH_FAILURE";
  }

  return "WATCH";
}

function normalizeStatus(status: string): PurchaseRequestRecord["status"] {
  if (status === "APPROVED" || status === "REJECTED") {
    return status;
  }

  return "PENDING";
}

function normalizePurchaseRequest(item: PurchaseRequestResponseApi, fallbackReason = ""): PurchaseRequestRecord {
  return {
    prId: item.pr_id,
    createdAt: item.created_at,
    skuId: item.sku_id,
    recommendedQty: parseNumber(item.recommended_qty) ?? 0,
    reason: item.reason ?? fallbackReason,
    status: normalizeStatus(item.status),
    approver: item.approver ?? undefined,
    comment: item.comment ?? undefined,
    decidedAt: item.decided_at ?? undefined,
    origin: "live"
  };
}

function normalizeSupplierReliability(item: SupplierReliabilityApi): SupplierReliability {
  return {
    supplierId: item.supplier_id,
    poCount: parseNumber(item.po_count) ?? 0,
    openPoCount: parseNumber(item.open_po_count) ?? 0,
    overduePoCount: parseNumber(item.overdue_po_count) ?? 0,
    overdueRate: parseNumber(item.overdue_rate) ?? 0,
    totalOrderedUnits: parseNumber(item.total_ordered_units) ?? 0,
    totalReceivedUnits: parseNumber(item.total_received_units) ?? 0,
    fillRate: parseNumber(item.fill_rate) ?? 0,
    backlogUnits: parseNumber(item.backlog_units) ?? 0,
    avgEtaLeadDays: parseNumber(item.avg_eta_lead_days),
    reliabilityScore: parseNumber(item.reliability_score) ?? 0
  };
}

function normalizeWarning(item: SkuWarningApi): SkuWarning {
  return {
    skuId: item.sku_id,
    category: item.category,
    supplierId: item.supplier_id,
    lifecycleStatus: item.lifecycle_status,
    totalStock: parseNumber(item.total_stock) ?? 0,
    ams3m: parseNumber(item.ams_3m) ?? 0,
    stockLasting3m: parseNumber(item.stock_lasting_3m),
    failureRate12m: parseNumber(item.failure_rate_12m),
    asOfDate: item.as_of_date,
    lastSaleDate: item.last_sale_date,
    daysSinceLastSale: parseNumber(item.days_since_last_sale),
    sales30d: parseNumber(item.sales_30d) ?? 0,
    sales90d: parseNumber(item.sales_90d) ?? 0,
    obsoleteRisk: parseBoolean(item.obsolete_risk),
    slowMover: parseBoolean(item.slow_mover),
    overstock: parseBoolean(item.overstock),
    stockoutRisk: parseBoolean(item.stockout_risk),
    qualityRisk: parseBoolean(item.quality_risk),
    recommendedAction: item.recommended_action
  };
}

function normalizeSeasonalPlan(item: SeasonalPlanApi): SeasonalPlan {
  return {
    asOfDate: item.as_of_date,
    skuId: item.sku_id,
    category: item.category,
    supplierId: item.supplier_id,
    ams3m: parseNumber(item.ams_3m) ?? 0,
    totalStock: parseNumber(item.total_stock) ?? 0,
    incomingInTransit: parseNumber(item.incoming_in_transit) ?? 0,
    upliftFactor: parseNumber(item.uplift_factor) ?? 1,
    seasonalAms3m: parseNumber(item.seasonal_ams_3m) ?? 0,
    targetDemandUnits: parseNumber(item.target_demand_units) ?? 0,
    recommendedQty: parseNumber(item.recommended_qty) ?? 0,
    matchedEvents: (item.matched_events ?? []).map(normalizeSeasonalEvent)
  };
}

function normalizeSeasonalEvent(item: SeasonalPlanEventApi) {
  return {
    eventName: item.event_name,
    startDate: item.start_date,
    endDate: item.end_date,
    categoryScope: item.category_scope,
    upliftMultiplier: parseNumber(item.uplift_multiplier) ?? 1
  };
}
