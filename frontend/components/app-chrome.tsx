"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { BarChart3, Bot, DatabaseZap, LayoutDashboard, PackageSearch, ShieldCheck } from "lucide-react";
import { ReactNode, useEffect, useState } from "react";

import { AgentTokenPanel } from "@/components/agent-token-panel";
import { FloatingAgentChat } from "@/components/floating-agent-chat";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { MANAGER_SESSION_COOKIE } from "@/lib/config";
import { cn } from "@/lib/utils";

const navigation = [
  { href: "/dashboard", label: "Dashboard", icon: LayoutDashboard },
  { href: "/skus", label: "SKU Explorer", icon: PackageSearch },
  { href: "/approver", label: "Approver", icon: ShieldCheck },
  { href: "/chat", label: "Agent Chat", icon: Bot },
  { href: "/bi", label: "Insights", icon: BarChart3 },
  { href: "/ingest", label: "Ingestion", icon: DatabaseZap }
];

const pageMeta: Record<string, { title: string; subtitle: string }> = {
  "/dashboard": {
    title: "Decision Cockpit",
    subtitle: "Monitor replenishment risk, quality signals, and PR activity from a single control tower."
  },
  "/skus": {
    title: "SKU Explorer",
    subtitle: "Filter the live alert universe and move directly from risk detection to procurement action."
  },
  "/approver": {
    title: "Smart Approver Dashboard",
    subtitle: "Review pending PRs with live metric evidence and approval controls."
  },
  "/chat": {
    title: "Procurement Agent Chat",
    subtitle: "Use natural language for the supported BC4 prompts backed by the live procurement APIs."
  },
  "/ingest": {
    title: "Data Ingestion",
    subtitle: "Prepare CSV or ZIP uploads and expose the backend gap for ingestion orchestration."
  },
  "/bi": {
    title: "Operational Insights",
    subtitle: "Review live alert, supplier, warning, and PR analytics built from the current Azure APIs."
  },
  "/login": {
    title: "Manager Access",
    subtitle: "Use the demo manager credentials from environment variables to access approval actions."
  }
};

export function AppChrome({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const router = useRouter();
  const [hasManagerAccess, setHasManagerAccess] = useState(false);
  const [showIngestionNotice, setShowIngestionNotice] = useState(false);
  const isLoginPage = pathname === "/login";
  const meta = getPageMeta(pathname);

  useEffect(() => {
    const syncManagerAccess = () => {
      setHasManagerAccess(document.cookie.includes(`${MANAGER_SESSION_COOKIE}=approved`));
    };

    syncManagerAccess();
    window.addEventListener("focus", syncManagerAccess);
    return () => window.removeEventListener("focus", syncManagerAccess);
  }, [pathname]);

  if (isLoginPage) {
    return (
      <main className="mx-auto flex min-h-screen max-w-7xl items-center justify-center px-4 py-8">
        {children}
      </main>
    );
  }

  return (
    <div className="min-h-screen">
      <div className="mx-auto flex max-w-[1600px] gap-5 px-4 py-4 lg:px-6">
        <aside className="panel-surface sticky top-4 hidden h-[calc(100vh-2rem)] w-72 shrink-0 rounded-[28px] p-5 lg:flex lg:flex-col">
          <div className="mb-8">
            <div className="text-xs uppercase tracking-[0.35em] text-chrome-600">BC4</div>
            <h1 className="font-display mt-2 text-2xl font-semibold tracking-wide text-chrome-900">
              Decision Cockpit
            </h1>
            <p className="mt-3 text-sm leading-6 text-slate-600">
              Risk-aware procurement operations for the procurement manager and approver workflow.
            </p>
          </div>

          <nav className="space-y-2">
            {navigation.map((item) => {
              const Icon = item.icon;
              const active = pathname === item.href || (item.href !== "/dashboard" && pathname.startsWith(item.href));
              const isApproverItem = item.href === "/approver";
              const isIngestionItem = item.href === "/ingest";

              if (isIngestionItem) {
                return (
                  <button
                    key={item.href}
                    type="button"
                    onClick={() => setShowIngestionNotice(true)}
                    className={cn(
                      "flex w-full items-center gap-3 rounded-2xl px-4 py-3 text-left text-sm font-medium transition",
                      active
                        ? "bg-chrome-900 text-white shadow-panel"
                        : "text-slate-700 hover:bg-white/70 hover:text-chrome-900"
                    )}
                  >
                    <Icon className="h-4 w-4 shrink-0" />
                    {item.label}
                  </button>
                );
              }

              return (
                <Link
                  key={item.href}
                  href={item.href}
                  className={cn(
                    "flex items-center gap-3 rounded-2xl px-4 py-3 text-sm font-medium transition",
                    active
                      ? "bg-chrome-900 text-white shadow-panel"
                      : "text-slate-700 hover:bg-white/70 hover:text-chrome-900"
                  )}
                >
                  <Icon className={cn("h-4 w-4 shrink-0", isApproverItem && "mt-0.5")} />
                  {isApproverItem ? (
                    <div className="min-w-0 flex-1">
                      <div className="flex items-center justify-between gap-2">
                        <span>{item.label}</span>
                        <span
                          className={cn(
                            "rounded-full border px-2 py-0.5 text-[10px] uppercase tracking-[0.18em]",
                            active && hasManagerAccess && "border-white/20 bg-white/10 text-white",
                            active && !hasManagerAccess && "border-white/15 bg-white/5 text-white/80",
                            !active && hasManagerAccess && "border-emerald-200 bg-emerald-50 text-emerald-700",
                            !active && !hasManagerAccess && "border-slate-200 bg-white/70 text-slate-500"
                          )}
                        >
                          {hasManagerAccess ? "Manager" : "Locked"}
                        </span>
                      </div>
                      <div className={cn("mt-1 text-[11px]", active ? "text-white/75" : "text-slate-500")}>
                        {hasManagerAccess ? "Can enter approver page" : "Manager login required"}
                      </div>
                    </div>
                  ) : (
                    item.label
                  )}
                </Link>
              );
            })}
          </nav>

          <AgentTokenPanel />
        </aside>

        <div className="flex min-h-screen min-w-0 flex-1 flex-col">
          <div className="mb-3 flex gap-2 overflow-x-auto pb-1 lg:hidden">
            {navigation
              .filter((item) => item.href !== "/login")
              .map((item) => {
                const Icon = item.icon;
                const active = pathname === item.href || (item.href !== "/dashboard" && pathname.startsWith(item.href));

                if (item.href === "/ingest") {
                  return (
                    <button
                      key={item.href}
                      type="button"
                      onClick={() => setShowIngestionNotice(true)}
                      className={cn(
                        "inline-flex shrink-0 items-center gap-2 rounded-full px-4 py-2 text-sm font-semibold transition",
                        active ? "bg-chrome-900 text-white" : "panel-surface text-slate-700"
                      )}
                    >
                      <Icon className="h-4 w-4" />
                      {item.label}
                    </button>
                  );
                }

                return (
                  <Link
                    key={item.href}
                    href={item.href}
                    className={cn(
                      "inline-flex shrink-0 items-center gap-2 rounded-full px-4 py-2 text-sm font-semibold transition",
                      active ? "bg-chrome-900 text-white" : "panel-surface text-slate-700"
                    )}
                  >
                    <Icon className="h-4 w-4" />
                    {item.label}
                  </Link>
                );
              })}
          </div>

          <header className="panel-surface mb-5 rounded-[28px] px-5 py-4 sm:px-6">
            <div>
              <div className="text-xs uppercase tracking-[0.35em] text-chrome-600">Procurement Control Tower</div>
              <h2 className="font-display mt-2 text-3xl font-semibold tracking-wide text-slate-900">
                {meta.title}
              </h2>
              <p className="mt-2 max-w-3xl text-sm leading-6 text-slate-600">{meta.subtitle}</p>
            </div>
          </header>

          <main className="pb-20">{children}</main>

          <FloatingAgentChat hidden={pathname === "/chat"} />
        </div>
      </div>

      {showIngestionNotice ? (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/35 px-4 py-6 backdrop-blur-sm">
          <Card className="w-full max-w-xl rounded-[28px] border border-black/5 bg-white p-6 shadow-panel">
            <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Ingestion paused</div>
            <h3 className="mt-3 text-2xl font-semibold text-slate-900">No live ingestion demo is exposed right now</h3>
            <div className="mt-4 space-y-3 text-sm leading-6 text-slate-600">
              <p>
                This workflow is intentionally paused because there is currently no real inbound data feed or
                production-style upload dataset available for ingestion development and testing.
              </p>
              <p>
                To avoid a fake upload experience, the cockpit currently focuses on the live decision flows that do exist:
                alerts, SKU metrics, supplier reliability, warnings, PR creation, approval, and agent-assisted analysis.
              </p>
            </div>
            <div className="mt-6 flex flex-wrap gap-3">
              <Button
                onClick={() => {
                  setShowIngestionNotice(false);
                  router.push("/ingest");
                }}
              >
                Understood
              </Button>
              <Button variant="outline" onClick={() => setShowIngestionNotice(false)}>
                Stay in cockpit
              </Button>
            </div>
          </Card>
        </div>
      ) : null}
    </div>
  );
}

function getPageMeta(pathname: string) {
  if (pathname.startsWith("/skus/")) {
    return {
      title: "SKU Detail",
      subtitle: "Inspect live procurement metrics, use optional real agent insight, and create a purchase request."
    };
  }

  return pageMeta[pathname] ?? pageMeta["/dashboard"];
}
