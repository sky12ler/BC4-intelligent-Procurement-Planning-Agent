import { Badge } from "@/components/ui/badge";
import { Card } from "@/components/ui/card";
import type { SupplierReliability } from "@/lib/api/types";
import { formatInteger, formatNumber, formatPercent } from "@/lib/utils";

function scoreTone(score: number) {
  if (score >= 80) {
    return "border-cyan-200 bg-cyan-100 text-cyan-800";
  }

  if (score >= 70) {
    return "border-amber-200 bg-amber-100 text-amber-800";
  }

  return "border-rose-200 bg-rose-100 text-rose-800";
}

export function SupplierReliabilityCard({
  suppliers
}: {
  suppliers: SupplierReliability[];
}) {
  return (
    <Card className="rounded-[28px]">
      <div className="flex items-start justify-between gap-4">
        <div>
          <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Supplier reliability</div>
          <h3 className="mt-2 text-xl font-semibold text-slate-900">Live supplier scorecard</h3>
        </div>
        <Badge>{suppliers.length} supplier(s)</Badge>
      </div>

      <div className="mt-6 max-h-[42rem] space-y-4 overflow-y-auto pr-1">
        {suppliers.map((supplier) => (
          <div key={supplier.supplierId} className="rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
            <div className="flex flex-wrap items-start justify-between gap-3">
              <div>
                <div className="flex flex-wrap items-center gap-2">
                  <span className="font-semibold text-slate-900">{supplier.supplierId}</span>
                  <Badge className={scoreTone(supplier.reliabilityScore)}>
                    Score {formatNumber(supplier.reliabilityScore, 2)}
                  </Badge>
                </div>
                <div className="mt-3 grid gap-2 text-sm text-slate-600 sm:grid-cols-2">
                  <span>Fill rate: {formatPercent(supplier.fillRate)}</span>
                  <span>Overdue rate: {formatPercent(supplier.overdueRate)}</span>
                  <span>Open POs: {formatInteger(supplier.openPoCount)}</span>
                  <span>Overdue POs: {formatInteger(supplier.overduePoCount)}</span>
                  <span>Backlog units: {formatInteger(supplier.backlogUnits)}</span>
                  <span>Avg ETA lead: {formatNumber(supplier.avgEtaLeadDays, 2)} days</span>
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
