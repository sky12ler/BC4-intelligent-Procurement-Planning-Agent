import { publicConfig } from "@/lib/config";

type ApiRequestInit = RequestInit & {
  timeoutMs?: number;
};

export class ApiError extends Error {
  status: number;
  payload: unknown;

  constructor(message: string, status = 500, payload: unknown = null) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.payload = payload;
  }
}

export async function apiRequest<T>(path: string, init?: ApiRequestInit): Promise<T> {
  if (!publicConfig.apiBaseUrl) {
    throw new ApiError("Missing NEXT_PUBLIC_API_BASE_URL. Add your Azure Function base URL in .env.local.", 500);
  }

  const controller = new AbortController();
  const timeoutMs = init?.timeoutMs ?? 15_000;
  const timeout = setTimeout(() => controller.abort(), timeoutMs);

  try {
    const headers = new Headers(init?.headers);
    const shouldSetJsonContentType =
      init?.body !== undefined && init.body !== null && !(init.body instanceof FormData) && !headers.has("Content-Type");

    if (shouldSetJsonContentType) {
      headers.set("Content-Type", "application/json");
    }

    const { timeoutMs: _timeoutMs, ...requestInit } = init ?? {};
    const response = await fetch(`${publicConfig.apiBaseUrl}${path}`, {
      ...requestInit,
      cache: "no-store",
      headers,
      signal: controller.signal
    });

    const rawBody = await response.text();
    const payload = rawBody ? tryParseJson(rawBody) : null;

    if (!response.ok) {
      const message =
        typeof payload === "object" && payload && "error" in payload
          ? String((payload as { error?: string }).error)
          : `Request failed with status ${response.status}`;
      throw new ApiError(message, response.status, payload);
    }

    return payload as T;
  } catch (error) {
    if (error instanceof ApiError) {
      throw error;
    }

    if (error instanceof Error && error.name === "AbortError") {
      throw new ApiError("Request timed out while contacting the Azure backend.", 408);
    }

    throw new ApiError(error instanceof Error ? error.message : "Unexpected request failure.");
  } finally {
    clearTimeout(timeout);
  }
}

function tryParseJson(value: string) {
  try {
    return JSON.parse(value) as unknown;
  } catch {
    return value;
  }
}
