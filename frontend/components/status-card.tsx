import { ReactNode } from "react";

import { Card } from "@/components/ui/card";
import { cn } from "@/lib/utils";

type Tone = "default" | "critical" | "watch" | "success";

const toneStyles: Record<Tone, string> = {
  default: "bg-white/70",
  critical: "bg-rose-50",
  watch: "bg-amber-50",
  success: "bg-emerald-50"
};

export function StatusCard({
  label,
  value,
  description,
  tone = "default",
  icon
}: {
  label: string;
  value: string;
  description: string;
  tone?: Tone;
  icon?: ReactNode;
}) {
  return (
    <Card className={cn("rounded-[24px] p-5", toneStyles[tone])}>
      <div className="flex items-start justify-between gap-4">
        <div>
          <div className="text-xs uppercase tracking-[0.24em] text-slate-500">{label}</div>
          <div className="font-display mt-4 text-4xl font-semibold tracking-wide text-slate-900">
            {value}
          </div>
          <p className="mt-3 text-sm leading-6 text-slate-600">{description}</p>
        </div>
        {icon ? <div className="rounded-2xl bg-white/80 p-3 text-chrome-900">{icon}</div> : null}
      </div>
    </Card>
  );
}
