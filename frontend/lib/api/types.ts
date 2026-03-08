export type NumericField = number | string | null;

export interface SkuAlertsResponseApi {
  min_lasting: NumericField;
  max_failure: NumericField;
  items: SkuAlertApi[];
}

export interface SkuAlertApi {
  sku_id: string;
  category: string;
  supplier_id: string;
  total_stock: NumericField;
  ams_3m: NumericField;
  stock_lasting_3m: NumericField;
  failure_rate_12m: NumericField;
}

export interface SkuMetricsApi {
  sku_id: string;
  category: string;
  supplier_id: string;
  sellable_on_hand: NumericField;
  excluded_on_hand: NumericField;
  incoming_in_transit: NumericField;
  total_stock: NumericField;
  ams_3m: NumericField;
  ams_6m: NumericField;
  stock_lasting_3m: NumericField;
  stock_lasting_6m: NumericField;
  failure_rate_12m: NumericField;
}

export interface PurchaseRequestResponseApi {
  pr_id: number;
  created_at: string;
  sku_id: string;
  recommended_qty: NumericField;
  reason?: string;
  status: string;
  approver?: string | null;
  decided_at?: string | null;
  comment?: string | null;
}

export interface PurchaseRequestListResponseApi {
  items: PurchaseRequestResponseApi[];
  limit: number;
  offset: number;
}

export interface DeletePurchaseRequestResponseApi {
  deleted: boolean;
  pr_id: number;
}

export interface SupplierReliabilityResponseApi {
  items: SupplierReliabilityApi[];
  limit: number;
}

export interface SupplierReliabilityApi {
  supplier_id: string;
  po_count: NumericField;
  open_po_count: NumericField;
  overdue_po_count: NumericField;
  overdue_rate: NumericField;
  total_ordered_units: NumericField;
  total_received_units: NumericField;
  fill_rate: NumericField;
  backlog_units: NumericField;
  avg_eta_lead_days: NumericField;
  reliability_score: NumericField;
}

export interface SkuWarningsResponseApi {
  items: SkuWarningApi[];
}

export interface SeasonalPlanApi {
  as_of_date: string;
  sku_id: string;
  category: string;
  supplier_id: string;
  ams_3m: NumericField;
  total_stock: NumericField;
  incoming_in_transit: NumericField;
  uplift_factor: NumericField;
  seasonal_ams_3m: NumericField;
  target_demand_units: NumericField;
  recommended_qty: NumericField;
  matched_events: SeasonalPlanEventApi[];
}

export interface SeasonalPlanEventApi {
  event_name: string;
  start_date: string;
  end_date: string;
  category_scope: string;
  uplift_multiplier: NumericField;
}

export interface SkuWarningApi {
  sku_id: string;
  category: string;
  supplier_id: string;
  lifecycle_status: string | null;
  total_stock: NumericField;
  ams_3m: NumericField;
  stock_lasting_3m: NumericField;
  failure_rate_12m: NumericField;
  as_of_date: string;
  last_sale_date: string | null;
  days_since_last_sale: NumericField;
  sales_30d: NumericField;
  sales_90d: NumericField;
  obsolete_risk: boolean | string;
  slow_mover: boolean | string;
  overstock: boolean | string;
  stockout_risk: boolean | string;
  quality_risk: boolean | string;
  recommended_action: string;
}

export interface PurchaseRequestInput {
  skuId: string;
  recommendedQty: number;
  reason: string;
}

export type RiskType = "LOW_COVERAGE" | "HIGH_FAILURE" | "DUAL" | "WATCH";
export type PurchaseRequestStatus = "PENDING" | "APPROVED" | "REJECTED";

export interface SkuAlert {
  skuId: string;
  category: string;
  supplierId: string;
  totalStock: number;
  ams3m: number;
  stockLasting3m: number | null;
  failureRate12m: number | null;
  riskType: RiskType;
}

export interface SkuMetrics {
  skuId: string;
  category: string;
  supplierId: string;
  sellableOnHand: number;
  excludedOnHand: number;
  incomingInTransit: number;
  totalStock: number;
  ams3m: number;
  ams6m: number;
  stockLasting3m: number | null;
  stockLasting6m: number | null;
  failureRate12m: number | null;
}

export interface PurchaseRequestRecord {
  prId: number;
  createdAt: string;
  skuId: string;
  recommendedQty: number;
  reason: string;
  status: PurchaseRequestStatus;
  approver?: string;
  comment?: string;
  decidedAt?: string;
  updatedAt?: string;
  origin: "live";
}

export interface SupplierReliability {
  supplierId: string;
  poCount: number;
  openPoCount: number;
  overduePoCount: number;
  overdueRate: number;
  totalOrderedUnits: number;
  totalReceivedUnits: number;
  fillRate: number;
  backlogUnits: number;
  avgEtaLeadDays: number | null;
  reliabilityScore: number;
}

export type WarningAction = "CLEARANCE / STOP_BUY" | "REORDER" | "QA_REVIEW" | "SLOW_DOWN_BUY" | "OK";

export interface SkuWarning {
  skuId: string;
  category: string;
  supplierId: string;
  lifecycleStatus: string | null;
  totalStock: number;
  ams3m: number;
  stockLasting3m: number | null;
  failureRate12m: number | null;
  asOfDate: string;
  lastSaleDate: string | null;
  daysSinceLastSale: number | null;
  sales30d: number;
  sales90d: number;
  obsoleteRisk: boolean;
  slowMover: boolean;
  overstock: boolean;
  stockoutRisk: boolean;
  qualityRisk: boolean;
  recommendedAction: WarningAction | string;
}

export interface SeasonalPlanEvent {
  eventName: string;
  startDate: string;
  endDate: string;
  categoryScope: string;
  upliftMultiplier: number;
}

export interface SeasonalPlan {
  asOfDate: string;
  skuId: string;
  category: string;
  supplierId: string;
  ams3m: number;
  totalStock: number;
  incomingInTransit: number;
  upliftFactor: number;
  seasonalAms3m: number;
  targetDemandUnits: number;
  recommendedQty: number;
  matchedEvents: SeasonalPlanEvent[];
}

export interface ChatMessage {
  id: string;
  role: "user" | "assistant";
  content: string;
  citations?: string[];
  status?: "done" | "loading";
  sourceKind?: "ai" | "local";
}

export interface ChatProxyResponse {
  reply: string | null;
  raw: unknown;
  auth_mode?: string;
}

export interface IngestRunPlaceholder {
  runId: string;
  timestamp: string;
  status: "BACKEND_REQUIRED";
  tables: Array<{ table: string; rowsLoaded: string; errors: string }>;
}
