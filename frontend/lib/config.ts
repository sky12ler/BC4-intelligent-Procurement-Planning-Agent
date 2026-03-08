export const publicConfig = {
  apiBaseUrl: process.env.NEXT_PUBLIC_API_BASE_URL?.trim() ?? "",
  powerBiEmbedUrl: process.env.NEXT_PUBLIC_POWERBI_EMBED_URL?.trim() ?? "",
  azureTenantId: process.env.NEXT_PUBLIC_AZURE_TENANT_ID?.trim() ?? "",
  azureClientId: process.env.NEXT_PUBLIC_AZURE_CLIENT_ID?.trim() ?? "",
  requesterKey:
    process.env.NEXT_PUBLIC_REQUESTER_KEY?.trim() ??
    process.env.NEXT_PUBLIC_MANAGER_KEY?.trim() ??
    "",
  managerKey: process.env.NEXT_PUBLIC_MANAGER_KEY?.trim() ?? "demo-manager-123",
  managerUser: process.env.NEXT_PUBLIC_MANAGER_USER?.trim() ?? "manager",
  managerPass: process.env.NEXT_PUBLIC_MANAGER_PASS?.trim() ?? "123456"
};

export const MANAGER_SESSION_COOKIE = "dc_manager_session";

export const decisionThresholds = {
  minLastingMonths: 1.5,
  maxFailureRate: 0.035,
  obsoleteDays: 180,
  slowMoverDays: 60,
  overstockMonths: 6,
  seasonalHorizonDays: 90,
  seasonalTargetCoverMonths: 3
} as const;
