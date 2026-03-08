# Decision Cockpit Frontend

Next.js 14 dashboard for BC4 procurement operations. The frontend is designed to work with the existing Azure backend as-is and does not change backend behavior.

## What is live now

- `GET /api/sku/alerts`
- `GET /api/sku/warnings`
- `GET /api/sku/{sku_id}/metrics`
- `GET /api/sku/{sku_id}/seasonal_plan`
- `GET /api/suppliers/reliability`
- `GET /api/pr`
- `POST /api/pr`
- `PATCH /api/pr/{pr_id}/edit` with `x-requester-key`
- `DELETE /api/pr/{pr_id}` with `x-requester-key`
- `PATCH /api/pr/{pr_id}` with `x-manager-key`

These flows are wired into:

- `/dashboard`
- `/skus`
- `/skus/[id]`
- `/approver`
- `/chat` for the supported prompts that can be mapped onto the live endpoints

## Routes

- `/login`
- `/dashboard`
- `/ingest`
- `/skus`
- `/skus/[id]`
- `/approver`
- `/chat`
- `/bi`

## Local setup

1. Install Node.js 18.18+ or 20+.
2. Copy `.env.example` to `.env.local`.
3. Fill in `NEXT_PUBLIC_API_BASE_URL` with your Azure Function base URL.
4. Optionally fill in `NEXT_PUBLIC_POWERBI_EMBED_URL`.
5. If your requester and manager PR APIs are protected, fill in the matching key values below.
6. Run:

```bash
npm install
npm run dev
```

Then open `http://localhost:3000`.

## Environment variables

```env
NEXT_PUBLIC_API_BASE_URL=https://<your-function-app>.azurewebsites.net
NEXT_PUBLIC_POWERBI_EMBED_URL=
# Optional legacy values. /chat no longer requires browser MSAL sign-in.
NEXT_PUBLIC_AZURE_TENANT_ID=
NEXT_PUBLIC_AZURE_CLIENT_ID=
NEXT_PUBLIC_REQUESTER_KEY=
NEXT_PUBLIC_MANAGER_KEY=demo-manager-123
NEXT_PUBLIC_MANAGER_USER=manager
NEXT_PUBLIC_MANAGER_PASS=123456
```

## Foundry chat auth setup

The `/chat` page now assumes the backend owns Foundry auth.

- Real mode: frontend calls `POST /api/chat` directly
- Optional debug mode: paste a short-lived Azure CLI token into the chat page and the frontend will send it as `Authorization: Bearer ...`
- Fallback mode: if the backend proxy fails, the page falls back to the existing local resolver

Expected backend setup:

1. `FOUNDRY_RESPONSES_URL` is configured in Function App settings
2. If the request includes a bearer token, `/api/chat` forwards that token to the Foundry Responses API
3. Otherwise the Function backend uses `DefaultAzureCredential`
4. For local backend testing, run `az login`
5. For deployed Azure Functions, enable system-assigned managed identity
6. Grant the backend identity access to the published Foundry Agent / Responses API

The frontend no longer requires browser MSAL sign-in to use `/chat`.

## Demo flow

1. Open `/dashboard` and confirm the live risk SKU list loads from Azure Functions.
2. Click `SKU0015` or any other live SKU.
3. On `/skus/[id]`, review the live metrics, seasonal plan, and create a PR.
4. Open `/login`, sign in with the manager credentials from env, then open `/approver`.
5. Review the live PR list and use `Approve & Draft Email` or `Reject`.
6. Open `/chat` and try:
   - `List risky SKUs`
   - `Show seasonal plan for SKU0015`
   - `Show obsolete warnings`
   - `Explain SKU0015`
   - `Generate PR for SKU0015`
   - `Show supplier reliability`
7. Open `/bi` to view Power BI if configured, or the fallback live risk chart if not.
8. Optional: save a manual Azure CLI token in the global sidebar token panel to unlock real `/api/chat` usage from both `/chat` and `/skus/[id]`.

## Current implementation notes

- Numeric fields from the Azure backend are normalized in the frontend because several metrics come back as decimal strings.
- Pending PRs are now read from `GET /api/pr`, with `localStorage` fallback retained for demo continuity if the live PR list is temporarily unavailable.
- SKU detail now detects an existing pending PR for the current SKU and switches from create mode to edit/delete mode to avoid duplicate pending requests.
- SKU list now separates alert SKUs that already have pending PRs and exposes edit/delete actions for them.
- Supplier reliability is now read from `GET /api/suppliers/reliability` and shown on the dashboard as a live scorecard.
- Obsolete, slow mover, overstock, stockout, and quality warnings are now read from `GET /api/sku/warnings` and shown on the dashboard as a live early-warning card.
- Seasonal demand planning is now read from `GET /api/sku/{sku_id}/seasonal_plan`, shown as a live preview on the dashboard, and exposed as a full planner inside SKU detail.
- The approver page uses a demo cookie gate based on public env credentials. This is intentionally not production authentication.
- Approve and reject actions now call `PATCH /api/pr/{pr_id}` with `x-manager-key`, using `NEXT_PUBLIC_MANAGER_KEY`.
- Approver also resolves a frontend-only authority route and opens a `mailto:` draft after successful approval so the manager can route the approved PR in one click.
- Requester-side edit and delete actions call `PATCH /api/pr/{pr_id}/edit` and `DELETE /api/pr/{pr_id}` with `x-requester-key`, using `NEXT_PUBLIC_REQUESTER_KEY`.
- The sidebar now includes a session-only manual token panel. If you paste an Azure CLI token there, `/chat` and `/skus/[id]` will send it through `/api/chat`.
- SKU detail keeps the rule-generated insight as fallback, but upgrades to real agent output when a valid manual token is saved and `/api/chat` succeeds.
- The chat page now always tries the real `/api/chat` proxy first and falls back to local orchestration if the backend proxy fails. The fallback path supports risky SKU lookup, seasonal planning, warning lookup, supplier reliability, SKU explanation, and PR creation.

## Missing backend APIs and recommended contracts

### 1. Ingestion upload

Needed to power `/ingest`.

`POST /api/ingest`

Request:
- `multipart/form-data`
- fields:
  - `payload`: uploaded `.zip` or `.csv`
  - optional `source_name`

Response:

```json
{
  "run_id": "ING-20260307-0001",
  "timestamp": "2026-03-07T01:45:00Z",
  "status": "COMPLETED",
  "tables": [
    { "table": "products", "rows_loaded": 30, "errors": 0 },
    { "table": "inventory_snapshot", "rows_loaded": 120, "errors": 0 }
  ]
}
```

### 2. Ingestion history

Needed for last-run status and audit trail.

`GET /api/ingest/runs`

Response:

```json
{
  "items": [
    {
      "run_id": "ING-20260307-0001",
      "timestamp": "2026-03-07T01:45:00Z",
      "status": "COMPLETED"
    }
  ]
}
```

### 3. Foundry Agent chat proxy

The frontend now expects this route to exist as a server-side proxy to the Foundry Responses API.

`POST /api/chat`

Request:

```json
{
  "message": "Explain SKU0015"
}
```

Response:

```json
{
  "reply": "Decision and evidence...",
  "raw": {
    "id": "resp_123",
    "status": "completed"
  }
}
```

Recommended implementation:

- Azure Function proxy that calls the Foundry Responses API server-side with `DefaultAzureCredential`.
- Allow `Authorization: Bearer ...` on `/api/chat` for manual debug flows from the chat page.
- Local development can use Azure CLI credentials after `az login`.
- Deployed Azure Functions can use system-assigned managed identity from the same code path.
- Keep `FOUNDRY_RESPONSES_URL` in Function App settings.
- Grant the backend identity access to the published Agent / Responses API target.

## What remains placeholder-only

- PR interception based on lifecycle or obsolete policy
- Real ingestion execution and run history
- Deep historical trend analysis beyond the current warnings API

## Verification checklist

After installing dependencies, verify:

- `npm run lint`
- `npm run typecheck`
- `npm run dev`

Then test:

- dashboard loads live alerts
- dashboard loads live warnings, supplier reliability, and seasonal preview
- SKU detail loads live metrics and seasonal plan
- PR creation succeeds and stores locally
- approver login protects `/approver`
- chat supports the live risk, seasonal, warning, supplier, explanation, and PR prompts
- BI fallback works without a Power BI embed URL
