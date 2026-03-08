"use client";

import { useEffect, useState } from "react";

const STORAGE_KEY = "dc_agent_manual_token";
const UPDATE_EVENT = "dc-agent-token-updated";

export interface StoredAgentToken {
  token: string;
  updatedAt: string;
}

function readStoredAgentToken() {
  if (typeof window === "undefined") {
    return null;
  }

  const raw = window.sessionStorage.getItem(STORAGE_KEY);
  if (!raw) {
    return null;
  }

  try {
    const parsed = JSON.parse(raw) as StoredAgentToken;
    if (!parsed.token) {
      return null;
    }
    return parsed;
  } catch {
    return null;
  }
}

function writeStoredAgentToken(value: StoredAgentToken | null) {
  if (typeof window === "undefined") {
    return;
  }

  if (value) {
    window.sessionStorage.setItem(STORAGE_KEY, JSON.stringify(value));
  } else {
    window.sessionStorage.removeItem(STORAGE_KEY);
  }

  window.dispatchEvent(new Event(UPDATE_EVENT));
}

export function useAgentTokenStore() {
  const [storedToken, setStoredToken] = useState<StoredAgentToken | null>(null);

  useEffect(() => {
    const sync = () => setStoredToken(readStoredAgentToken());

    sync();
    window.addEventListener("storage", sync);
    window.addEventListener(UPDATE_EVENT, sync);

    return () => {
      window.removeEventListener("storage", sync);
      window.removeEventListener(UPDATE_EVENT, sync);
    };
  }, []);

  const activeToken = storedToken?.token ?? "";

  const saveToken = (token: string) => {
    const cleaned = token.trim();
    if (!cleaned) {
      writeStoredAgentToken(null);
      return;
    }

    writeStoredAgentToken({
      token: cleaned,
      updatedAt: new Date().toISOString()
    });
  };

  const clearToken = () => writeStoredAgentToken(null);

  return {
    storedToken,
    activeToken,
    updatedAt: storedToken?.updatedAt ?? null,
    stateVersion: storedToken?.updatedAt ?? "none",
    saveToken,
    clearToken
  };
}
