import { ReactNode } from "react";

import { Card } from "@/components/ui/card";

export function MetricCard({
  label,
  value,
  hint,
  icon
}: {
  label: string;
  value: string;
  hint: string;
  icon?: ReactNode;
}) {
  return (
    <Card className="rounded-[24px] bg-white/80 p-5">
      <div className="flex items-start justify-between gap-4">
        <div>
          <div className="text-xs uppercase tracking-[0.24em] text-slate-500">{label}</div>
          <div className="font-display mt-4 text-3xl font-semibold tracking-wide text-slate-900">
            {value}
          </div>
          <div className="mt-2 text-sm text-slate-600">{hint}</div>
        </div>
        {icon ? <div className="rounded-2xl bg-chrome-50 p-3 text-chrome-900">{icon}</div> : null}
      </div>
    </Card>
  );
}
