import { LockKeyhole } from "lucide-react";

import { Badge } from "@/components/ui/badge";
import { Card } from "@/components/ui/card";

export function PlaceholderCapabilityCard({
  title,
  description,
  requiredEndpoint
}: {
  title: string;
  description: string;
  requiredEndpoint: string;
}) {
  return (
    <Card className="rounded-[28px] border-dashed bg-slate-50/90">
      <div className="flex items-start justify-between gap-4">
        <div>
          <div className="flex items-center gap-2">
            <LockKeyhole className="h-4 w-4 text-slate-500" />
            <Badge className="border-slate-200 bg-white text-slate-600">Backend required</Badge>
          </div>
          <h3 className="mt-4 text-lg font-semibold text-slate-900">{title}</h3>
          <p className="mt-2 text-sm leading-6 text-slate-600">{description}</p>
        </div>
      </div>
      <div className="mt-5 rounded-2xl border border-dashed border-slate-200 bg-white px-4 py-3 text-sm text-slate-700">
        Required endpoint: <span className="font-semibold text-chrome-900">{requiredEndpoint}</span>
      </div>
    </Card>
  );
}
