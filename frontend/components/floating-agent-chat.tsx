"use client";

import { useEffect, useState } from "react";
import { Bot } from "lucide-react";

import { ProcurementChatExperience } from "@/components/procurement-chat-experience";

export function FloatingAgentChat({ hidden = false }: { hidden?: boolean }) {
  const [isOpen, setIsOpen] = useState(false);

  useEffect(() => {
    if (hidden) {
      setIsOpen(false);
    }
  }, [hidden]);

  if (hidden) {
    return null;
  }

  return (
    <div className="fixed bottom-5 right-5 z-40">
      {isOpen ? (
        <ProcurementChatExperience variant="floating" onClose={() => setIsOpen(false)} />
      ) : (
        <button
          type="button"
          onClick={() => setIsOpen(true)}
          className="inline-flex items-center gap-3 rounded-full bg-chrome-900 px-5 py-3 text-sm font-semibold text-white shadow-panel transition hover:bg-chrome-800"
        >
          <Bot className="h-4 w-4" />
          Open Agent Chat
        </button>
      )}
    </div>
  );
}
