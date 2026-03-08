"use client";

import { PublicClientApplication } from "@azure/msal-browser";

import { publicConfig } from "@/lib/config";

export const AI_SCOPES = ["https://ai.azure.com/.default"];

let msalInstance: PublicClientApplication | null = null;

export function getMsalInstance() {
  if (!publicConfig.azureClientId || !publicConfig.azureTenantId) {
    return null;
  }

  if (!msalInstance) {
    msalInstance = new PublicClientApplication({
      auth: {
        clientId: publicConfig.azureClientId,
        authority: `https://login.microsoftonline.com/${publicConfig.azureTenantId}`,
        redirectUri: typeof window !== "undefined" ? window.location.origin : "http://localhost:3000"
      },
      cache: {
        cacheLocation: "sessionStorage"
      }
    });
  }

  return msalInstance;
}
