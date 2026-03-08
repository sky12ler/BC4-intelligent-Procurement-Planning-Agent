import type { SkuAlert } from "@/lib/api/types";
import { formatNumber } from "@/lib/utils";

export function RiskBarChart({ alerts }: { alerts: SkuAlert[] }) {
  const topItems = [...alerts]
    .sort((left, right) => (left.stockLasting3m ?? Number.POSITIVE_INFINITY) - (right.stockLasting3m ?? Number.POSITIVE_INFINITY))
    .slice(0, 10);

  const scores = topItems.map((item) => Math.max(0.5, 12 - (item.stockLasting3m ?? 12)));
  const maxScore = Math.max(...scores, 1);

  return (
    <div className="space-y-4">
      {topItems.map((item, index) => (
        <div key={item.skuId}>
          <div className="mb-2 flex items-center justify-between text-sm">
            <span className="font-semibold text-slate-900">{item.skuId}</span>
            <span className="text-slate-500">Lasting {formatNumber(item.stockLasting3m, 2)} m</span>
          </div>
          <div className="h-3 rounded-full bg-slate-200">
            <div
              className="h-3 rounded-full bg-gradient-to-r from-amber-400 via-ember-400 to-rose-500"
              style={{ width: `${Math.max(8, (scores[index] / maxScore) * 100)}%` }}
            />
          </div>
        </div>
      ))}
    </div>
  );
}
