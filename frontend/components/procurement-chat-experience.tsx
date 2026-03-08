"use client";

import { FormEvent, useState } from "react";
import { Loader2, Minimize2, Send } from "lucide-react";
import { toast } from "sonner";

import { MarkdownContent } from "@/components/markdown-content";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import type { ChatMessage } from "@/lib/api/types";
import { resolvePromptWithFallback, starterPrompts } from "@/lib/chat-resolver";
import { useAgentTokenStore } from "@/lib/agent-token";
import { cn, getErrorMessage } from "@/lib/utils";

const modeLabel = "Managed identity agent";
const modeDescription =
  "This page now calls the real /api/chat proxy first. Azure Functions is expected to use managed identity to reach the Foundry Responses API.";
const modeBadge = "Real agent first";
const sidebarHint =
  "If /api/chat fails or returns no usable text, the page falls back to the existing local demo resolver.";

export function ProcurementChatExperience({
  variant = "page",
  onClose
}: {
  variant?: "page" | "floating";
  onClose?: () => void;
}) {
  const [prompt, setPrompt] = useState("");
  const [lastSkuId, setLastSkuId] = useState<string | null>(null);
  const { activeToken } = useAgentTokenStore();
  const [messages, setMessages] = useState<ChatMessage[]>([
    {
      id: "welcome",
      role: "assistant",
      content:
        "This chatbox supports risky SKU lookup, seasonal planning, early warnings, SKU explanation, and PR generation. It now tries the real /api/chat proxy first, then falls back to local orchestration if needed."
    }
  ]);
  const [isWorking, setIsWorking] = useState(false);

  const handleSubmit = async (event?: FormEvent<HTMLFormElement>, nextPrompt?: string) => {
    event?.preventDefault();
    const message = (nextPrompt ?? prompt).trim();
    if (!message || isWorking) {
      return;
    }

    const userMessage: ChatMessage = {
      id: `${Date.now()}-user`,
      role: "user",
      content: message
    };

    const loadingMessage: ChatMessage = {
      id: `${Date.now()}-assistant`,
      role: "assistant",
      content: "Thinking...",
      status: "loading"
    };

    setMessages((current) => [...current, userMessage, loadingMessage]);
    setPrompt("");
    setIsWorking(true);

    try {
      const response = await resolvePromptWithFallback(message, lastSkuId, activeToken);
      if (response.nextSkuId) {
        setLastSkuId(response.nextSkuId);
      }

      setMessages((current) =>
        current.map((item) =>
          item.id === loadingMessage.id
            ? {
                ...item,
                content: response.content,
                citations: response.citations ?? undefined,
                status: "done",
                sourceKind: response.sourceKind
              }
            : item
        )
      );
    } catch (error) {
      const description = getErrorMessage(error);
      toast.error("Chat action failed", {
        description
      });
      setMessages((current) =>
        current.map((item) =>
          item.id === loadingMessage.id
            ? {
                ...item,
                content: `I could not complete that action: ${description}`,
                citations: ["The frontend can only orchestrate the currently available backend paths."],
                status: "done",
                sourceKind: "local"
              }
            : item
        )
      );
    } finally {
      setIsWorking(false);
    }
  };

  if (variant === "floating") {
    return (
      <Card className="flex h-[min(76vh,680px)] w-[min(440px,calc(100vw-1rem))] flex-col overflow-hidden rounded-[28px] border border-black/10 bg-white/95 shadow-panel backdrop-blur">
        <div className="flex items-start justify-between gap-3 border-b border-black/5 px-4 py-4">
          <div>
            <div className="text-[11px] uppercase tracking-[0.24em] text-slate-500">BC4 Procurement Agent</div>
            <div className="mt-2 text-lg font-semibold text-slate-900">{modeLabel}</div>
          </div>
          <div className="flex items-center gap-2">
            <Badge className="border-chrome-200 bg-chrome-50 text-chrome-800">{modeBadge}</Badge>
            <Button variant="ghost" className="h-10 w-10 rounded-full px-0" onClick={onClose} aria-label="Minimize chat">
              <Minimize2 className="h-4 w-4" />
            </Button>
          </div>
        </div>

        <div className="border-b border-black/5 px-4 py-3">
          <div className="text-xs text-slate-500">Ask about SKUs, seasonal plans, warnings, or PRs.</div>
        </div>

        <div className="flex-1 space-y-4 overflow-y-auto px-4 py-4">
          {messages.map((message) => (
            <ChatBubble key={message.id} message={message} compact />
          ))}
        </div>

        <form onSubmit={(event) => void handleSubmit(event)} className="border-t border-black/5 px-4 py-4">
          <div className="flex gap-3">
            <Input
              value={prompt}
              onChange={(event) => setPrompt(event.target.value)}
              placeholder="Ask for risky SKUs, explain a SKU, or generate a PR."
            />
            <Button type="submit" disabled={isWorking} className="h-11 w-11 rounded-full px-0">
              {isWorking ? <Loader2 className="h-4 w-4 animate-spin" /> : <Send className="h-4 w-4" />}
            </Button>
          </div>
        </form>
      </Card>
    );
  }

  return (
    <div className="grid gap-6 xl:grid-cols-[0.7fr_1.3fr]">
      <Card className="rounded-[28px]">
        <div className="flex items-start justify-between gap-3">
          <div>
            <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Copilot-style starter</div>
            <h3 className="mt-2 text-2xl font-semibold text-slate-900">Supported prompts</h3>
            <p className="mt-2 text-sm leading-6 text-slate-600">{modeDescription}</p>
          </div>
        </div>

        <div className="mt-6 space-y-3">
          {starterPrompts.map((item) => (
            <button
              key={item}
              type="button"
              onClick={() => void handleSubmit(undefined, item)}
              className="w-full rounded-3xl border border-black/5 bg-white/80 px-4 py-4 text-left text-sm font-semibold text-slate-800 transition hover:bg-white"
            >
              {item}
            </button>
          ))}
        </div>

        <div className="mt-6 rounded-3xl border border-dashed border-slate-200 bg-slate-50 px-4 py-4 text-sm leading-6 text-slate-600">
          {sidebarHint}
        </div>
      </Card>

      <Card className="flex min-h-[70vh] flex-col rounded-[28px] p-0">
        <div className="flex items-center justify-between border-b border-black/5 px-5 py-4 sm:px-6">
          <div>
            <div className="text-xs uppercase tracking-[0.24em] text-slate-500">BC4 Procurement Agent</div>
            <div className="mt-2 text-xl font-semibold text-slate-900">{modeLabel}</div>
          </div>
          <Badge className="border-chrome-200 bg-chrome-50 text-chrome-800">{modeBadge}</Badge>
        </div>

        <div className="flex-1 space-y-4 overflow-y-auto px-5 py-5 sm:px-6">
          {messages.map((message) => (
            <ChatBubble key={message.id} message={message} />
          ))}
        </div>

        <form onSubmit={(event) => void handleSubmit(event)} className="border-t border-black/5 px-5 py-4 sm:px-6">
          <div className="flex gap-3">
            <Input
              value={prompt}
              onChange={(event) => setPrompt(event.target.value)}
              placeholder="Ask for risky SKUs, seasonal plans, warnings, explain a SKU, or generate a PR."
            />
            <Button type="submit" disabled={isWorking}>
              {isWorking ? <Loader2 className="h-4 w-4 animate-spin" /> : <Send className="h-4 w-4" />}
            </Button>
          </div>
        </form>
      </Card>
    </div>
  );
}

function ChatBubble({ message, compact = false }: { message: ChatMessage; compact?: boolean }) {
  return (
    <div key={message.id} className={message.role === "user" ? "flex justify-end" : "flex justify-start"}>
      <div
        className={cn(
          "rounded-[26px] px-4 py-4 text-sm leading-6",
          compact ? "max-w-[92%]" : "max-w-[85%]",
          message.role === "user" ? "bg-chrome-900 text-white" : "border border-black/5 bg-white/80 text-slate-800"
        )}
      >
        {renderMessageContent(message)}
        {message.role === "assistant" && message.sourceKind ? (
          <div className="mt-3 flex flex-wrap gap-2">
            <Badge
              className={
                message.sourceKind === "ai"
                  ? "border-cyan-200 bg-cyan-100 text-cyan-800"
                  : "border-amber-200 bg-amber-100 text-amber-800"
              }
            >
              {message.sourceKind === "ai" ? "AI answered" : "Local fallback"}
            </Badge>
          </div>
        ) : null}
      </div>
    </div>
  );
}

function renderMessageContent(message: ChatMessage) {
  if (message.role === "user") {
    return <div className="whitespace-pre-wrap">{message.content}</div>;
  }

  return <MarkdownContent content={message.content} />;
}
