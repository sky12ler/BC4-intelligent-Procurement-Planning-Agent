import Link from "next/link";

import { buttonStyles } from "@/components/ui/button";
import { Card } from "@/components/ui/card";

export default function NotFound() {
  return (
    <Card className="mx-auto max-w-2xl rounded-[32px] text-center">
      <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Not found</div>
      <h1 className="mt-3 text-4xl font-semibold text-slate-900">This cockpit view does not exist</h1>
      <p className="mt-4 text-sm leading-6 text-slate-600">
        Return to the live dashboard and continue the BC4 demo flow from there.
      </p>
      <div className="mt-6">
        <Link href="/dashboard" className={buttonStyles()}>
          Back to dashboard
        </Link>
      </div>
    </Card>
  );
}
