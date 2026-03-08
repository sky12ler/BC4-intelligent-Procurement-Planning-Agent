"use client";

import { useEffect, useState } from "react";
import { KeyRound } from "lucide-react";

import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { useAgentTokenStore } from "@/lib/agent-token";

export function AgentTokenPanel({ variant = "sidebar" }: { variant?: "sidebar" | "page" }) {
  const { activeToken, clearToken, saveToken, storedToken } = useAgentTokenStore();
  const [draftToken, setDraftToken] = useState("");
  const [open, setOpen] = useState(variant === "page");
  const isSidebar = variant === "sidebar";

  useEffect(() => {
    setDraftToken(storedToken?.token ?? "");
  }, [storedToken?.token]);

  const handleSave = () => {
    saveToken(draftToken);
  };

  const statusLabel = activeToken ? "Active" : "Not set";
  const statusClassName = activeToken
    ? "whitespace-nowrap border-emerald-200 bg-emerald-100 text-emerald-800"
    : "whitespace-nowrap border-black/5 bg-black/5 text-slate-600";

  return (
    <div
      className={
        isSidebar
          ? "mt-6 rounded-3xl border border-black/5 bg-white/80 px-4 py-4"
          : "mt-4 rounded-3xl border border-black/5 bg-white/80 px-4 py-4"
      }
    >
      <div className="flex items-start justify-between gap-3">
        <div className="min-w-0">
          <div className="flex items-center gap-2 text-[11px] uppercase tracking-[0.2em] text-slate-500">
            <KeyRound className="h-3.5 w-3.5" />
            <span className="whitespace-nowrap">Agent token</span>
          </div>
        </div>
        <Badge className={statusClassName}>{statusLabel}</Badge>
      </div>

      <div className={isSidebar ? "mt-4 space-y-3" : "mt-4 flex flex-wrap gap-3"}>
        <Button
          type="button"
          variant="outline"
          className={isSidebar ? "w-full rounded-full justify-center" : "rounded-full"}
          onClick={() => setOpen((current) => !current)}
        >
          {open ? "Hide token panel" : "Set token"}
        </Button>
        {storedToken ? (
          <Button
            type="button"
            variant="ghost"
            className={isSidebar ? "w-full justify-center rounded-full text-slate-600" : "rounded-full"}
            onClick={clearToken}
          >
            Clear saved token
          </Button>
        ) : null}
      </div>

      {open ? (
        <div className="mt-5 space-y-4">
          <label className="block">
            <div className="mb-2 text-xs uppercase tracking-[0.2em] text-slate-500">Access token</div>
            <Textarea
              value={draftToken}
              onChange={(event) => setDraftToken(event.target.value)}
              placeholder="Paste accessToken from az account get-access-token --scope https://ai.azure.com/.default"
              className={isSidebar ? "min-h-[120px] text-xs leading-6" : "min-h-[132px] text-xs leading-6"}
              spellCheck={false}
            />
          </label>

          <div className={isSidebar ? "space-y-3" : "flex flex-wrap gap-3"}>
            <Button type="button" onClick={handleSave} className={isSidebar ? "w-full justify-center" : ""}>
              Save token for this session
            </Button>
            <Button
              type="button"
              variant="outline"
              onClick={() => setOpen(false)}
              className={isSidebar ? "w-full justify-center rounded-full" : ""}
            >
              Close
            </Button>
          </div>
        </div>
      ) : null}
    </div>
  );
}
