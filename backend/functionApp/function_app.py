import json
import os
import logging
import azure.functions as func
import psycopg2
import psycopg2.extras
import requests
from azure.identity import DefaultAzureCredential
from datetime import date

app = func.FunctionApp(http_auth_level=func.AuthLevel.ANONYMOUS)

def _get_conn():
    return psycopg2.connect(
        host=os.environ["PGHOST"],
        port=os.environ.get("PGPORT", "5432"),
        dbname=os.environ["PGDATABASE"],
        user=os.environ["PGUSER"],
        password=os.environ["PGPASSWORD"],
        sslmode=os.environ.get("PGSSLMODE", "require"),
    )

@app.route(route="sku/{sku_id}/metrics", methods=["GET"])
def sku_metrics(req: func.HttpRequest) -> func.HttpResponse:
    sku_id = req.route_params.get("sku_id")
    if not sku_id:
        return func.HttpResponse("Missing sku_id", status_code=400)

    sql = "SELECT * FROM vw_sku_metrics WHERE sku_id = %s;"
    try:
        with _get_conn() as conn:
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                cur.execute(sql, (sku_id,))
                row = cur.fetchone()

        if not row:
            return func.HttpResponse(
                json.dumps({"error": "SKU not found", "sku_id": sku_id}),
                mimetype="application/json",
                status_code=404,
            )

        return func.HttpResponse(json.dumps(row, default=str), mimetype="application/json", status_code=200)

    except Exception as e:
        logging.exception("sku_metrics failed")
        return func.HttpResponse(
            json.dumps({"error": "server_error", "detail": str(e)}),
            mimetype="application/json",
            status_code=500,
        )

@app.route(route="sku/alerts", methods=["GET"])
def sku_alerts(req: func.HttpRequest) -> func.HttpResponse:
    min_lasting = float(req.params.get("min_lasting", "1.5"))
    max_failure = float(req.params.get("max_failure", "0.035"))

    sql = """
    SELECT sku_id, category, supplier_id, total_stock, ams_3m, stock_lasting_3m, failure_rate_12m
    FROM vw_sku_metrics
    WHERE
      (stock_lasting_3m IS NOT NULL AND stock_lasting_3m < %s)
      OR
      (failure_rate_12m IS NOT NULL AND failure_rate_12m > %s)
    ORDER BY stock_lasting_3m NULLS LAST
    LIMIT 50;
    """

    try:
        with _get_conn() as conn:
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                cur.execute(sql, (min_lasting, max_failure))
                rows = cur.fetchall()

        return func.HttpResponse(
            json.dumps({"min_lasting": min_lasting, "max_failure": max_failure, "items": rows}, default=str),
            mimetype="application/json",
            status_code=200,
        )
    except Exception as e:
        logging.exception("sku_alerts failed")
        return func.HttpResponse(
            json.dumps({"error": "server_error", "detail": str(e)}),
            mimetype="application/json",
            status_code=500,
        )

@app.route(route="pr", methods=["GET", "POST"])
def pr_collection(req: func.HttpRequest) -> func.HttpResponse:
    # ---- GET: list PRs ----
    if req.method == "GET":
        status = req.params.get("status")   # PENDING / APPROVED / REJECTED / None
        sku_id = req.params.get("sku_id")   # optional
        try:
            limit = int(req.params.get("limit", "50"))
            offset = int(req.params.get("offset", "0"))
            limit = max(1, min(limit, 200))
            offset = max(0, offset)
        except Exception:
            return func.HttpResponse("limit/offset must be integers", status_code=400)

        sql = """
        SELECT pr_id, created_at, sku_id, recommended_qty, reason, status,
               approver, decided_at, comment
        FROM purchase_requests
        WHERE (%s IS NULL OR status = %s)
          AND (%s IS NULL OR sku_id = %s)
        ORDER BY created_at DESC
        LIMIT %s OFFSET %s;
        """
        params = (status, status, sku_id, sku_id, limit, offset)

        try:
            with _get_conn() as conn:
                with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                    cur.execute(sql, params)
                    rows = cur.fetchall()

            return func.HttpResponse(
                json.dumps({"items": rows, "limit": limit, "offset": offset}, default=str),
                mimetype="application/json",
                status_code=200,
            )
        except Exception as e:
            logging.exception("list_pr failed")
            return func.HttpResponse(
                json.dumps({"error": "server_error", "detail": str(e)}),
                mimetype="application/json",
                status_code=500,
            )

    # ---- POST: create PR (你的原逻辑) ----
    try:
        body = req.get_json()
    except Exception:
        return func.HttpResponse("Invalid JSON body", status_code=400)

    sku_id = body.get("sku_id")
    recommended_qty = body.get("recommended_qty")
    reason = body.get("reason", "")

    if not sku_id or recommended_qty is None:
        return func.HttpResponse("Missing sku_id or recommended_qty", status_code=400)

    try:
        recommended_qty = int(recommended_qty)
        if recommended_qty <= 0:
            return func.HttpResponse("recommended_qty must be > 0", status_code=400)
    except Exception:
        return func.HttpResponse("recommended_qty must be an integer", status_code=400)

    sql = """
    INSERT INTO purchase_requests (sku_id, recommended_qty, reason, status)
    VALUES (%s, %s, %s, 'PENDING')
    RETURNING pr_id, created_at, sku_id, recommended_qty, status;
    """

    try:
        with _get_conn() as conn:
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                cur.execute(sql, (sku_id, recommended_qty, reason))
                row = cur.fetchone()
            conn.commit()

        return func.HttpResponse(json.dumps(row, default=str), mimetype="application/json", status_code=200)
    except Exception as e:
        logging.exception("create_pr failed")
        return func.HttpResponse(
            json.dumps({"error": "server_error", "detail": str(e)}),
            mimetype="application/json",
            status_code=500,
        )
    
def _extract_responses_text(data):
    if not isinstance(data, dict):
        return None

    for key in ("output_text", "response", "text"):
        value = data.get(key)
        if isinstance(value, str) and value.strip():
            return value.strip()

    output = data.get("output")
    if isinstance(output, list):
        text_parts = []
        for entry in output:
            if not isinstance(entry, dict):
                continue
            content = entry.get("content")
            if not isinstance(content, list):
                continue
            for item in content:
                if not isinstance(item, dict):
                    continue
                text = item.get("text")
                if isinstance(text, str) and text.strip():
                    text_parts.append(text.strip())

        if text_parts:
            return "\n\n".join(text_parts)

    return None

@app.route(route="chat", methods=["POST"])
def chat(req: func.HttpRequest) -> func.HttpResponse:
    try:
        body = req.get_json()
    except Exception:
        return func.HttpResponse("Invalid JSON body", status_code=400)

    message = (body.get("message") or "").strip()
    if not message:
        return func.HttpResponse("Missing message", status_code=400)

    foundry_url = os.environ.get("FOUNDRY_RESPONSES_URL")
    if not foundry_url:
        return func.HttpResponse(
            json.dumps({"error": "missing_FOUNDRY_RESPONSES_URL"}),
            mimetype="application/json",
            status_code=500,
        )

    payload = {"input": message}

    try:
        auth = req.headers.get("authorization", "")
        if auth.lower().startswith("bearer "):
            token = auth.split(" ", 1)[1].strip()
            if not token:
                return func.HttpResponse(
                    json.dumps({"error": "invalid_bearer_token"}),
                    mimetype="application/json",
                    status_code=401,
                )
            auth_mode = "forwarded_bearer"
        else:
            credential = DefaultAzureCredential(exclude_interactive_browser_credential=True)
            token = credential.get_token("https://ai.azure.com/.default").token
            auth_mode = "default_azure_credential"

        r = requests.post(
            foundry_url,
            headers={
                "Authorization": f"Bearer {token}",
                "Content-Type": "application/json",
            },
            json=payload,
            timeout=60,
        )

        if r.status_code >= 400:
            return func.HttpResponse(
                json.dumps({"error": "foundry_error", "status": r.status_code, "detail": r.text, "auth_mode": auth_mode}),
                mimetype="application/json",
                status_code=502,
            )

        data = r.json()
        reply = _extract_responses_text(data)

        return func.HttpResponse(
            json.dumps({"reply": reply, "raw": data, "auth_mode": auth_mode}, ensure_ascii=False),
            mimetype="application/json",
            status_code=200,
        )
    except Exception as e:
        logging.exception("chat proxy failed")
        return func.HttpResponse(
            json.dumps({"error": "server_error", "detail": str(e)}),
            mimetype="application/json",
            status_code=500,
        )

@app.route(route="pr/{pr_id}", methods=["PATCH"])
def update_pr(req: func.HttpRequest) -> func.HttpResponse:
    # manager auth (demo)
    manager_key = os.environ.get("MANAGER_KEY", "")
    provided_key = req.headers.get("x-manager-key", "")

    if not manager_key or provided_key != manager_key:
        return func.HttpResponse(
            json.dumps({"error": "unauthorized"}),
            mimetype="application/json",
            status_code=401,
        )

    pr_id = req.route_params.get("pr_id")
    try:
        pr_id = int(pr_id)
    except Exception:
        return func.HttpResponse("pr_id must be integer", status_code=400)

    try:
        body = req.get_json()
    except Exception:
        return func.HttpResponse("Invalid JSON body", status_code=400)

    new_status = body.get("status")
    approver = body.get("approver", "manager")
    comment = body.get("comment", "")

    if new_status not in ("APPROVED", "REJECTED"):
        return func.HttpResponse("status must be APPROVED or REJECTED", status_code=400)

    sql = """
    UPDATE purchase_requests
    SET status = %s,
        approver = %s,
        decided_at = now(),
        comment = %s
    WHERE pr_id = %s
    RETURNING pr_id, created_at, sku_id, recommended_qty, reason, status, approver, decided_at, comment;
    """

    try:
        with _get_conn() as conn:
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                cur.execute(sql, (new_status, approver, comment, pr_id))
                row = cur.fetchone()
            conn.commit()

        if not row:
            return func.HttpResponse(
                json.dumps({"error": "not_found", "pr_id": pr_id}),
                mimetype="application/json",
                status_code=404,
            )

        return func.HttpResponse(json.dumps(row, default=str), mimetype="application/json", status_code=200)

    except Exception as e:
        logging.exception("update_pr failed")
        return func.HttpResponse(
            json.dumps({"error": "server_error", "detail": str(e)}),
            mimetype="application/json",
            status_code=500,
        )
    
@app.route(route="suppliers/reliability", methods=["GET"])
def supplier_reliability(req: func.HttpRequest) -> func.HttpResponse:
    try:
        limit = int(req.params.get("limit", "50"))
        limit = max(1, min(limit, 200))
    except Exception:
        return func.HttpResponse("limit must be integer", status_code=400)

    sql = """
    SELECT *
    FROM vw_supplier_reliability
    ORDER BY reliability_score DESC
    LIMIT %s;
    """

    try:
        with _get_conn() as conn:
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                cur.execute(sql, (limit,))
                rows = cur.fetchall()

        return func.HttpResponse(
            json.dumps({"items": rows, "limit": limit}, default=str),
            mimetype="application/json",
            status_code=200,
        )
    except Exception as e:
        logging.exception("supplier_reliability failed")
        return func.HttpResponse(
            json.dumps({"error": "server_error", "detail": str(e)}),
            mimetype="application/json",
            status_code=500,
        )
    
@app.route(route="sku/warnings", methods=["GET"])
def sku_warnings(req: func.HttpRequest) -> func.HttpResponse:
    # thresholds (can be tuned from UI)
    try:
        obsolete_days = int(req.params.get("obsolete_days", "180"))
        slow_days = int(req.params.get("slow_days", "60"))
        min_lasting = float(req.params.get("min_lasting", "1.5"))
        max_failure = float(req.params.get("max_failure", "0.035"))
        overstock_months = float(req.params.get("overstock_months", "6"))
        limit = int(req.params.get("limit", "200"))
        limit = max(1, min(limit, 500))
    except Exception:
        return func.HttpResponse("Invalid query params", status_code=400)

    sql = """
WITH ref AS (
  SELECT MAX(date) AS as_of_date FROM sales_transactions
),
sales AS (
  SELECT
    st.sku_id,
    MAX(st.date) AS last_sale_date,
    SUM(CASE WHEN st.date >= (ref.as_of_date - INTERVAL '30 days') THEN st.qty ELSE 0 END) AS sales_30d,
    SUM(CASE WHEN st.date >= (ref.as_of_date - INTERVAL '90 days') THEN st.qty ELSE 0 END) AS sales_90d
  FROM sales_transactions st
  CROSS JOIN ref
  GROUP BY st.sku_id
)
SELECT
  m.sku_id,
  m.category,
  m.supplier_id,
  p.lifecycle_status,
  m.total_stock,
  m.ams_3m,
  m.stock_lasting_3m,
  m.failure_rate_12m,
  ref.as_of_date,
  s.last_sale_date,
  CASE
    WHEN s.last_sale_date IS NULL THEN NULL
    ELSE (ref.as_of_date - s.last_sale_date)
  END AS days_since_last_sale,
  COALESCE(s.sales_30d, 0) AS sales_30d,
  COALESCE(s.sales_90d, 0) AS sales_90d,

  CASE
    WHEN (p.lifecycle_status ILIKE 'EOL%%' OR p.lifecycle_status ILIKE 'OBSOLETE%%') THEN true
    WHEN s.last_sale_date IS NULL THEN true
    WHEN (ref.as_of_date - s.last_sale_date) >= %s THEN true
    ELSE false
  END AS obsolete_risk,

  CASE
    WHEN s.last_sale_date IS NULL THEN false
    WHEN (ref.as_of_date - s.last_sale_date) >= %s
     AND (ref.as_of_date - s.last_sale_date) <  %s THEN true
    ELSE false
  END AS slow_mover,

  CASE
    WHEN m.ams_3m IS NULL OR m.ams_3m = 0 THEN false
    WHEN m.total_stock > (m.ams_3m * %s) THEN true
    WHEN m.stock_lasting_3m IS NOT NULL AND m.stock_lasting_3m > %s THEN true
    ELSE false
  END AS overstock,

  CASE
    WHEN m.stock_lasting_3m IS NOT NULL AND m.stock_lasting_3m < %s THEN true
    ELSE false
  END AS stockout_risk,

  CASE
    WHEN m.failure_rate_12m IS NOT NULL AND m.failure_rate_12m > %s THEN true
    ELSE false
  END AS quality_risk

FROM vw_sku_metrics m
LEFT JOIN sales s ON s.sku_id = m.sku_id
CROSS JOIN ref
LEFT JOIN products p ON p.sku_id = m.sku_id
ORDER BY
  stockout_risk DESC,
  obsolete_risk DESC,
  overstock DESC,
  quality_risk DESC,
  m.stock_lasting_3m NULLS LAST
LIMIT %s;
    """

    # note: slow_mover uses both slow_days and obsolete_days
    params = (
  obsolete_days,     # %s 1
  slow_days,         # %s 2
  obsolete_days,     # %s 3
  overstock_months,  # %s 4
  overstock_months,  # %s 5
  min_lasting,       # %s 6
  max_failure,       # %s 7
  limit              # %s 8
)
    try:
        with _get_conn() as conn:
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                cur.execute(sql, params)
                rows = cur.fetchall()

        # add a simple recommended action in python (optional)
        for r in rows:
            if r.get("obsolete_risk") and (r.get("total_stock") or 0) > 0:
                r["recommended_action"] = "CLEARANCE / STOP_BUY"
            elif r.get("stockout_risk") and not r.get("obsolete_risk"):
                r["recommended_action"] = "REORDER"
            elif r.get("quality_risk"):
                r["recommended_action"] = "QA_REVIEW"
            elif r.get("overstock"):
                r["recommended_action"] = "SLOW_DOWN_BUY"
            else:
                r["recommended_action"] = "OK"

        return func.HttpResponse(
            json.dumps({"items": rows}, default=str),
            mimetype="application/json",
            status_code=200,
        )
    except Exception as e:
        logging.exception("sku_warnings failed")
        return func.HttpResponse(
            json.dumps({"error": "server_error", "detail": str(e)}),
            mimetype="application/json",
            status_code=500,
        )
    
@app.route(route="sku/{sku_id}/seasonal_plan", methods=["GET"])
def seasonal_plan(req: func.HttpRequest) -> func.HttpResponse:
    sku_id = req.route_params.get("sku_id")
    if not sku_id:
        return func.HttpResponse("Missing sku_id", status_code=400)

    try:
        horizon_days = int(req.params.get("horizon_days", "90"))
        target_cover_months = float(req.params.get("target_cover_months", "3"))
        horizon_days = max(1, min(horizon_days, 365))
        target_cover_months = max(0.5, min(target_cover_months, 12))
    except Exception:
        return func.HttpResponse("Invalid query params", status_code=400)

    as_of_date_raw = (req.params.get("as_of_date") or "").strip()
    as_of_date = None
    if as_of_date_raw:
        try:
            as_of_date = date.fromisoformat(as_of_date_raw)
        except ValueError:
            return func.HttpResponse("as_of_date must be YYYY-MM-DD", status_code=400)

    sql_plan = """
    WITH ref AS (
      SELECT COALESCE(%s::date, CURRENT_DATE) AS as_of_date
    ),
    sku AS (
      SELECT sku_id, category, supplier_id, ams_3m, total_stock, incoming_in_transit
      FROM vw_sku_metrics
      WHERE sku_id = %s
    ),
    matched AS (
      SELECT
        p.event_name,
        p.start_date,
        p.end_date,
        p.category_scope,
        p.uplift_multiplier,
        ref.as_of_date,
        CASE
          WHEN p.start_date <= ref.as_of_date AND p.end_date >= ref.as_of_date THEN 0
          ELSE 1
        END AS event_priority
      FROM promotions p
      CROSS JOIN ref
      CROSS JOIN sku s
      WHERE p.start_date <= (ref.as_of_date + (%s * INTERVAL '1 day'))
        AND p.end_date >= ref.as_of_date
        AND (
          p.category_scope = 'ALL'
          OR p.category_scope = s.category
        )
    ),
    chosen AS (
      SELECT
        event_name,
        start_date,
        end_date,
        category_scope,
        uplift_multiplier
      FROM matched
      ORDER BY
        event_priority ASC,
        CASE
          WHEN event_priority = 0 THEN end_date
          ELSE start_date
        END ASC,
        uplift_multiplier DESC
      LIMIT 1
    ),
    final AS (
      SELECT
        (SELECT as_of_date FROM ref) AS as_of_date,
        (SELECT sku_id FROM sku) AS sku_id,
        (SELECT category FROM sku) AS category,
        (SELECT supplier_id FROM sku) AS supplier_id,
        (SELECT ams_3m FROM sku) AS ams_3m,
        (SELECT total_stock FROM sku) AS total_stock,
        (SELECT incoming_in_transit FROM sku) AS incoming_in_transit,
        COALESCE((SELECT uplift_multiplier FROM chosen), 1.0) AS uplift_factor,
        (SELECT event_name FROM chosen) AS selected_event_name,
        (SELECT start_date FROM chosen) AS selected_event_start_date,
        (SELECT end_date FROM chosen) AS selected_event_end_date,
        (SELECT category_scope FROM chosen) AS selected_event_scope
    )
    SELECT
      f.*,
      ROUND(f.ams_3m * f.uplift_factor, 4) AS seasonal_ams_3m,
      ROUND((f.ams_3m * f.uplift_factor) * %s, 2) AS target_demand_units,
      GREATEST(
        0,
        ROUND(((f.ams_3m * f.uplift_factor) * %s) - (f.total_stock + f.incoming_in_transit), 0)
      ) AS recommended_qty
    FROM final f;
    """

    sql_events = """
    WITH ref AS (
      SELECT COALESCE(%s::date, CURRENT_DATE) AS as_of_date
    ),
    sku AS (
      SELECT sku_id, category
      FROM vw_sku_metrics
      WHERE sku_id = %s
    )
    SELECT
      p.event_name,
      p.start_date,
      p.end_date,
      p.category_scope,
      p.uplift_multiplier
    FROM promotions p
    CROSS JOIN ref
    CROSS JOIN sku s
    WHERE p.start_date <= (ref.as_of_date + (%s * INTERVAL '1 day'))
      AND p.end_date >= ref.as_of_date
      AND (p.category_scope = 'ALL' OR p.category_scope = s.category)
    ORDER BY
      CASE
        WHEN p.start_date <= ref.as_of_date AND p.end_date >= ref.as_of_date THEN 0
        ELSE 1
      END ASC,
      CASE
        WHEN p.start_date <= ref.as_of_date AND p.end_date >= ref.as_of_date THEN p.end_date
        ELSE p.start_date
      END ASC,
      p.uplift_multiplier DESC;
    """

    try:
        with _get_conn() as conn:
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                cur.execute(
                    sql_plan,
                    (as_of_date, sku_id, horizon_days, target_cover_months, target_cover_months),
                )
                plan = cur.fetchone()

                cur.execute(sql_events, (as_of_date, sku_id, horizon_days))
                events = cur.fetchall()

        if not plan:
            return func.HttpResponse(
                json.dumps({"error": "not_found", "sku_id": sku_id}),
                mimetype="application/json",
                status_code=404,
            )

        plan["matched_events"] = events
        return func.HttpResponse(
            json.dumps(plan, default=str),
            mimetype="application/json",
            status_code=200,
        )

    except Exception as e:
        logging.exception("seasonal_plan failed")
        return func.HttpResponse(
            json.dumps({"error": "server_error", "detail": str(e)}),
            mimetype="application/json",
            status_code=500,
        )

    
@app.route(route="pr/{pr_id}/edit", methods=["PATCH"])
def edit_pr(req: func.HttpRequest) -> func.HttpResponse:
    requester_key = os.environ.get("REQUESTER_KEY", "")
    provided_key = req.headers.get("x-requester-key", "")
    if requester_key and provided_key != requester_key:
        return func.HttpResponse(json.dumps({"error": "unauthorized"}), mimetype="application/json", status_code=401)

    pr_id = req.route_params.get("pr_id")
    try:
        pr_id = int(pr_id)
    except Exception:
        return func.HttpResponse("pr_id must be integer", status_code=400)

    try:
        body = req.get_json()
    except Exception:
        return func.HttpResponse("Invalid JSON body", status_code=400)

    recommended_qty = body.get("recommended_qty")
    reason = body.get("reason")

    if recommended_qty is None and reason is None:
        return func.HttpResponse("Nothing to update", status_code=400)

    # qty validation
    if recommended_qty is not None:
        try:
            recommended_qty = int(recommended_qty)
            if recommended_qty <= 0:
                return func.HttpResponse("recommended_qty must be > 0", status_code=400)
        except Exception:
            return func.HttpResponse("recommended_qty must be integer", status_code=400)

    # 只允许编辑 PENDING
    sql = """
    UPDATE purchase_requests
    SET
      recommended_qty = COALESCE(%s, recommended_qty),
      reason = COALESCE(%s, reason)
    WHERE pr_id = %s AND status = 'PENDING'
    RETURNING pr_id, created_at, sku_id, recommended_qty, reason, status, approver, decided_at, comment;
    """

    try:
        with _get_conn() as conn:
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                cur.execute(sql, (recommended_qty, reason, pr_id))
                row = cur.fetchone()
            conn.commit()

        if not row:
            return func.HttpResponse(
                json.dumps({"error": "not_found_or_not_pending", "pr_id": pr_id}),
                mimetype="application/json",
                status_code=404,
            )

        return func.HttpResponse(json.dumps(row, default=str), mimetype="application/json", status_code=200)

    except Exception as e:
        logging.exception("edit_pr failed")
        return func.HttpResponse(json.dumps({"error": "server_error", "detail": str(e)}), mimetype="application/json", status_code=500)
    
@app.route(route="pr/{pr_id}", methods=["DELETE"])
def delete_pr(req: func.HttpRequest) -> func.HttpResponse:
    requester_key = os.environ.get("REQUESTER_KEY", "")
    provided_key = req.headers.get("x-requester-key", "")
    if requester_key and provided_key != requester_key:
        return func.HttpResponse(json.dumps({"error": "unauthorized"}), mimetype="application/json", status_code=401)

    pr_id = req.route_params.get("pr_id")
    try:
        pr_id = int(pr_id)
    except Exception:
        return func.HttpResponse("pr_id must be integer", status_code=400)

    # 只允许删除 PENDING（避免删历史审批记录）
    sql = """
    DELETE FROM purchase_requests
    WHERE pr_id = %s AND status = 'PENDING'
    RETURNING pr_id;
    """

    try:
        with _get_conn() as conn:
            with conn.cursor() as cur:
                cur.execute(sql, (pr_id,))
                row = cur.fetchone()
            conn.commit()

        if not row:
            return func.HttpResponse(
                json.dumps({"error": "not_found_or_not_pending", "pr_id": pr_id}),
                mimetype="application/json",
                status_code=404,
            )

        return func.HttpResponse(json.dumps({"deleted": True, "pr_id": pr_id}), mimetype="application/json", status_code=200)

    except Exception as e:
        logging.exception("delete_pr failed")
        return func.HttpResponse(json.dumps({"error": "server_error", "detail": str(e)}), mimetype="application/json", status_code=500)


