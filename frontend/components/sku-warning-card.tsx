import { AlertTriangle, ArchiveX, PackageSearch, ShieldAlert, TrendingDown } from "lucide-react";

import { Badge } from "@/components/ui/badge";
import { Card } from "@/components/ui/card";
import type { SkuWarning } from "@/lib/api/types";
import { formatInteger, formatNumber, formatPercent } from "@/lib/utils";

function actionTone(action: string) {
  if (action === "CLEARANCE / STOP_BUY") {
    return "border-rose-200 bg-rose-100 text-rose-800";
  }

  if (action === "REORDER") {
    return "border-amber-200 bg-amber-100 text-amber-800";
  }

  if (action === "QA_REVIEW") {
    return "border-fuchsia-200 bg-fuchsia-100 text-fuchsia-800";
  }

  if (action === "SLOW_DOWN_BUY") {
    return "border-sky-200 bg-sky-100 text-sky-800";
  }

  return "border-emerald-200 bg-emerald-100 text-emerald-800";
}

function riskBadges(item: SkuWarning) {
  return [
    item.obsoleteRisk ? "Obsolete" : null,
    item.slowMover ? "Slow mover" : null,
    item.overstock ? "Overstock" : null,
    item.stockoutRisk ? "Stockout risk" : null,
    item.qualityRisk ? "Quality risk" : null
  ].filter(Boolean) as string[];
}

export function SkuWarningCard({
  warnings
}: {
  warnings: SkuWarning[];
}) {
  const obsoleteCount = warnings.filter((item) => item.obsoleteRisk).length;
  const slowMoverCount = warnings.filter((item) => item.slowMover).length;
  const overstockCount = warnings.filter((item) => item.overstock).length;
  const stockoutCount = warnings.filter((item) => item.stockoutRisk).length;
  const qualityCount = warnings.filter((item) => item.qualityRisk).length;

  const metrics = [
    {
      label: "Obsolete risk",
      value: obsoleteCount,
      icon: <ArchiveX className="h-4 w-4" />
    },
    {
      label: "Slow movers",
      value: slowMoverCount,
      icon: <TrendingDown className="h-4 w-4" />
    },
    {
      label: "Overstock",
      value: overstockCount,
      icon: <PackageSearch className="h-4 w-4" />
    },
    {
      label: "Stockout risk",
      value: stockoutCount,
      icon: <AlertTriangle className="h-4 w-4" />
    },
    {
      label: "Quality risk",
      value: qualityCount,
      icon: <ShieldAlert className="h-4 w-4" />
    }
  ];

  return (
    <Card className="rounded-[28px]">
      <div className="flex items-start justify-between gap-4">
        <div>
          <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Early warning engine</div>
          <h3 className="mt-2 text-xl font-semibold text-slate-900">Live obsolete and warning signals</h3>
        </div>
        <Badge>{warnings.length} flagged SKU(s)</Badge>
      </div>

      <div className="mt-6 grid gap-3 sm:grid-cols-2 xl:grid-cols-5">
        {metrics.map((metric) => (
          <div key={metric.label} className="rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
            <div className="flex items-center justify-between text-slate-500">
              <span className="text-xs uppercase tracking-[0.18em]">{metric.label}</span>
              {metric.icon}
            </div>
            <div className="mt-3 text-2xl font-semibold text-slate-900">{formatInteger(metric.value)}</div>
          </div>
        ))}
      </div>

      <div className="mt-6 max-h-[32rem] space-y-4 overflow-y-auto pr-1">
        {warnings.map((item) => (
          <div key={item.skuId} className="rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
            <div className="flex flex-wrap items-start justify-between gap-3">
              <div>
                <div className="flex flex-wrap items-center gap-2">
                  <span className="font-semibold text-slate-900">{item.skuId}</span>
                  <Badge>{item.category}</Badge>
                  <Badge className={actionTone(item.recommendedAction)}>{item.recommendedAction}</Badge>
                </div>
                <div className="mt-3 flex flex-wrap gap-2">
                  {riskBadges(item).map((risk) => (
                    <Badge key={risk} className="border-black/5 bg-slate-100 text-slate-700">
                      {risk}
                    </Badge>
                  ))}
                </div>
                <div className="mt-3 grid gap-2 text-sm text-slate-600 sm:grid-cols-2">
                  <span>Supplier: {item.supplierId}</span>
                  <span>Lifecycle: {item.lifecycleStatus ?? "ACTIVE"}</span>
                  <span>Days since last sale: {formatInteger(item.daysSinceLastSale)}</span>
                  <span>Sales 90d: {formatInteger(item.sales90d)}</span>
                  <span>3M lasting: {formatNumber(item.stockLasting3m, 2)} months</span>
                  <span>Failure rate: {formatPercent(item.failureRate12m)}</span>
                </div>
              </div>
              <div className="rounded-2xl border border-black/5 bg-slate-50 px-3 py-2 text-right text-xs uppercase tracking-[0.16em] text-slate-500">
                Stock {formatInteger(item.totalStock)}
              </div>
            </div>
          </div>
        ))}
      </div>
    </Card>
  );
}
