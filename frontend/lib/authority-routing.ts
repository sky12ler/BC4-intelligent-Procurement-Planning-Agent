import type { PurchaseRequestRecord, SkuMetrics } from "@/lib/api/types";
import { formatInteger, formatNumber, formatPercent } from "@/lib/utils";

export type AuthorityRoute = {
  to: string[];
  cc: string[];
  label: string;
};

export type AuthorityRoutingConfig = {
  bySkuId: Record<string, AuthorityRoute>;
  bySupplierId: Record<string, AuthorityRoute>;
  byCategory: Record<string, AuthorityRoute>;
  defaultRoute: AuthorityRoute;
};

export type ResolvedAuthorityRoute = AuthorityRoute & {
  source: "skuId" | "supplierId" | "category" | "default";
  matchKey: string;
};

export type DraftEmailPayload = {
  to: string[];
  cc: string[];
  subject: string;
  body: string;
};

const authorityRoutingConfig: AuthorityRoutingConfig = {
  bySkuId: {
    SKU0015: {
      label: "Urgent replenishment lane",
      to: ["urgent.procurement@bc4.demo"],
      cc: ["buyer.blender@bc4.demo", "procurement.manager@bc4.demo"]
    },
    SKU0028: {
      label: "QA review board",
      to: ["qa.board@bc4.demo"],
      cc: ["buyer.blender@bc4.demo", "procurement.manager@bc4.demo"]
    }
  },
  bySupplierId: {
    S001: {
      label: "Supplier S001 principal desk",
      to: ["principal.s001@bc4.demo"],
      cc: ["supplier.relations@bc4.demo", "procurement.manager@bc4.demo"]
    },
    S002: {
      label: "Supplier S002 principal desk",
      to: ["principal.s002@bc4.demo"],
      cc: ["supplier.relations@bc4.demo", "procurement.manager@bc4.demo"]
    },
    S003: {
      label: "Supplier S003 principal desk",
      to: ["principal.s003@bc4.demo"],
      cc: ["supplier.relations@bc4.demo", "procurement.manager@bc4.demo"]
    }
  },
  byCategory: {
    Blender: {
      label: "Small appliance buyer",
      to: ["buyer.blender@bc4.demo"],
      cc: ["procurement.manager@bc4.demo", "ops.control@bc4.demo"]
    },
    "Induction Cooker": {
      label: "Kitchen heating buyer",
      to: ["buyer.induction@bc4.demo"],
      cc: ["procurement.manager@bc4.demo", "ops.control@bc4.demo"]
    },
    Microwave: {
      label: "Cooking appliance buyer",
      to: ["buyer.microwave@bc4.demo"],
      cc: ["procurement.manager@bc4.demo", "ops.control@bc4.demo"]
    },
    "Water Heater": {
      label: "Heating systems buyer",
      to: ["buyer.heating@bc4.demo"],
      cc: ["procurement.manager@bc4.demo", "ops.control@bc4.demo"]
    },
    "Air Fryer": {
      label: "Small appliance buyer",
      to: ["buyer.airfryer@bc4.demo"],
      cc: ["procurement.manager@bc4.demo", "ops.control@bc4.demo"]
    }
  },
  defaultRoute: {
    label: "Procurement operations desk",
    to: ["procurement.ops@bc4.demo"],
    cc: ["procurement.manager@bc4.demo", "ops.control@bc4.demo"]
  }
};

export function resolveAuthorityRoute(input: {
  skuId: string;
  category?: string | null;
  supplierId?: string | null;
}): ResolvedAuthorityRoute {
  const skuMatch = authorityRoutingConfig.bySkuId[input.skuId];
  if (skuMatch) {
    return {
      ...skuMatch,
      source: "skuId",
      matchKey: input.skuId
    };
  }

  if (input.supplierId) {
    const supplierMatch = authorityRoutingConfig.bySupplierId[input.supplierId];
    if (supplierMatch) {
      return {
        ...supplierMatch,
        source: "supplierId",
        matchKey: input.supplierId
      };
    }
  }

  if (input.category) {
    const categoryMatch = authorityRoutingConfig.byCategory[input.category];
    if (categoryMatch) {
      return {
        ...categoryMatch,
        source: "category",
        matchKey: input.category
      };
    }
  }

  return {
    ...authorityRoutingConfig.defaultRoute,
    source: "default",
    matchKey: "default"
  };
}

export function buildApprovalDraftEmail(input: {
  pr: PurchaseRequestRecord;
  metrics: SkuMetrics | null;
  route: ResolvedAuthorityRoute;
  approver: string;
  comment?: string;
}): DraftEmailPayload {
  const { pr, metrics, route, approver, comment } = input;
  const subject = `[BC4][APPROVED PR] PR #${pr.prId} | ${pr.skuId} | Qty ${formatInteger(pr.recommendedQty)}`;
  const bodyLines = [
    `Hello ${route.label},`,
    "",
    "An approved BC4 procurement request is ready for downstream handling.",
    "",
    `PR ID: #${pr.prId}`,
    `SKU ID: ${pr.skuId}`,
    `Requested qty: ${formatInteger(pr.recommendedQty)}`,
    `Manager: ${approver}`,
    `Approver comment: ${comment?.trim() ? comment.trim() : "(none)"}`,
    "",
    "AI reason:",
    pr.reason,
    ""
  ];

  if (metrics) {
    bodyLines.push(
      "Live metrics:",
      `- Category: ${metrics.category}`,
      `- Supplier: ${metrics.supplierId}`,
      `- Total stock: ${formatInteger(metrics.totalStock)}`,
      `- Stock lasting 3M: ${formatNumber(metrics.stockLasting3m, 2)} months`,
      `- Failure rate 12M: ${formatPercent(metrics.failureRate12m)}`,
      ""
    );
  }

  bodyLines.push(
    "Requested action:",
    "Please proceed with procurement handling / downstream approval.",
    "",
    "Regards,",
    "Decision Cockpit"
  );

  return {
    to: route.to,
    cc: route.cc,
    subject,
    body: bodyLines.join("\n")
  };
}

export function buildMailtoHref(payload: DraftEmailPayload) {
  const query = new URLSearchParams();

  if (payload.cc.length) {
    query.set("cc", payload.cc.join(","));
  }

  query.set("subject", payload.subject);
  query.set("body", payload.body);

  return `mailto:${payload.to.join(",")}?${query.toString()}`;
}

export function serializeDraftEmail(payload: DraftEmailPayload) {
  return [
    `To: ${payload.to.join(", ")}`,
    `CC: ${payload.cc.join(", ")}`,
    `Subject: ${payload.subject}`,
    "",
    payload.body
  ].join("\n");
}
