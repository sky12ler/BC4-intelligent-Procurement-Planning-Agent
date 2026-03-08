import Link from "next/link";

import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { getAlertStatusLabel } from "@/lib/insights";
import type { PurchaseRequestRecord, SkuAlert } from "@/lib/api/types";
import { formatInteger, formatPercent } from "@/lib/utils";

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

export function PendingSkuActionsTable({
  items,
  deletingPrId,
  onDelete
}: {
  items: Array<{ alert: SkuAlert; record: PurchaseRequestRecord }>;
  deletingPrId?: number | null;
  onDelete: (record: PurchaseRequestRecord) => void;
}) {
  return (
    <Card className="overflow-hidden rounded-[28px] p-0">
      <div className="flex flex-col gap-2 border-b border-black/5 px-5 py-5 sm:px-6">
        <h3 className="text-xl font-semibold text-slate-900">Pending PR SKUs</h3>
        <p className="text-sm text-slate-600">
          These SKUs already have a pending PR, so they are isolated from the normal create flow. Edit opens SKU detail
          in update mode and delete removes the live pending PR.
        </p>
      </div>

      <div className="overflow-x-auto">
        <table className="min-w-full text-left text-sm">
          <thead className="bg-white/80 text-xs uppercase tracking-[0.2em] text-slate-500">
            <tr>
              <th className="px-5 py-4 sm:px-6">SKU</th>
              <th className="px-5 py-4">PR</th>
              <th className="px-5 py-4">Qty</th>
              <th className="px-5 py-4">Reason</th>
              <th className="px-5 py-4">Failure 12M</th>
              <th className="px-5 py-4">Risk</th>
              <th className="px-5 py-4">Actions</th>
            </tr>
          </thead>
          <tbody>
            {items.map(({ alert, record }) => (
              <tr key={record.prId} className="border-t border-black/5 hover:bg-white/60">
                <td className="px-5 py-4 font-semibold text-chrome-900 sm:px-6">{alert.skuId}</td>
                <td className="px-5 py-4 text-slate-700">#{record.prId}</td>
                <td className="px-5 py-4 text-slate-700">{formatInteger(record.recommendedQty)}</td>
                <td className="max-w-[26rem] px-5 py-4 text-slate-700">{record.reason}</td>
                <td className="px-5 py-4 text-slate-700">{formatPercent(alert.failureRate12m)}</td>
                <td className="px-5 py-4">
                  <Badge className={riskBadgeClass(alert.riskType)}>{getAlertStatusLabel(alert)}</Badge>
                </td>
                <td className="px-5 py-4">
                  <div className="flex flex-wrap gap-2">
                    <Link href={`/skus/${alert.skuId}`}>
                      <Button variant="outline">Edit</Button>
                    </Link>
                    <Button
                      variant="danger"
                      onClick={() => onDelete(record)}
                      disabled={deletingPrId === record.prId}
                    >
                      {deletingPrId === record.prId ? "Deleting..." : "Delete"}
                    </Button>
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
