import Link from "next/link";

import { Badge } from "@/components/ui/badge";
import { Card } from "@/components/ui/card";
import type { PurchaseRequestRecord, SkuAlert } from "@/lib/api/types";
import { getAlertStatusLabel } from "@/lib/insights";
import { formatInteger, formatNumber, formatPercent } from "@/lib/utils";

function riskBadgeClass(riskType: SkuAlert["riskType"]) {
  switch (riskType) {
    case "DUAL":
      return "border-rose-200 bg-rose-100 text-rose-800";
    case "LOW_COVERAGE":
      return "border-amber-200 bg-amber-100 text-amber-800";
    case "HIGH_FAILURE":
      return "border-orange-200 bg-orange-100 text-orange-800";
    default:
      return "border-slate-200 bg-white text-slate-700";
  }
}

function prBadgeClass(status: PurchaseRequestRecord["status"] | undefined) {
  switch (status) {
    case "PENDING":
      return "border-amber-200 bg-amber-100 text-amber-800";
    case "APPROVED":
      return "border-emerald-200 bg-emerald-100 text-emerald-800";
    case "REJECTED":
      return "border-rose-200 bg-rose-100 text-rose-800";
    default:
      return "border-slate-200 bg-slate-100 text-slate-600";
  }
}

export function AlertsTable({
  alerts,
  title,
  description,
  latestRequestBySku,
  scrollBody = true
}: {
  alerts: SkuAlert[];
  title: string;
  description: string;
  latestRequestBySku?: Map<string, Pick<PurchaseRequestRecord, "prId" | "status">>;
  scrollBody?: boolean;
}) {
  return (
    <Card className="min-w-0 w-full overflow-hidden rounded-[28px] p-0">
      <div className="flex flex-col gap-2 border-b border-black/5 px-4 py-5 sm:px-5">
        <h3 className="text-xl font-semibold text-slate-900">{title}</h3>
        <p className="text-sm text-slate-600">{description}</p>
      </div>

      <div className={scrollBody ? "max-h-[28rem] overflow-x-auto overflow-y-auto" : "overflow-x-auto"}>
        <table className="min-w-full text-left text-sm">
          <thead
            className={`${scrollBody ? "sticky top-0 z-10 bg-white/95 backdrop-blur" : "bg-white"} text-xs uppercase tracking-[0.2em] text-slate-500`}
          >
            <tr>
              <th className="px-4 py-4 sm:px-5">SKU</th>
              <th className="px-4 py-4">Category</th>
              <th className="px-4 py-4">Total Stock</th>
              <th className="px-4 py-4">AMS 3M</th>
              <th className="px-4 py-4">Lasting 3M</th>
              <th className="px-4 py-4">Failure 12M</th>
              <th className="px-4 py-4">Risk</th>
            </tr>
          </thead>
          <tbody>
            {alerts.map((alert) => (
              <tr key={alert.skuId} className="border-t border-black/5 hover:bg-white/60">
                <td className="px-4 py-4 font-semibold text-chrome-900 sm:px-5">
                  <Link href={`/skus/${alert.skuId}`} className="hover:underline">
                    {alert.skuId}
                  </Link>
                  <div className="mt-1 text-xs font-medium uppercase tracking-[0.16em] text-slate-500">
                    {alert.supplierId}
                  </div>
                </td>
                <td className="px-4 py-4 text-slate-700">{alert.category}</td>
                <td className="px-4 py-4 text-slate-700">{formatInteger(alert.totalStock)}</td>
                <td className="px-4 py-4 text-slate-700">{formatNumber(alert.ams3m, 2)}</td>
                <td className="px-4 py-4 text-slate-700">{formatNumber(alert.stockLasting3m, 2)}</td>
                <td className="px-4 py-4 text-slate-700">{formatPercent(alert.failureRate12m)}</td>
                <td className="px-4 py-4">
                  <Badge className={riskBadgeClass(alert.riskType)}>{getAlertStatusLabel(alert)}</Badge>
                  <div className="mt-2">
                    {latestRequestBySku?.has(alert.skuId) ? (
                      <Badge className={prBadgeClass(latestRequestBySku.get(alert.skuId)?.status)}>
                        PR #{latestRequestBySku.get(alert.skuId)?.prId} {latestRequestBySku.get(alert.skuId)?.status}
                      </Badge>
                    ) : (
                      <Badge className={prBadgeClass(undefined)}>No PR</Badge>
                    )}
                  </div>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </Card>
  );
}
