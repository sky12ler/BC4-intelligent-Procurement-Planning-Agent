import type { ReactNode } from "react";
import Link from "next/link";
import { CalendarRange, Sparkles, TrendingUp } from "lucide-react";

import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import type { SeasonalPlan } from "@/lib/api/types";
import { formatInteger, formatNumber } from "@/lib/utils";

function formatDate(value: string) {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) {
    return value;
  }

  return new Intl.DateTimeFormat("en-US", {
    month: "short",
    day: "numeric"
  }).format(date);
}

export function SeasonalPlanCard({
  plan,
  title = "Seasonal demand planner",
  description,
  action
}: {
  plan: SeasonalPlan;
  title?: string;
  description?: string;
  action?: ReactNode;
}) {
  const defaultDescription =
    plan.matchedEvents.length > 0
      ? "Promotion uplift is active inside the selected horizon. Use the seasonal recommendation if you want PR quantity to reflect festive demand."
      : "No matching promotion is active in the selected horizon. The planner still returns a baseline recommendation with 1.00x uplift.";

  return (
    <Card className="rounded-[28px]">
      <div className="flex items-start justify-between gap-4">
        <div>
          <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Seasonal plan</div>
          <h4 className="mt-2 text-2xl font-semibold text-slate-900">{title}</h4>
          <p className="mt-2 text-sm leading-6 text-slate-600">{description ?? defaultDescription}</p>
        </div>
        {action ?? (
          <Link href={`/skus/${plan.skuId}`}>
            <Button variant="outline">Open SKU</Button>
          </Link>
        )}
      </div>

      <div className="mt-6 grid gap-4 sm:grid-cols-2">
        <SeasonalMetric
          label="Matched events"
          value={formatInteger(plan.matchedEvents.length)}
          hint={`As of ${formatDate(plan.asOfDate)}`}
          icon={<CalendarRange className="h-4 w-4" />}
        />
        <SeasonalMetric
          label="Uplift factor"
          value={`${formatNumber(plan.upliftFactor, 2)}x`}
          hint="Max promotion multiplier in horizon"
          icon={<Sparkles className="h-4 w-4" />}
        />
        <SeasonalMetric
          label="Seasonal AMS 3M"
          value={formatNumber(plan.seasonalAms3m, 2)}
          hint="AMS after uplift"
          icon={<TrendingUp className="h-4 w-4" />}
        />
        <SeasonalMetric
          label="Recommended qty"
          value={formatInteger(plan.recommendedQty)}
          hint={`Target demand ${formatNumber(plan.targetDemandUnits, 2)} units`}
          icon={<Sparkles className="h-4 w-4" />}
        />
      </div>

      <div className="mt-6 rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
        <div className="flex flex-wrap items-center gap-2">
          <span className="font-semibold text-slate-900">{plan.skuId}</span>
          <Badge>{plan.category}</Badge>
          <Badge>{plan.supplierId}</Badge>
        </div>
        <div className="mt-3 grid gap-2 text-sm text-slate-600 sm:grid-cols-2">
          <span>Base AMS 3M: {formatNumber(plan.ams3m, 2)}</span>
          <span>Total stock: {formatInteger(plan.totalStock)}</span>
          <span>Incoming in transit: {formatInteger(plan.incomingInTransit)}</span>
          <span>Target demand units: {formatNumber(plan.targetDemandUnits, 2)}</span>
        </div>
      </div>

      <div className="mt-6 space-y-3">
        {plan.matchedEvents.length > 0 ? (
          plan.matchedEvents.map((event) => (
            <div key={`${event.eventName}-${event.startDate}`} className="rounded-3xl border border-black/5 bg-slate-50 px-4 py-4">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <div className="font-semibold text-slate-900">{event.eventName}</div>
                  <div className="mt-1 text-sm text-slate-600">
                    {formatDate(event.startDate)} - {formatDate(event.endDate)} | Scope: {event.categoryScope}
                  </div>
                </div>
                <Badge className="border-amber-200 bg-amber-100 text-amber-800">
                  {formatNumber(event.upliftMultiplier, 2)}x uplift
                </Badge>
              </div>
            </div>
          ))
        ) : (
          <div className="rounded-3xl border border-dashed border-slate-200 bg-slate-50 px-4 py-4 text-sm leading-6 text-slate-600">
            No active or upcoming promotions matched this SKU in the selected horizon. The current recommendation is based on baseline AMS and current stock.
          </div>
        )}
      </div>
    </Card>
  );
}

function SeasonalMetric({
  label,
  value,
  hint,
  icon
}: {
  label: string;
  value: string;
  hint: string;
  icon: ReactNode;
}) {
  return (
    <div className="min-w-0 rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
      <div className="flex items-center justify-between text-slate-500">
        <span className="min-w-0 text-xs uppercase tracking-[0.18em]">{label}</span>
        {icon}
      </div>
      <div className="mt-3 break-words text-xl font-semibold text-slate-900 xl:text-2xl">{value}</div>
      <div className="mt-2 break-words text-sm leading-6 text-slate-600">{hint}</div>
    </div>
  );
}
