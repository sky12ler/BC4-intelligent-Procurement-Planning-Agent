import { Card } from "@/components/ui/card";

export function LoadingState({ title, description }: { title: string; description: string }) {
  return (
    <Card className="rounded-[28px] border-dashed">
      <div className="animate-pulse space-y-3">
        <div className="h-4 w-40 rounded-full bg-slate-200" />
        <div className="h-8 w-64 rounded-full bg-slate-200" />
        <div className="h-4 w-full rounded-full bg-slate-200" />
        <div className="h-4 w-4/5 rounded-full bg-slate-200" />
      </div>
      <div className="mt-5">
        <div className="text-sm font-semibold text-slate-700">{title}</div>
        <div className="mt-1 text-sm text-slate-500">{description}</div>
      </div>
    </Card>
  );
}

export function ErrorState({ title, description }: { title: string; description: string }) {
  return (
    <Card className="rounded-[28px] border border-rose-200 bg-rose-50">
      <div className="text-sm font-semibold uppercase tracking-[0.2em] text-rose-700">Error</div>
      <h3 className="mt-3 text-xl font-semibold text-rose-900">{title}</h3>
      <p className="mt-2 text-sm leading-6 text-rose-700">{description}</p>
    </Card>
  );
}

export function EmptyState({ title, description }: { title: string; description: string }) {
  return (
    <Card className="rounded-[28px] border-dashed">
      <div className="text-sm font-semibold uppercase tracking-[0.2em] text-slate-500">Empty</div>
      <h3 className="mt-3 text-xl font-semibold text-slate-900">{title}</h3>
      <p className="mt-2 text-sm leading-6 text-slate-600">{description}</p>
    </Card>
  );
}
