"use client";

import Link from "next/link";
import { useState } from "react";

import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import type { PurchaseRequestRecord } from "@/lib/api/types";
import { formatInteger } from "@/lib/utils";

export function PendingPrList({
  requests,
  title = "Pending PR",
  description = "Live pending PRs from the Azure backend. If the API is unavailable, this card may be populated by local demo state."
}: {
  requests: PurchaseRequestRecord[];
  title?: string;
  description?: string;
}) {
  return (
    <Card className="min-w-0 w-full overflow-hidden rounded-[28px]">
      <div className="flex items-start justify-between gap-4">
        <div>
          <h3 className="text-xl font-semibold text-slate-900">{title}</h3>
          {description ? <p className="mt-2 text-sm leading-6 text-slate-600">{description}</p> : null}
        </div>
        <Badge>{requests.length} item(s)</Badge>
      </div>

      <div className="mt-6 max-h-[30rem] space-y-3 overflow-y-auto pr-1">
        {requests.length === 0 ? (
          <div className="rounded-3xl border border-dashed border-slate-200 bg-white/60 px-4 py-5 text-sm text-slate-500">
            No pending PRs returned yet. Create one from a SKU detail page or check whether the backend PR list endpoint is populated.
          </div>
        ) : (
          requests.map((request) => <PendingPrListItem key={request.prId} request={request} />)
        )}
      </div>
    </Card>
  );
}

function PendingPrListItem({ request }: { request: PurchaseRequestRecord }) {
  const [expanded, setExpanded] = useState(false);
  const canExpand = request.reason.trim().length > 140;

  return (
    <div className="rounded-3xl border border-black/5 bg-white/75 px-4 py-4">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div className="min-w-0 flex-1">
          <div className="flex items-center gap-2">
            <Link href={`/skus/${request.skuId}`} className="font-semibold text-chrome-900 hover:underline">
              {request.skuId}
            </Link>
            <Badge className="border-amber-200 bg-amber-100 text-amber-800">{request.status}</Badge>
          </div>
          <p className={`mt-2 text-sm text-slate-600 ${expanded ? "" : "line-clamp-3"}`}>{request.reason}</p>
          {canExpand ? (
            <Button
              variant="ghost"
              className="mt-2 h-auto px-0 py-0 text-xs font-semibold text-chrome-800 hover:bg-transparent"
              onClick={() => setExpanded((current) => !current)}
            >
              {expanded ? "Less" : "More"}
            </Button>
          ) : null}
        </div>
        <div className="text-right text-sm text-slate-600">
          <div>PR #{request.prId}</div>
          <div className="mt-1">Qty {formatInteger(request.recommendedQty)}</div>
        </div>
      </div>
    </div>
  );
}
