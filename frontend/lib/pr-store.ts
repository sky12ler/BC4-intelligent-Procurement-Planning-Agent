"use client";

import { useEffect, useState } from "react";

import type { PurchaseRequestRecord, PurchaseRequestStatus } from "@/lib/api/types";

const STORAGE_KEY = "pr_created";
const UPDATE_EVENT = "decision-cockpit-pr-update";

export function readPurchaseRequests(): PurchaseRequestRecord[] {
  if (typeof window === "undefined") {
    return [];
  }

  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) {
      return [];
    }

    const parsed = JSON.parse(raw) as PurchaseRequestRecord[];
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

export function persistPurchaseRequest(record: PurchaseRequestRecord) {
  const current = readPurchaseRequests();
  const existingIndex = current.findIndex((item) => item.prId === record.prId);

  if (existingIndex >= 0) {
    current[existingIndex] = record;
  } else {
    current.unshift(record);
  }

  writePurchaseRequests(current);
}

export function updatePurchaseRequestStatus(
  prId: number,
  status: PurchaseRequestStatus,
  approver: string,
  comment?: string
) {
  const current = readPurchaseRequests();
  const next = current.map((item) =>
    item.prId === prId
      ? {
          ...item,
          status,
          approver,
          comment,
          updatedAt: new Date().toISOString()
        }
      : item
  );

  writePurchaseRequests(next);
}

export function removePurchaseRequest(prId: number) {
  const current = readPurchaseRequests();
  writePurchaseRequests(current.filter((item) => item.prId !== prId));
}

export function usePurchaseRequests() {
  const [records, setRecords] = useState<PurchaseRequestRecord[]>([]);

  useEffect(() => {
    const sync = () => setRecords(readPurchaseRequests());
    sync();

    window.addEventListener("storage", sync);
    window.addEventListener(UPDATE_EVENT, sync);
    return () => {
      window.removeEventListener("storage", sync);
      window.removeEventListener(UPDATE_EVENT, sync);
    };
  }, []);

  return records;
}

function writePurchaseRequests(records: PurchaseRequestRecord[]) {
  if (typeof window === "undefined") {
    return;
  }

  window.localStorage.setItem(STORAGE_KEY, JSON.stringify(records));
  window.dispatchEvent(new Event(UPDATE_EVENT));
}
