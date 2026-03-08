--
-- PostgreSQL database dump
--

-- Dumped from database version 17.7
-- Dumped by pg_dump version 17.0

-- Started on 2026-03-08 20:13:26

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- TOC entry 5 (class 2615 OID 25148)
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

-- *not* creating schema, since initdb creates it


--
-- TOC entry 4177 (class 0 OID 0)
-- Dependencies: 5
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA public IS '';


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- TOC entry 221 (class 1259 OID 25187)
-- Name: inventory_snapshot; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inventory_snapshot (
    snapshot_date date NOT NULL,
    sku_id text NOT NULL,
    warehouse_code text NOT NULL,
    qty_on_hand integer,
    stock_status text NOT NULL
);


--
-- TOC entry 218 (class 1259 OID 25156)
-- Name: products; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.products (
    sku_id text NOT NULL,
    model text,
    category text,
    description text,
    supplier_id text,
    lifecycle_status text,
    carton_length_cm integer,
    carton_width_cm integer,
    carton_height_cm integer,
    carton_weight_kg numeric(8,2)
);


--
-- TOC entry 224 (class 1259 OID 25233)
-- Name: promotions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.promotions (
    event_name text,
    start_date date,
    end_date date,
    category_scope text,
    uplift_multiplier numeric(6,2)
);


--
-- TOC entry 222 (class 1259 OID 25204)
-- Name: purchase_orders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.purchase_orders (
    po_no text NOT NULL,
    po_part integer NOT NULL,
    issue_date date,
    eta_date date,
    supplier_id text,
    sku_id text NOT NULL,
    qty_ordered integer,
    qty_received integer,
    qty_in_transit integer,
    status text
);


--
-- TOC entry 226 (class 1259 OID 25239)
-- Name: purchase_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.purchase_requests (
    pr_id bigint NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    sku_id text,
    recommended_qty integer,
    reason text,
    status text DEFAULT 'PENDING'::text,
    approver text,
    decided_at timestamp with time zone,
    comment text
);


--
-- TOC entry 225 (class 1259 OID 25238)
-- Name: purchase_requests_pr_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.purchase_requests_pr_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 4178 (class 0 OID 0)
-- Dependencies: 225
-- Name: purchase_requests_pr_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.purchase_requests_pr_id_seq OWNED BY public.purchase_requests.pr_id;


--
-- TOC entry 220 (class 1259 OID 25175)
-- Name: sales_transactions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sales_transactions (
    sales_order_id text NOT NULL,
    date date,
    sku_id text,
    channel text,
    qty integer
);


--
-- TOC entry 223 (class 1259 OID 25221)
-- Name: service_tickets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.service_tickets (
    ticket_id text NOT NULL,
    sku_id text,
    issue_type text,
    severity text,
    date_opened date,
    date_closed date
);


--
-- TOC entry 217 (class 1259 OID 25149)
-- Name: suppliers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.suppliers (
    supplier_id text NOT NULL,
    supplier_name text,
    standard_lead_time_days integer,
    country text
);


--
-- TOC entry 219 (class 1259 OID 25168)
-- Name: warehouses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.warehouses (
    warehouse_code text NOT NULL,
    warehouse_type text,
    location text
);


--
-- TOC entry 227 (class 1259 OID 25258)
-- Name: vw_sku_metrics; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_sku_metrics AS
 WITH latest_snap AS (
         SELECT max(inventory_snapshot.snapshot_date) AS snapshot_date
           FROM public.inventory_snapshot
        ), stock AS (
         SELECT i_1.sku_id,
            sum(
                CASE
                    WHEN (w.warehouse_type = 'SELLABLE'::text) THEN i_1.qty_on_hand
                    ELSE 0
                END) AS sellable_on_hand,
            sum(
                CASE
                    WHEN (w.warehouse_type <> 'SELLABLE'::text) THEN i_1.qty_on_hand
                    ELSE 0
                END) AS excluded_on_hand
           FROM ((public.inventory_snapshot i_1
             JOIN public.warehouses w ON ((w.warehouse_code = i_1.warehouse_code)))
             JOIN latest_snap ls ON ((ls.snapshot_date = i_1.snapshot_date)))
          GROUP BY i_1.sku_id
        ), incoming AS (
         SELECT purchase_orders.sku_id,
            COALESCE(sum(purchase_orders.qty_in_transit), (0)::bigint) AS incoming_in_transit
           FROM public.purchase_orders
          WHERE (purchase_orders.status = 'IN_TRANSIT'::text)
          GROUP BY purchase_orders.sku_id
        ), monthly_sales AS (
         SELECT sales_transactions.sku_id,
            (date_trunc('month'::text, (sales_transactions.date)::timestamp with time zone))::date AS month,
            sum(sales_transactions.qty) AS qty
           FROM public.sales_transactions
          GROUP BY sales_transactions.sku_id, ((date_trunc('month'::text, (sales_transactions.date)::timestamp with time zone))::date)
        ), max_month AS (
         SELECT monthly_sales.sku_id,
            max(monthly_sales.month) AS max_month
           FROM monthly_sales
          GROUP BY monthly_sales.sku_id
        ), ams AS (
         SELECT m.sku_id,
            avg(
                CASE
                    WHEN (ms.month >= (m.max_month - '2 mons'::interval)) THEN ms.qty
                    ELSE NULL::bigint
                END) AS ams_3m,
            avg(
                CASE
                    WHEN (ms.month >= (m.max_month - '5 mons'::interval)) THEN ms.qty
                    ELSE NULL::bigint
                END) AS ams_6m
           FROM (max_month m
             JOIN monthly_sales ms ON ((ms.sku_id = m.sku_id)))
          GROUP BY m.sku_id
        ), sold_12m AS (
         SELECT sales_transactions.sku_id,
            sum(sales_transactions.qty) AS sold_qty_12m
           FROM public.sales_transactions
          WHERE (sales_transactions.date >= ( SELECT (max(sales_transactions_1.date) - '365 days'::interval)
                   FROM public.sales_transactions sales_transactions_1))
          GROUP BY sales_transactions.sku_id
        ), tickets_12m AS (
         SELECT service_tickets.sku_id,
            count(*) AS tickets_12m
           FROM public.service_tickets
          WHERE (service_tickets.date_opened >= ( SELECT (max(sales_transactions.date) - '365 days'::interval)
                   FROM public.sales_transactions))
          GROUP BY service_tickets.sku_id
        )
 SELECT p.sku_id,
    p.category,
    p.supplier_id,
    COALESCE(s.sellable_on_hand, (0)::bigint) AS sellable_on_hand,
    COALESCE(s.excluded_on_hand, (0)::bigint) AS excluded_on_hand,
    COALESCE(i.incoming_in_transit, (0)::bigint) AS incoming_in_transit,
    (COALESCE(s.sellable_on_hand, (0)::bigint) + COALESCE(i.incoming_in_transit, (0)::bigint)) AS total_stock,
    COALESCE(a.ams_3m, (0)::numeric) AS ams_3m,
    COALESCE(a.ams_6m, (0)::numeric) AS ams_6m,
    (((COALESCE(s.sellable_on_hand, (0)::bigint) + COALESCE(i.incoming_in_transit, (0)::bigint)))::numeric / NULLIF(a.ams_3m, (0)::numeric)) AS stock_lasting_3m,
    (((COALESCE(s.sellable_on_hand, (0)::bigint) + COALESCE(i.incoming_in_transit, (0)::bigint)))::numeric / NULLIF(a.ams_6m, (0)::numeric)) AS stock_lasting_6m,
    ((COALESCE(t.tickets_12m, (0)::bigint))::numeric / (NULLIF(COALESCE(sd.sold_qty_12m, (0)::bigint), 0))::numeric) AS failure_rate_12m
   FROM (((((public.products p
     LEFT JOIN stock s ON ((s.sku_id = p.sku_id)))
     LEFT JOIN incoming i ON ((i.sku_id = p.sku_id)))
     LEFT JOIN ams a ON ((a.sku_id = p.sku_id)))
     LEFT JOIN sold_12m sd ON ((sd.sku_id = p.sku_id)))
     LEFT JOIN tickets_12m t ON ((t.sku_id = p.sku_id)));


--
-- TOC entry 228 (class 1259 OID 25297)
-- Name: vw_supplier_reliability; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_supplier_reliability AS
 WITH base AS (
         SELECT purchase_orders.supplier_id,
            purchase_orders.issue_date,
            purchase_orders.eta_date,
            purchase_orders.qty_ordered,
            COALESCE(purchase_orders.qty_received, 0) AS qty_received,
            COALESCE(purchase_orders.qty_in_transit, 0) AS qty_in_transit,
            (purchase_orders.qty_ordered - COALESCE(purchase_orders.qty_received, 0)) AS backlog_units,
                CASE
                    WHEN ((purchase_orders.eta_date IS NOT NULL) AND (purchase_orders.eta_date < (CURRENT_DATE - '21 days'::interval)) AND (COALESCE(purchase_orders.qty_received, 0) < purchase_orders.qty_ordered)) THEN 1
                    ELSE 0
                END AS is_overdue,
            (purchase_orders.eta_date - purchase_orders.issue_date) AS eta_lead_days
           FROM public.purchase_orders
        )
 SELECT supplier_id,
    count(*) AS po_count,
    sum(
        CASE
            WHEN (backlog_units > 0) THEN 1
            ELSE 0
        END) AS open_po_count,
    sum(is_overdue) AS overdue_po_count,
    round(avg(is_overdue), 4) AS overdue_rate,
    sum(qty_ordered) AS total_ordered_units,
    sum(qty_received) AS total_received_units,
    sum(qty_in_transit) AS total_in_transit_units,
    round(LEAST((1)::numeric, ((sum((qty_received + qty_in_transit)))::numeric / (NULLIF(sum(qty_ordered), 0))::numeric)), 4) AS progress_rate,
    round(
        CASE
            WHEN (sum(qty_ordered) = 0) THEN (0)::numeric
            ELSE ((sum(qty_received))::numeric / (sum(qty_ordered))::numeric)
        END, 4) AS fill_rate,
    sum(backlog_units) AS backlog_units,
    round(avg(eta_lead_days), 2) AS avg_eta_lead_days,
    round(((100)::numeric * (((0.60 * LEAST((1)::numeric, ((sum((qty_received + qty_in_transit)))::numeric / (NULLIF(sum(qty_ordered), 0))::numeric))) + (0.20 *
        CASE
            WHEN (sum(qty_ordered) = 0) THEN (0)::numeric
            ELSE ((sum(qty_received))::numeric / (sum(qty_ordered))::numeric)
        END)) + (0.20 * ((1)::numeric - avg(is_overdue))))), 2) AS reliability_score
   FROM base
  GROUP BY supplier_id
  ORDER BY (round(((100)::numeric * (((0.60 * LEAST((1)::numeric, ((sum((qty_received + qty_in_transit)))::numeric / (NULLIF(sum(qty_ordered), 0))::numeric))) + (0.20 *
        CASE
            WHEN (sum(qty_ordered) = 0) THEN (0)::numeric
            ELSE ((sum(qty_received))::numeric / (sum(qty_ordered))::numeric)
        END)) + (0.20 * ((1)::numeric - avg(is_overdue))))), 2)) DESC;


--
-- TOC entry 3982 (class 2604 OID 25242)
-- Name: purchase_requests pr_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_requests ALTER COLUMN pr_id SET DEFAULT nextval('public.purchase_requests_pr_id_seq'::regclass);


--
-- TOC entry 4166 (class 0 OID 25187)
-- Dependencies: 221
-- Data for Name: inventory_snapshot; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.inventory_snapshot (snapshot_date, sku_id, warehouse_code, qty_on_hand, stock_status) FROM stdin;
2026-01-15	SKU0001	WH-MAIN	27	SELLABLE
2026-01-15	SKU0001	WH-EAST	1	SELLABLE
2026-01-15	SKU0001	WH-NORTH	14	SELLABLE
2026-01-15	SKU0001	WH-WEST	21	SELLABLE
2026-01-15	SKU0001	WH-SOUTH	7	SELLABLE
2026-01-15	SKU0001	BP-DMG	4	BAD_PACKAGING
2026-01-15	SKU0001	PRJ-RES	3	PROJECT_RESERVED
2026-01-15	SKU0002	WH-MAIN	21	SELLABLE
2026-01-15	SKU0002	WH-EAST	22	SELLABLE
2026-01-15	SKU0002	WH-NORTH	1	SELLABLE
2026-01-15	SKU0002	WH-WEST	2	SELLABLE
2026-01-15	SKU0002	WH-SOUTH	13	SELLABLE
2026-01-15	SKU0002	PRJ-RES	3	PROJECT_RESERVED
2026-01-15	SKU0003	WH-MAIN	16	SELLABLE
2026-01-15	SKU0003	WH-EAST	24	SELLABLE
2026-01-15	SKU0003	WH-NORTH	3	SELLABLE
2026-01-15	SKU0003	WH-WEST	9	SELLABLE
2026-01-15	SKU0003	WH-SOUTH	26	SELLABLE
2026-01-15	SKU0003	BP-DMG	3	BAD_PACKAGING
2026-01-15	SKU0003	PRJ-RES	6	PROJECT_RESERVED
2026-01-15	SKU0004	WH-MAIN	3	SELLABLE
2026-01-15	SKU0004	WH-EAST	2	SELLABLE
2026-01-15	SKU0004	WH-NORTH	3	SELLABLE
2026-01-15	SKU0004	WH-WEST	1	SELLABLE
2026-01-15	SKU0004	WH-SOUTH	1	SELLABLE
2026-01-15	SKU0005	WH-MAIN	14	SELLABLE
2026-01-15	SKU0005	WH-EAST	1	SELLABLE
2026-01-15	SKU0005	WH-NORTH	11	SELLABLE
2026-01-15	SKU0005	WH-WEST	11	SELLABLE
2026-01-15	SKU0005	WH-SOUTH	10	SELLABLE
2026-01-15	SKU0005	BP-DMG	3	BAD_PACKAGING
2026-01-15	SKU0006	WH-MAIN	5	SELLABLE
2026-01-15	SKU0006	WH-EAST	2	SELLABLE
2026-01-15	SKU0006	WH-NORTH	5	SELLABLE
2026-01-15	SKU0006	WH-WEST	7	SELLABLE
2026-01-15	SKU0006	WH-SOUTH	5	SELLABLE
2026-01-15	SKU0006	PRJ-RES	4	PROJECT_RESERVED
2026-01-15	SKU0007	WH-MAIN	4	SELLABLE
2026-01-15	SKU0007	WH-EAST	2	SELLABLE
2026-01-15	SKU0007	WH-NORTH	1	SELLABLE
2026-01-15	SKU0007	WH-WEST	1	SELLABLE
2026-01-15	SKU0007	WH-SOUTH	2	SELLABLE
2026-01-15	SKU0007	BP-DMG	1	BAD_PACKAGING
2026-01-15	SKU0007	PRJ-RES	2	PROJECT_RESERVED
2026-01-15	SKU0008	WH-MAIN	6	SELLABLE
2026-01-15	SKU0008	WH-EAST	5	SELLABLE
2026-01-15	SKU0008	WH-NORTH	3	SELLABLE
2026-01-15	SKU0008	WH-WEST	11	SELLABLE
2026-01-15	SKU0008	WH-SOUTH	10	SELLABLE
2026-01-15	SKU0008	BP-DMG	2	BAD_PACKAGING
2026-01-15	SKU0008	PRJ-RES	6	PROJECT_RESERVED
2026-01-15	SKU0009	WH-MAIN	4	SELLABLE
2026-01-15	SKU0009	WH-EAST	12	SELLABLE
2026-01-15	SKU0009	WH-NORTH	11	SELLABLE
2026-01-15	SKU0009	WH-WEST	7	SELLABLE
2026-01-15	SKU0009	WH-SOUTH	3	SELLABLE
2026-01-15	SKU0009	BP-DMG	2	BAD_PACKAGING
2026-01-15	SKU0009	PRJ-RES	5	PROJECT_RESERVED
2026-01-15	SKU0010	WH-MAIN	17	SELLABLE
2026-01-15	SKU0010	WH-EAST	11	SELLABLE
2026-01-15	SKU0010	WH-NORTH	0	SELLABLE
2026-01-15	SKU0010	WH-WEST	6	SELLABLE
2026-01-15	SKU0010	WH-SOUTH	15	SELLABLE
2026-01-15	SKU0010	BP-DMG	4	BAD_PACKAGING
2026-01-15	SKU0011	WH-MAIN	16	SELLABLE
2026-01-15	SKU0011	WH-EAST	3	SELLABLE
2026-01-15	SKU0011	WH-NORTH	5	SELLABLE
2026-01-15	SKU0011	WH-WEST	12	SELLABLE
2026-01-15	SKU0011	WH-SOUTH	6	SELLABLE
2026-01-15	SKU0011	BP-DMG	1	BAD_PACKAGING
2026-01-15	SKU0011	PRJ-RES	3	PROJECT_RESERVED
2026-01-15	SKU0012	WH-MAIN	4	SELLABLE
2026-01-15	SKU0012	WH-EAST	0	SELLABLE
2026-01-15	SKU0012	WH-NORTH	4	SELLABLE
2026-01-15	SKU0012	WH-WEST	6	SELLABLE
2026-01-15	SKU0012	WH-SOUTH	6	SELLABLE
2026-01-15	SKU0012	PRJ-RES	4	PROJECT_RESERVED
2026-01-15	SKU0013	WH-MAIN	29	SELLABLE
2026-01-15	SKU0013	WH-EAST	2	SELLABLE
2026-01-15	SKU0013	WH-NORTH	21	SELLABLE
2026-01-15	SKU0013	WH-WEST	14	SELLABLE
2026-01-15	SKU0013	WH-SOUTH	23	SELLABLE
2026-01-15	SKU0013	BP-DMG	1	BAD_PACKAGING
2026-01-15	SKU0014	WH-MAIN	7	SELLABLE
2026-01-15	SKU0014	WH-EAST	4	SELLABLE
2026-01-15	SKU0014	WH-NORTH	2	SELLABLE
2026-01-15	SKU0014	WH-WEST	3	SELLABLE
2026-01-15	SKU0014	WH-SOUTH	1	SELLABLE
2026-01-15	SKU0015	WH-MAIN	4	SELLABLE
2026-01-15	SKU0015	WH-EAST	3	SELLABLE
2026-01-15	SKU0015	WH-NORTH	2	SELLABLE
2026-01-15	SKU0015	WH-WEST	1	SELLABLE
2026-01-15	SKU0015	WH-SOUTH	0	SELLABLE
2026-01-15	SKU0015	PRJ-RES	7	PROJECT_RESERVED
2026-01-15	SKU0016	WH-MAIN	9	SELLABLE
2026-01-15	SKU0016	WH-EAST	4	SELLABLE
2026-01-15	SKU0016	WH-NORTH	1	SELLABLE
2026-01-15	SKU0016	WH-WEST	7	SELLABLE
2026-01-15	SKU0016	WH-SOUTH	5	SELLABLE
2026-01-15	SKU0017	WH-MAIN	4	SELLABLE
2026-01-15	SKU0017	WH-EAST	34	SELLABLE
2026-01-15	SKU0017	WH-NORTH	0	SELLABLE
2026-01-15	SKU0017	WH-WEST	11	SELLABLE
2026-01-15	SKU0017	WH-SOUTH	8	SELLABLE
2026-01-15	SKU0017	PRJ-RES	8	PROJECT_RESERVED
2026-01-15	SKU0018	WH-MAIN	5	SELLABLE
2026-01-15	SKU0018	WH-EAST	3	SELLABLE
2026-01-15	SKU0018	WH-NORTH	4	SELLABLE
2026-01-15	SKU0018	WH-WEST	2	SELLABLE
2026-01-15	SKU0018	WH-SOUTH	3	SELLABLE
2026-01-15	SKU0018	PRJ-RES	3	PROJECT_RESERVED
2026-01-15	SKU0019	WH-MAIN	4	SELLABLE
2026-01-15	SKU0019	WH-EAST	2	SELLABLE
2026-01-15	SKU0019	WH-NORTH	2	SELLABLE
2026-01-15	SKU0019	WH-WEST	2	SELLABLE
2026-01-15	SKU0019	WH-SOUTH	0	SELLABLE
2026-01-15	SKU0019	PRJ-RES	3	PROJECT_RESERVED
2026-01-15	SKU0020	WH-MAIN	10	SELLABLE
2026-01-15	SKU0020	WH-EAST	2	SELLABLE
2026-01-15	SKU0020	WH-NORTH	0	SELLABLE
2026-01-15	SKU0020	WH-WEST	5	SELLABLE
2026-01-15	SKU0020	WH-SOUTH	1	SELLABLE
2026-01-15	SKU0020	PRJ-RES	8	PROJECT_RESERVED
2026-01-15	SKU0021	WH-MAIN	5	SELLABLE
2026-01-15	SKU0021	WH-EAST	2	SELLABLE
2026-01-15	SKU0021	WH-NORTH	3	SELLABLE
2026-01-15	SKU0021	WH-WEST	1	SELLABLE
2026-01-15	SKU0021	WH-SOUTH	3	SELLABLE
2026-01-15	SKU0021	BP-DMG	1	BAD_PACKAGING
2026-01-15	SKU0021	PRJ-RES	2	PROJECT_RESERVED
2026-01-15	SKU0022	WH-MAIN	17	SELLABLE
2026-01-15	SKU0022	WH-EAST	26	SELLABLE
2026-01-15	SKU0022	WH-NORTH	23	SELLABLE
2026-01-15	SKU0022	WH-WEST	16	SELLABLE
2026-01-15	SKU0022	WH-SOUTH	1	SELLABLE
2026-01-15	SKU0022	BP-DMG	2	BAD_PACKAGING
2026-01-15	SKU0022	PRJ-RES	4	PROJECT_RESERVED
2026-01-15	SKU0023	WH-MAIN	8	SELLABLE
2026-01-15	SKU0023	WH-EAST	0	SELLABLE
2026-01-15	SKU0023	WH-NORTH	9	SELLABLE
2026-01-15	SKU0023	WH-WEST	9	SELLABLE
2026-01-15	SKU0023	WH-SOUTH	1	SELLABLE
2026-01-15	SKU0023	PRJ-RES	1	PROJECT_RESERVED
2026-01-15	SKU0024	WH-MAIN	44	SELLABLE
2026-01-15	SKU0024	WH-EAST	11	SELLABLE
2026-01-15	SKU0024	WH-NORTH	0	SELLABLE
2026-01-15	SKU0024	WH-WEST	9	SELLABLE
2026-01-15	SKU0024	WH-SOUTH	42	SELLABLE
2026-01-15	SKU0024	BP-DMG	5	BAD_PACKAGING
2026-01-15	SKU0024	PRJ-RES	4	PROJECT_RESERVED
2026-01-15	SKU0025	WH-MAIN	23	SELLABLE
2026-01-15	SKU0025	WH-EAST	0	SELLABLE
2026-01-15	SKU0025	WH-NORTH	0	SELLABLE
2026-01-15	SKU0025	WH-WEST	26	SELLABLE
2026-01-15	SKU0025	WH-SOUTH	14	SELLABLE
2026-01-15	SKU0025	BP-DMG	3	BAD_PACKAGING
2026-01-15	SKU0025	PRJ-RES	1	PROJECT_RESERVED
2026-01-15	SKU0026	WH-MAIN	17	SELLABLE
2026-01-15	SKU0026	WH-EAST	8	SELLABLE
2026-01-15	SKU0026	WH-NORTH	6	SELLABLE
2026-01-15	SKU0026	WH-WEST	11	SELLABLE
2026-01-15	SKU0026	WH-SOUTH	0	SELLABLE
2026-01-15	SKU0026	PRJ-RES	2	PROJECT_RESERVED
2026-01-15	SKU0027	WH-MAIN	6	SELLABLE
2026-01-15	SKU0027	WH-EAST	1	SELLABLE
2026-01-15	SKU0027	WH-NORTH	7	SELLABLE
2026-01-15	SKU0027	WH-WEST	13	SELLABLE
2026-01-15	SKU0027	WH-SOUTH	9	SELLABLE
2026-01-15	SKU0028	WH-MAIN	16	SELLABLE
2026-01-15	SKU0028	WH-EAST	15	SELLABLE
2026-01-15	SKU0028	WH-NORTH	4	SELLABLE
2026-01-15	SKU0028	WH-WEST	21	SELLABLE
2026-01-15	SKU0028	WH-SOUTH	2	SELLABLE
2026-01-15	SKU0028	PRJ-RES	2	PROJECT_RESERVED
2026-01-15	SKU0029	WH-MAIN	15	SELLABLE
2026-01-15	SKU0029	WH-EAST	8	SELLABLE
2026-01-15	SKU0029	WH-NORTH	3	SELLABLE
2026-01-15	SKU0029	WH-WEST	16	SELLABLE
2026-01-15	SKU0029	WH-SOUTH	16	SELLABLE
2026-01-15	SKU0029	PRJ-RES	6	PROJECT_RESERVED
2026-01-15	SKU0030	WH-MAIN	11	SELLABLE
2026-01-15	SKU0030	WH-EAST	3	SELLABLE
2026-01-15	SKU0030	WH-NORTH	10	SELLABLE
2026-01-15	SKU0030	WH-WEST	5	SELLABLE
2026-01-15	SKU0030	WH-SOUTH	4	SELLABLE
2026-01-15	SKU0030	BP-DMG	2	BAD_PACKAGING
2026-01-15	SKU0031	WH-MAIN	12	SELLABLE
2026-01-15	SKU0031	WH-EAST	6	SELLABLE
2026-01-15	SKU0031	BP-DMG	1	BAD_PACKAGING
2026-01-15	SKU0031	PRJ-RES	1	PROJECT_RESERVED
2026-01-15	SKU0032	WH-MAIN	50	SELLABLE
2026-01-15	SKU0032	WH-NORTH	20	SELLABLE
2026-01-15	SKU0032	WH-SOUTH	15	SELLABLE
2026-01-15	SKU0032	BP-DMG	4	BAD_PACKAGING
2026-01-15	SKU0032	PRJ-RES	3	PROJECT_RESERVED
2026-01-15	SKU0033	WH-MAIN	20	SELLABLE
2026-01-15	SKU0033	WH-EAST	15	SELLABLE
2026-01-15	SKU0033	WH-WEST	20	SELLABLE
2026-01-15	SKU0033	BP-DMG	2	BAD_PACKAGING
2026-01-15	SKU0033	PRJ-RES	2	PROJECT_RESERVED
2026-01-15	SKU0034	WH-MAIN	7	SELLABLE
2026-01-15	SKU0034	WH-EAST	3	SELLABLE
2026-01-15	SKU0034	WH-SOUTH	2	SELLABLE
2026-01-15	SKU0034	BP-DMG	1	BAD_PACKAGING
2026-01-15	SKU0035	WH-MAIN	18	SELLABLE
2026-01-15	SKU0035	WH-NORTH	10	SELLABLE
2026-01-15	SKU0035	WH-WEST	12	SELLABLE
2026-01-15	SKU0035	PRJ-RES	3	PROJECT_RESERVED
\.


--
-- TOC entry 4163 (class 0 OID 25156)
-- Dependencies: 218
-- Data for Name: products; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.products (sku_id, model, category, description, supplier_id, lifecycle_status, carton_length_cm, carton_width_cm, carton_height_cm, carton_weight_kg) FROM stdin;
SKU0001	WA-806	Water Heater	Water Heater model WA-806	S004	Active	25	42	36	8.40
SKU0002	WA-678	Water Heater	Water Heater model WA-678	S003	Active	57	40	30	5.35
SKU0003	IN-157	Induction Cooker	Induction Cooker model IN-157	S007	Active	57	27	54	3.71
SKU0004	KE-972	Kettle	Kettle model KE-972	S004	Phase-out	60	54	28	4.63
SKU0005	BL-139	Blender	Blender model BL-139	S004	Active	26	61	53	8.73
SKU0006	AI-392	Air Fryer	Air Fryer model AI-392	S007	Active	36	55	28	1.87
SKU0007	MI-527	Microwave	Microwave model MI-527	S003	Active	30	62	39	7.63
SKU0008	MI-729	Microwave	Microwave model MI-729	S001	Phase-out	34	39	56	3.98
SKU0009	IN-359	Induction Cooker	Induction Cooker model IN-359	S002	Active	50	57	28	0.86
SKU0010	WA-807	Water Heater	Water Heater model WA-807	S006	Phase-out	49	32	55	4.56
SKU0011	BL-611	Blender	Blender model BL-611	S001	Active	26	39	50	4.66
SKU0012	WA-608	Water Heater	Water Heater model WA-608	S001	Active	54	45	44	5.39
SKU0013	WA-373	Water Heater	Water Heater model WA-373	S005	Active	21	64	29	4.15
SKU0014	IN-867	Induction Cooker	Induction Cooker model IN-867	S001	Active	30	58	32	3.21
SKU0015	BL-695	Blender	Blender model BL-695	S001	Phase-out	45	64	49	4.13
SKU0016	AI-831	Air Fryer	Air Fryer model AI-831	S003	Active	27	24	24	6.72
SKU0017	MI-515	Microwave	Microwave model MI-515	S006	Active	27	62	26	6.51
SKU0018	BL-501	Blender	Blender model BL-501	S002	Active	37	50	48	3.77
SKU0019	IN-178	Induction Cooker	Induction Cooker model IN-178	S003	Obsolete	25	36	60	6.54
SKU0020	BL-339	Blender	Blender model BL-339	S006	Phase-out	63	31	52	4.48
SKU0021	WA-344	Water Heater	Water Heater model WA-344	S001	Obsolete	24	25	40	2.46
SKU0022	WA-375	Water Heater	Water Heater model WA-375	S006	Active	46	40	58	7.02
SKU0023	BL-746	Blender	Blender model BL-746	S005	Active	39	26	46	6.13
SKU0024	MI-175	Microwave	Microwave model MI-175	S006	Active	38	28	42	3.50
SKU0025	MI-229	Microwave	Microwave model MI-229	S005	Active	24	55	27	8.39
SKU0026	IN-622	Induction Cooker	Induction Cooker model IN-622	S004	Active	35	33	21	8.66
SKU0027	AI-533	Air Fryer	Air Fryer model AI-533	S004	Active	55	32	41	4.82
SKU0028	BL-943	Blender	Blender model BL-943	S002	Active	45	56	32	3.52
SKU0029	BL-568	Blender	Blender model BL-568	S006	Active	39	36	57	8.15
SKU0030	BL-226	Blender	Blender model BL-226	S003	Active	44	49	50	3.11
SKU0031	MI-901	Microwave	Microwave model MI-901	S007	Active	32	59	38	8.25
SKU0032	AI-914	Air Fryer	Air Fryer model AI-914	S006	Obsolete	38	46	31	6.40
SKU0033	WA-932	Water Heater	Water Heater model WA-932	S002	Active	48	34	54	5.90
SKU0034	BL-884	Blender	Blender model BL-884	S001	Active	29	44	48	4.30
SKU0035	IN-905	Induction Cooker	Induction Cooker model IN-905	S005	Active	36	57	27	4.05
\.


--
-- TOC entry 4169 (class 0 OID 25233)
-- Dependencies: 224
-- Data for Name: promotions; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.promotions (event_name, start_date, end_date, category_scope, uplift_multiplier) FROM stdin;
CNY Promo	2025-01-10	2025-02-20	ALL	1.25
Ramadan Promo	2025-03-01	2025-04-10	ALL	1.10
Mid-Year Sale	2025-06-01	2025-06-30	ALL	1.08
11.11 Sale	2025-11-01	2025-11-15	ALL	1.20
Year End	2025-12-01	2025-12-31	ALL	1.15
CNY 2026 - All	2026-02-03	2026-02-18	ALL	1.15
CNY 2026 - Blender	2026-02-03	2026-02-18	Blender	1.28
CNY 2026 - Induction Cooker	2026-02-03	2026-02-18	Induction Cooker	1.20
Raya 2026 - All	2026-03-01	2026-03-27	ALL	1.10
Raya 2026 - Air Fryer	2026-03-01	2026-03-27	Air Fryer	1.30
Raya 2026 - Microwave	2026-03-01	2026-03-27	Microwave	1.18
Raya 2026 - Blender	2026-03-01	2026-03-27	Blender	1.22
Haji 2026 - All	2026-05-18	2026-05-31	ALL	1.07
Haji 2026 - Water Heater	2026-05-18	2026-05-31	Water Heater	1.12
Haji 2026 - Microwave	2026-05-18	2026-05-31	Microwave	1.10
Merdeka-Malaysia Day 2026 - All	2026-08-24	2026-09-16	ALL	1.10
Merdeka-Malaysia Day 2026 - Water Heater	2026-08-24	2026-09-16	Water Heater	1.15
Merdeka-Malaysia Day 2026 - Air Fryer	2026-08-24	2026-09-16	Air Fryer	1.12
11.11 2026 - All	2026-11-01	2026-11-15	ALL	1.20
11.11 2026 - Blender	2026-11-01	2026-11-15	Blender	1.26
11.11 2026 - Microwave	2026-11-01	2026-11-15	Microwave	1.24
11.11 2026 - Air Fryer	2026-11-01	2026-11-15	Air Fryer	1.22
Year End 2026 - All	2026-12-01	2026-12-31	ALL	1.15
Year End 2026 - Microwave	2026-12-01	2026-12-31	Microwave	1.22
Year End 2026 - Blender	2026-12-01	2026-12-31	Blender	1.18
CNY 2027 - All	2027-01-24	2027-02-07	ALL	1.15
CNY 2027 - Blender	2027-01-24	2027-02-07	Blender	1.28
CNY 2027 - Induction Cooker	2027-01-24	2027-02-07	Induction Cooker	1.20
Raya 2027 - All	2027-02-20	2027-03-17	ALL	1.10
Raya 2027 - Air Fryer	2027-02-20	2027-03-17	Air Fryer	1.30
Raya 2027 - Microwave	2027-02-20	2027-03-17	Microwave	1.18
Raya 2027 - Blender	2027-02-20	2027-03-17	Blender	1.22
Haji 2027 - All	2027-05-08	2027-05-21	ALL	1.07
Haji 2027 - Water Heater	2027-05-08	2027-05-21	Water Heater	1.12
Haji 2027 - Microwave	2027-05-08	2027-05-21	Microwave	1.10
Merdeka-Malaysia Day 2027 - All	2027-08-24	2027-09-16	ALL	1.10
Merdeka-Malaysia Day 2027 - Water Heater	2027-08-24	2027-09-16	Water Heater	1.15
Merdeka-Malaysia Day 2027 - Air Fryer	2027-08-24	2027-09-16	Air Fryer	1.12
11.11 2027 - All	2027-11-01	2027-11-15	ALL	1.20
11.11 2027 - Blender	2027-11-01	2027-11-15	Blender	1.26
11.11 2027 - Microwave	2027-11-01	2027-11-15	Microwave	1.24
11.11 2027 - Air Fryer	2027-11-01	2027-11-15	Air Fryer	1.22
Year End 2027 - All	2027-12-01	2027-12-31	ALL	1.15
Year End 2027 - Microwave	2027-12-01	2027-12-31	Microwave	1.22
Year End 2027 - Blender	2027-12-01	2027-12-31	Blender	1.18
CNY 2028 - All	2028-01-12	2028-01-27	ALL	1.15
CNY 2028 - Blender	2028-01-12	2028-01-27	Blender	1.28
CNY 2028 - Induction Cooker	2028-01-12	2028-01-27	Induction Cooker	1.20
Raya 2028 - All	2028-02-10	2028-03-03	ALL	1.10
Raya 2028 - Air Fryer	2028-02-10	2028-03-03	Air Fryer	1.30
Raya 2028 - Microwave	2028-02-10	2028-03-03	Microwave	1.18
Raya 2028 - Blender	2028-02-10	2028-03-03	Blender	1.22
Haji 2028 - All	2028-04-26	2028-05-09	ALL	1.07
Haji 2028 - Water Heater	2028-04-26	2028-05-09	Water Heater	1.12
Haji 2028 - Microwave	2028-04-26	2028-05-09	Microwave	1.10
Merdeka-Malaysia Day 2028 - All	2028-08-24	2028-09-16	ALL	1.10
Merdeka-Malaysia Day 2028 - Water Heater	2028-08-24	2028-09-16	Water Heater	1.15
Merdeka-Malaysia Day 2028 - Air Fryer	2028-08-24	2028-09-16	Air Fryer	1.12
11.11 2028 - All	2028-11-01	2028-11-15	ALL	1.20
11.11 2028 - Blender	2028-11-01	2028-11-15	Blender	1.26
11.11 2028 - Microwave	2028-11-01	2028-11-15	Microwave	1.24
11.11 2028 - Air Fryer	2028-11-01	2028-11-15	Air Fryer	1.22
Year End 2028 - All	2028-12-01	2028-12-31	ALL	1.15
Year End 2028 - Microwave	2028-12-01	2028-12-31	Microwave	1.22
Year End 2028 - Blender	2028-12-01	2028-12-31	Blender	1.18
\.


--
-- TOC entry 4167 (class 0 OID 25204)
-- Dependencies: 222
-- Data for Name: purchase_orders; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.purchase_orders (po_no, po_part, issue_date, eta_date, supplier_id, sku_id, qty_ordered, qty_received, qty_in_transit, status) FROM stdin;
PO000001	1	2025-12-03	2026-01-17	S004	SKU0004	54	7	47	IN_TRANSIT
PO000002	1	2025-12-27	2026-02-15	S004	SKU0005	45	1	44	IN_TRANSIT
PO000002	2	2025-12-27	2026-02-15	S004	SKU0005	51	15	36	IN_TRANSIT
PO000003	1	2025-12-18	2026-01-21	S007	SKU0006	24	1	23	IN_TRANSIT
PO000003	2	2025-12-18	2026-01-21	S007	SKU0006	26	3	23	IN_TRANSIT
PO000003	3	2025-12-18	2026-01-21	S007	SKU0006	33	6	27	IN_TRANSIT
PO000004	1	2025-12-18	2026-01-31	S003	SKU0007	22	6	16	IN_TRANSIT
PO000004	2	2025-12-18	2026-01-31	S003	SKU0007	21	3	18	IN_TRANSIT
PO000004	3	2025-12-18	2026-01-31	S003	SKU0007	18	0	18	IN_TRANSIT
PO000005	1	2025-12-24	2026-01-26	S001	SKU0008	10	3	7	IN_TRANSIT
PO000005	2	2025-12-24	2026-01-26	S001	SKU0008	8	1	7	IN_TRANSIT
PO000005	3	2025-12-24	2026-01-26	S001	SKU0008	7	2	5	IN_TRANSIT
PO000006	1	2025-12-21	2026-02-28	S006	SKU0010	20	4	16	IN_TRANSIT
PO000006	2	2025-12-21	2026-02-28	S006	SKU0010	15	3	12	IN_TRANSIT
PO000006	3	2025-12-21	2026-02-28	S006	SKU0010	14	2	12	IN_TRANSIT
PO000007	1	2025-12-14	2026-01-23	S001	SKU0012	84	22	62	IN_TRANSIT
PO000008	1	2025-12-06	2026-01-31	S003	SKU0016	24	3	21	IN_TRANSIT
PO000008	2	2025-12-06	2026-01-31	S003	SKU0016	31	8	23	IN_TRANSIT
PO000008	3	2025-12-06	2026-01-31	S003	SKU0016	24	4	20	IN_TRANSIT
PO000009	1	2025-12-26	2026-02-21	S006	SKU0017	20	4	16	IN_TRANSIT
PO000010	1	2025-12-14	2026-02-14	S002	SKU0018	15	4	11	IN_TRANSIT
PO000010	2	2025-12-14	2026-02-14	S002	SKU0018	18	4	14	IN_TRANSIT
PO000010	3	2025-12-14	2026-02-14	S002	SKU0018	22	2	20	IN_TRANSIT
PO000011	1	2025-12-18	2026-01-27	S003	SKU0019	36	11	25	IN_TRANSIT
PO000011	2	2025-12-18	2026-01-27	S003	SKU0019	40	10	30	IN_TRANSIT
PO000012	1	2025-12-18	2026-02-12	S006	SKU0020	24	3	21	IN_TRANSIT
PO000012	2	2025-12-18	2026-02-12	S006	SKU0020	17	4	13	IN_TRANSIT
PO000013	1	2025-12-09	2026-01-14	S001	SKU0021	179	42	137	IN_TRANSIT
PO000014	1	2025-12-20	2026-02-15	S006	SKU0024	54	1	53	IN_TRANSIT
PO000015	1	2025-12-16	2026-02-19	S002	SKU0028	20	1	19	IN_TRANSIT
PO000016	1	2025-12-01	2026-01-29	S006	SKU0029	109	18	91	IN_TRANSIT
PO900031	1	2025-12-22	2026-01-30	S007	SKU0031	10	0	10	IN_TRANSIT
PO900034	1	2025-12-19	2026-02-01	S001	SKU0034	8	0	8	IN_TRANSIT
PO900035	1	2025-12-30	2026-02-20	S005	SKU0035	5	0	5	IN_TRANSIT
\.


--
-- TOC entry 4171 (class 0 OID 25239)
-- Dependencies: 226
-- Data for Name: purchase_requests; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.purchase_requests (pr_id, created_at, sku_id, recommended_qty, reason, status, approver, decided_at, comment) FROM stdin;
1	2026-03-08 11:47:41.071649+00	SKU0031	89	• Demand is increasing due to Raya 2026 campaign for Microwaves, creating short-term surge risk.\n• Current coverage is below target and may lead to stockout during peak selling period.\n• We recommend ordering 89 units now to secure ~3 months of coverage and place early due to supplier performance risk.\n• Evidence: Seasonal uplift 1.18 (Raya 2026); Supplier reliability score 62.15 with 100% overdue rate.	APPROVED	manager	2026-03-08 11:54:22.223134+00	
\.


--
-- TOC entry 4165 (class 0 OID 25175)
-- Dependencies: 220
-- Data for Name: sales_transactions; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sales_transactions (sales_order_id, date, sku_id, channel, qty) FROM stdin;
SO0000001	2024-01-01	SKU0025	TikTok	4
SO0000002	2024-01-01	SKU0027	Shopee	1
SO0000003	2024-01-01	SKU0002	Shopee	2
SO0000004	2024-01-01	SKU0001	TikTok	3
SO0000005	2024-01-01	SKU0009	Shopee	2
SO0000006	2024-01-01	SKU0016	E-Store	2
SO0000007	2024-01-01	SKU0024	Shopee	3
SO0000008	2024-01-01	SKU0015	Project	4
SO0000009	2024-01-01	SKU0028	Shopee	3
SO0000010	2024-01-02	SKU0004	TikTok	1
SO0000011	2024-01-02	SKU0018	E-Store	1
SO0000012	2024-01-02	SKU0013	Lazada	3
SO0000013	2024-01-02	SKU0022	TikTok	1
SO0000014	2024-01-02	SKU0030	Shopee	1
SO0000015	2024-01-02	SKU0027	Shopee	2
SO0000016	2024-01-02	SKU0028	Lazada	2
SO0000017	2024-01-02	SKU0011	Shopee	2
SO0000018	2024-01-03	SKU0015	TikTok	6
SO0000019	2024-01-03	SKU0025	TikTok	6
SO0000020	2024-01-03	SKU0003	Lazada	3
SO0000021	2024-01-03	SKU0010	Project	1
SO0000022	2024-01-03	SKU0030	Lazada	3
SO0000023	2024-01-04	SKU0029	TikTok	3
SO0000024	2024-01-04	SKU0013	E-Store	3
SO0000025	2024-01-04	SKU0017	Shopee	7
SO0000026	2024-01-04	SKU0016	Shopee	2
SO0000027	2024-01-04	SKU0023	TikTok	5
SO0000028	2024-01-04	SKU0006	Project	1
SO0000029	2024-01-04	SKU0028	Lazada	5
SO0000030	2024-01-05	SKU0016	E-Store	2
SO0000031	2024-01-05	SKU0024	Shopee	5
SO0000032	2024-01-05	SKU0023	Shopee	1
SO0000033	2024-01-05	SKU0025	E-Store	4
SO0000034	2024-01-05	SKU0013	TikTok	5
SO0000035	2024-01-05	SKU0026	E-Store	3
SO0000036	2024-01-05	SKU0003	Project	1
SO0000037	2024-01-06	SKU0016	Lazada	5
SO0000038	2024-01-06	SKU0007	E-Store	1
SO0000039	2024-01-06	SKU0023	Lazada	2
SO0000040	2024-01-06	SKU0001	Shopee	3
SO0000041	2024-01-06	SKU0002	Lazada	3
SO0000042	2024-01-06	SKU0028	E-Store	5
SO0000043	2024-01-06	SKU0026	E-Store	3
SO0000044	2024-01-06	SKU0005	TikTok	3
SO0000045	2024-01-07	SKU0012	Lazada	1
SO0000046	2024-01-07	SKU0003	Project	5
SO0000047	2024-01-07	SKU0006	Shopee	1
SO0000048	2024-01-07	SKU0017	E-Store	8
SO0000049	2024-01-07	SKU0015	TikTok	1
SO0000050	2024-01-07	SKU0022	Lazada	2
SO0000051	2024-01-07	SKU0011	E-Store	3
SO0000052	2024-01-07	SKU0029	Shopee	2
SO0000053	2024-01-07	SKU0030	Project	4
SO0000054	2024-01-07	SKU0008	Lazada	2
SO0000055	2024-01-08	SKU0017	TikTok	3
SO0000056	2024-01-08	SKU0025	Lazada	2
SO0000057	2024-01-08	SKU0022	Lazada	4
SO0000058	2024-01-08	SKU0010	Lazada	5
SO0000059	2024-01-08	SKU0030	Shopee	2
SO0000060	2024-01-08	SKU0011	Shopee	7
SO0000061	2024-01-08	SKU0024	TikTok	3
SO0000062	2024-01-08	SKU0029	E-Store	2
SO0000063	2024-01-08	SKU0027	Shopee	1
SO0000064	2024-01-09	SKU0017	Shopee	6
SO0000065	2024-01-09	SKU0024	TikTok	7
SO0000066	2024-01-09	SKU0014	E-Store	3
SO0000067	2024-01-09	SKU0020	Shopee	2
SO0000068	2024-01-09	SKU0028	Lazada	3
SO0000069	2024-01-10	SKU0022	Shopee	1
SO0000070	2024-01-10	SKU0025	Shopee	6
SO0000071	2024-01-10	SKU0020	E-Store	1
SO0000072	2024-01-10	SKU0024	E-Store	2
SO0000073	2024-01-10	SKU0001	Shopee	3
SO0000074	2024-01-10	SKU0016	E-Store	3
SO0000075	2024-01-10	SKU0018	Lazada	1
SO0000076	2024-01-10	SKU0013	Lazada	6
SO0000077	2024-01-11	SKU0025	Shopee	3
SO0000078	2024-01-11	SKU0006	Shopee	2
SO0000079	2024-01-11	SKU0010	Shopee	5
SO0000080	2024-01-11	SKU0027	TikTok	3
SO0000081	2024-01-11	SKU0009	TikTok	1
SO0000082	2024-01-12	SKU0002	Project	1
SO0000083	2024-01-12	SKU0015	Shopee	1
SO0000084	2024-01-12	SKU0028	Shopee	2
SO0000085	2024-01-13	SKU0024	Lazada	3
SO0000086	2024-01-13	SKU0013	TikTok	3
SO0000087	2024-01-13	SKU0001	Lazada	2
SO0000088	2024-01-13	SKU0027	Shopee	1
SO0000089	2024-01-14	SKU0009	Shopee	3
SO0000090	2024-01-14	SKU0018	E-Store	1
SO0000091	2024-01-14	SKU0001	Shopee	3
SO0000092	2024-01-14	SKU0015	TikTok	1
SO0000093	2024-01-14	SKU0023	TikTok	1
SO0000094	2024-01-14	SKU0026	TikTok	5
SO0000095	2024-01-15	SKU0026	TikTok	3
SO0000096	2024-01-15	SKU0027	E-Store	1
SO0000097	2024-01-15	SKU0002	Shopee	3
SO0000098	2024-01-15	SKU0020	Shopee	1
SO0000099	2024-01-15	SKU0001	Project	6
SO0000100	2024-01-15	SKU0008	TikTok	1
SO0000101	2024-01-15	SKU0013	Lazada	5
SO0000102	2024-01-15	SKU0015	Shopee	2
SO0000103	2024-01-16	SKU0003	Project	1
SO0000104	2024-01-16	SKU0013	Project	2
SO0000105	2024-01-16	SKU0019	Lazada	1
SO0000106	2024-01-16	SKU0009	Shopee	2
SO0000107	2024-01-16	SKU0021	Lazada	2
SO0000108	2024-01-16	SKU0025	Project	2
SO0000109	2024-01-16	SKU0017	Project	3
SO0000110	2024-01-16	SKU0014	Lazada	2
SO0000111	2024-01-16	SKU0015	Lazada	1
SO0000112	2024-01-16	SKU0022	Lazada	4
SO0000113	2024-01-16	SKU0028	TikTok	7
SO0000114	2024-01-17	SKU0022	E-Store	5
SO0000115	2024-01-17	SKU0017	TikTok	3
SO0000116	2024-01-17	SKU0028	E-Store	3
SO0000117	2024-01-17	SKU0026	Lazada	3
SO0000118	2024-01-17	SKU0016	Shopee	4
SO0000119	2024-01-17	SKU0030	TikTok	2
SO0000120	2024-01-17	SKU0003	Lazada	4
SO0000121	2024-01-17	SKU0012	TikTok	1
SO0000122	2024-01-17	SKU0006	Shopee	2
SO0000123	2024-01-17	SKU0005	TikTok	6
SO0000124	2024-01-18	SKU0008	E-Store	1
SO0000125	2024-01-18	SKU0030	Shopee	1
SO0000126	2024-01-18	SKU0002	Shopee	1
SO0000127	2024-01-18	SKU0013	Shopee	6
SO0000128	2024-01-18	SKU0020	Shopee	2
SO0000129	2024-01-18	SKU0015	Shopee	1
SO0000130	2024-01-18	SKU0023	Project	7
SO0000131	2024-01-18	SKU0009	Shopee	2
SO0000132	2024-01-18	SKU0024	TikTok	5
SO0000133	2024-01-19	SKU0018	Shopee	1
SO0000134	2024-01-19	SKU0009	Lazada	1
SO0000135	2024-01-19	SKU0017	Shopee	7
SO0000136	2024-01-19	SKU0001	Shopee	4
SO0000137	2024-01-19	SKU0020	E-Store	2
SO0000138	2024-01-20	SKU0018	Shopee	3
SO0000139	2024-01-20	SKU0014	Lazada	1
SO0000140	2024-01-20	SKU0024	E-Store	3
SO0000141	2024-01-20	SKU0011	Lazada	2
SO0000142	2024-01-20	SKU0007	Project	2
SO0000143	2024-01-20	SKU0025	TikTok	3
SO0000144	2024-01-20	SKU0013	TikTok	4
SO0000145	2024-01-20	SKU0012	Shopee	2
SO0000146	2024-01-20	SKU0008	Shopee	1
SO0000147	2024-01-20	SKU0028	Project	7
SO0000148	2024-01-21	SKU0028	Project	5
SO0000149	2024-01-21	SKU0006	E-Store	3
SO0000150	2024-01-21	SKU0025	TikTok	2
SO0000151	2024-01-21	SKU0027	Shopee	2
SO0000152	2024-01-22	SKU0001	Lazada	4
SO0000153	2024-01-22	SKU0008	TikTok	1
SO0000154	2024-01-22	SKU0024	Lazada	2
SO0000155	2024-01-22	SKU0030	Shopee	1
SO0000156	2024-01-22	SKU0023	Lazada	5
SO0000157	2024-01-22	SKU0004	Project	1
SO0000158	2024-01-22	SKU0029	TikTok	4
SO0000159	2024-01-22	SKU0017	Shopee	5
SO0000160	2024-01-22	SKU0028	Shopee	3
SO0000161	2024-01-22	SKU0002	TikTok	1
SO0000162	2024-01-23	SKU0024	Shopee	3
SO0000163	2024-01-23	SKU0025	Lazada	3
SO0000164	2024-01-23	SKU0006	TikTok	1
SO0000165	2024-01-23	SKU0022	Lazada	3
SO0000166	2024-01-23	SKU0016	E-Store	1
SO0000167	2024-01-24	SKU0022	Shopee	5
SO0000168	2024-01-24	SKU0002	E-Store	4
SO0000169	2024-01-24	SKU0003	Lazada	4
SO0000170	2024-01-24	SKU0024	E-Store	1
SO0000171	2024-01-25	SKU0015	Shopee	2
SO0000172	2024-01-25	SKU0016	Lazada	2
SO0000173	2024-01-25	SKU0014	TikTok	1
SO0000174	2024-01-25	SKU0010	Shopee	2
SO0000175	2024-01-26	SKU0026	Project	2
SO0000176	2024-01-26	SKU0013	Project	3
SO0000177	2024-01-26	SKU0006	Lazada	2
SO0000178	2024-01-26	SKU0017	Shopee	7
SO0000179	2024-01-26	SKU0005	Shopee	4
SO0000180	2024-01-26	SKU0025	Project	5
SO0000181	2024-01-26	SKU0016	Lazada	1
SO0000182	2024-01-26	SKU0021	Shopee	1
SO0000183	2024-01-27	SKU0027	Lazada	1
SO0000184	2024-01-27	SKU0015	E-Store	1
SO0000185	2024-01-27	SKU0012	Shopee	3
SO0000186	2024-01-27	SKU0010	TikTok	3
SO0000187	2024-01-27	SKU0017	Project	3
SO0000188	2024-01-27	SKU0011	TikTok	3
SO0000189	2024-01-27	SKU0005	Shopee	2
SO0000190	2024-01-27	SKU0004	Lazada	1
SO0000191	2024-01-28	SKU0026	Project	3
SO0000192	2024-01-28	SKU0006	Shopee	4
SO0000193	2024-01-28	SKU0030	Lazada	1
SO0000194	2024-01-28	SKU0022	Project	1
SO0000195	2024-01-28	SKU0008	TikTok	3
SO0000196	2024-01-28	SKU0024	E-Store	3
SO0000197	2024-01-28	SKU0009	TikTok	2
SO0000198	2024-01-28	SKU0002	E-Store	4
SO0000199	2024-01-29	SKU0027	Shopee	1
SO0000200	2024-01-29	SKU0013	E-Store	3
SO0000201	2024-01-29	SKU0012	Shopee	2
SO0000202	2024-01-29	SKU0023	Shopee	4
SO0000203	2024-01-29	SKU0022	E-Store	3
SO0000204	2024-01-29	SKU0003	E-Store	1
SO0000205	2024-01-29	SKU0028	Shopee	6
SO0000206	2024-01-29	SKU0009	E-Store	3
SO0000207	2024-01-30	SKU0027	TikTok	3
SO0000208	2024-01-30	SKU0015	Lazada	1
SO0000209	2024-01-30	SKU0013	TikTok	5
SO0000210	2024-01-31	SKU0016	Lazada	3
SO0000211	2024-01-31	SKU0020	Shopee	1
SO0000212	2024-01-31	SKU0025	Lazada	3
SO0000213	2024-01-31	SKU0022	Lazada	2
SO0000214	2024-01-31	SKU0008	E-Store	3
SO0000215	2024-01-31	SKU0010	TikTok	6
SO0000216	2024-02-01	SKU0012	Lazada	4
SO0000217	2024-02-01	SKU0026	TikTok	4
SO0000218	2024-02-01	SKU0024	E-Store	2
SO0000219	2024-02-01	SKU0028	E-Store	2
SO0000220	2024-02-01	SKU0022	E-Store	3
SO0000221	2024-02-01	SKU0025	Shopee	3
SO0000222	2024-02-01	SKU0011	E-Store	4
SO0000223	2024-02-02	SKU0001	Shopee	1
SO0000224	2024-02-02	SKU0022	Project	8
SO0000225	2024-02-02	SKU0030	Shopee	1
SO0000226	2024-02-02	SKU0023	Lazada	5
SO0000227	2024-02-02	SKU0026	E-Store	1
SO0000228	2024-02-02	SKU0012	E-Store	1
SO0000229	2024-02-02	SKU0027	TikTok	1
SO0000230	2024-02-02	SKU0016	E-Store	2
SO0000231	2024-02-03	SKU0020	E-Store	2
SO0000232	2024-02-03	SKU0006	Lazada	3
SO0000233	2024-02-03	SKU0026	Shopee	2
SO0000234	2024-02-03	SKU0027	Project	3
SO0000235	2024-02-03	SKU0028	E-Store	5
SO0000236	2024-02-03	SKU0017	Shopee	5
SO0000237	2024-02-03	SKU0025	Project	6
SO0000238	2024-02-03	SKU0002	Lazada	3
SO0000239	2024-02-04	SKU0010	Shopee	3
SO0000240	2024-02-04	SKU0024	E-Store	3
SO0000241	2024-02-04	SKU0023	Shopee	5
SO0000242	2024-02-04	SKU0007	Shopee	2
SO0000243	2024-02-04	SKU0002	Lazada	4
SO0000244	2024-02-04	SKU0029	E-Store	1
SO0000245	2024-02-04	SKU0022	E-Store	1
SO0000246	2024-02-04	SKU0028	Lazada	7
SO0000247	2024-02-04	SKU0014	Project	1
SO0000248	2024-02-05	SKU0018	Shopee	2
SO0000249	2024-02-05	SKU0028	TikTok	4
SO0000250	2024-02-05	SKU0004	Project	1
SO0000251	2024-02-05	SKU0009	Lazada	2
SO0000252	2024-02-05	SKU0024	Shopee	6
SO0000253	2024-02-05	SKU0022	Shopee	6
SO0000254	2024-02-05	SKU0006	Shopee	2
SO0000255	2024-02-05	SKU0021	Lazada	2
SO0000256	2024-02-06	SKU0026	E-Store	3
SO0000257	2024-02-06	SKU0013	Lazada	5
SO0000258	2024-02-06	SKU0017	Shopee	8
SO0000259	2024-02-06	SKU0030	Lazada	5
SO0000260	2024-02-06	SKU0001	Project	4
SO0000261	2024-02-06	SKU0010	Lazada	1
SO0000262	2024-02-06	SKU0009	Project	2
SO0000263	2024-02-07	SKU0001	E-Store	2
SO0000264	2024-02-07	SKU0007	TikTok	1
SO0000265	2024-02-07	SKU0022	Shopee	3
SO0000266	2024-02-07	SKU0005	Lazada	6
SO0000267	2024-02-07	SKU0025	Project	1
SO0000268	2024-02-07	SKU0008	Project	2
SO0000269	2024-02-07	SKU0018	Shopee	2
SO0000270	2024-02-07	SKU0029	Lazada	2
SO0000271	2024-02-07	SKU0021	TikTok	1
SO0000272	2024-02-07	SKU0011	E-Store	4
SO0000273	2024-02-08	SKU0030	Shopee	2
SO0000274	2024-02-08	SKU0028	Project	2
SO0000275	2024-02-08	SKU0020	Lazada	2
SO0000276	2024-02-08	SKU0021	TikTok	2
SO0000277	2024-02-08	SKU0027	E-Store	1
SO0000278	2024-02-08	SKU0022	Shopee	5
SO0000279	2024-02-08	SKU0012	E-Store	2
SO0000280	2024-02-08	SKU0001	Lazada	1
SO0000281	2024-02-09	SKU0021	TikTok	2
SO0000282	2024-02-09	SKU0010	TikTok	2
SO0000283	2024-02-09	SKU0009	Lazada	1
SO0000284	2024-02-09	SKU0020	Shopee	1
SO0000285	2024-02-09	SKU0012	TikTok	2
SO0000286	2024-02-10	SKU0011	Project	3
SO0000287	2024-02-10	SKU0023	Shopee	1
SO0000288	2024-02-10	SKU0010	E-Store	3
SO0000289	2024-02-10	SKU0013	Shopee	2
SO0000290	2024-02-10	SKU0001	Shopee	2
SO0000291	2024-02-10	SKU0012	E-Store	2
SO0000292	2024-02-11	SKU0030	Shopee	3
SO0000293	2024-02-11	SKU0028	Shopee	4
SO0000294	2024-02-11	SKU0001	TikTok	2
SO0000295	2024-02-11	SKU0002	Shopee	3
SO0000296	2024-02-11	SKU0011	Project	2
SO0000297	2024-02-11	SKU0006	E-Store	1
SO0000298	2024-02-11	SKU0021	E-Store	1
SO0000299	2024-02-12	SKU0003	Shopee	3
SO0000300	2024-02-12	SKU0024	E-Store	2
SO0000301	2024-02-12	SKU0011	Lazada	1
SO0000302	2024-02-12	SKU0001	Lazada	1
SO0000303	2024-02-12	SKU0012	Lazada	1
SO0000304	2024-02-12	SKU0013	Project	6
SO0000305	2024-02-13	SKU0029	E-Store	2
SO0000306	2024-02-13	SKU0026	Shopee	1
SO0000307	2024-02-13	SKU0014	Lazada	4
SO0000308	2024-02-13	SKU0020	Shopee	1
SO0000309	2024-02-13	SKU0023	Lazada	3
SO0000310	2024-02-14	SKU0029	Shopee	5
SO0000311	2024-02-14	SKU0018	E-Store	2
SO0000312	2024-02-14	SKU0002	Shopee	2
SO0000313	2024-02-14	SKU0022	Shopee	3
SO0000314	2024-02-14	SKU0009	Lazada	2
SO0000315	2024-02-14	SKU0030	TikTok	3
SO0000316	2024-02-14	SKU0019	E-Store	1
SO0000317	2024-02-14	SKU0017	E-Store	3
SO0000318	2024-02-14	SKU0013	Lazada	4
SO0000319	2024-02-15	SKU0012	Lazada	3
SO0000320	2024-02-15	SKU0002	Lazada	3
SO0000321	2024-02-15	SKU0030	Lazada	1
SO0000322	2024-02-15	SKU0018	Lazada	1
SO0000323	2024-02-15	SKU0020	Shopee	1
SO0000324	2024-02-15	SKU0017	Shopee	4
SO0000325	2024-02-15	SKU0023	Shopee	3
SO0000326	2024-02-16	SKU0021	Shopee	3
SO0000327	2024-02-16	SKU0001	Lazada	3
SO0000328	2024-02-16	SKU0003	E-Store	2
SO0000329	2024-02-16	SKU0015	Lazada	1
SO0000330	2024-02-17	SKU0010	Shopee	4
SO0000331	2024-02-17	SKU0024	Lazada	6
SO0000332	2024-02-17	SKU0005	Project	2
SO0000333	2024-02-17	SKU0018	TikTok	2
SO0000334	2024-02-18	SKU0008	Lazada	2
SO0000335	2024-02-18	SKU0003	E-Store	3
SO0000336	2024-02-18	SKU0009	TikTok	2
SO0000337	2024-02-18	SKU0011	Project	2
SO0000338	2024-02-18	SKU0012	TikTok	2
SO0000339	2024-02-19	SKU0011	Lazada	5
SO0000340	2024-02-19	SKU0008	Lazada	2
SO0000341	2024-02-19	SKU0017	Project	4
SO0000342	2024-02-19	SKU0014	TikTok	1
SO0000343	2024-02-19	SKU0020	Project	2
SO0000344	2024-02-19	SKU0030	TikTok	2
SO0000345	2024-02-19	SKU0002	TikTok	3
SO0000346	2024-02-19	SKU0012	E-Store	3
SO0000347	2024-02-20	SKU0005	Shopee	3
SO0000348	2024-02-20	SKU0016	Lazada	1
SO0000349	2024-02-20	SKU0027	E-Store	1
SO0000350	2024-02-20	SKU0021	Project	1
SO0000351	2024-02-20	SKU0014	Lazada	4
SO0000352	2024-02-20	SKU0007	Shopee	2
SO0000353	2024-02-21	SKU0011	Shopee	1
SO0000354	2024-02-21	SKU0014	Project	3
SO0000355	2024-02-21	SKU0005	Shopee	3
SO0000356	2024-02-21	SKU0001	Shopee	2
SO0000357	2024-02-21	SKU0010	Shopee	3
SO0000358	2024-02-21	SKU0027	E-Store	1
SO0000359	2024-02-21	SKU0017	TikTok	3
SO0000360	2024-02-22	SKU0010	Shopee	3
SO0000361	2024-02-22	SKU0024	E-Store	2
SO0000362	2024-02-22	SKU0011	TikTok	5
SO0000363	2024-02-22	SKU0026	E-Store	4
SO0000364	2024-02-22	SKU0030	Shopee	3
SO0000365	2024-02-22	SKU0005	Lazada	1
SO0000366	2024-02-22	SKU0015	Lazada	1
SO0000367	2024-02-23	SKU0017	E-Store	2
SO0000368	2024-02-23	SKU0009	Shopee	3
SO0000369	2024-02-23	SKU0020	Lazada	1
SO0000370	2024-02-23	SKU0014	E-Store	1
SO0000371	2024-02-23	SKU0013	Shopee	2
SO0000372	2024-02-23	SKU0010	Project	3
SO0000373	2024-02-23	SKU0005	Shopee	2
SO0000374	2024-02-23	SKU0028	TikTok	5
SO0000375	2024-02-23	SKU0027	Shopee	2
SO0000376	2024-02-23	SKU0008	Project	3
SO0000377	2024-02-24	SKU0024	Lazada	5
SO0000378	2024-02-24	SKU0010	Shopee	1
SO0000379	2024-02-24	SKU0030	Project	4
SO0000380	2024-02-24	SKU0001	Shopee	2
SO0000381	2024-02-24	SKU0003	Shopee	5
SO0000382	2024-02-24	SKU0023	E-Store	6
SO0000383	2024-02-24	SKU0018	Shopee	1
SO0000384	2024-02-24	SKU0008	Shopee	1
SO0000385	2024-02-25	SKU0018	E-Store	1
SO0000386	2024-02-25	SKU0007	E-Store	2
SO0000387	2024-02-25	SKU0030	E-Store	4
SO0000388	2024-02-25	SKU0029	Lazada	2
SO0000389	2024-02-25	SKU0005	E-Store	4
SO0000390	2024-02-25	SKU0026	Shopee	1
SO0000391	2024-02-25	SKU0013	Shopee	5
SO0000392	2024-02-25	SKU0012	E-Store	3
SO0000393	2024-02-25	SKU0017	Project	3
SO0000394	2024-02-25	SKU0028	E-Store	3
SO0000395	2024-02-25	SKU0014	E-Store	4
SO0000396	2024-02-26	SKU0022	E-Store	3
SO0000397	2024-02-26	SKU0029	E-Store	2
SO0000398	2024-02-26	SKU0020	Shopee	2
SO0000399	2024-02-26	SKU0010	TikTok	3
SO0000400	2024-02-26	SKU0023	E-Store	3
SO0000401	2024-02-26	SKU0024	Shopee	3
SO0000402	2024-02-26	SKU0001	TikTok	3
SO0000403	2024-02-27	SKU0025	Project	1
SO0000404	2024-02-27	SKU0021	E-Store	1
SO0000405	2024-02-27	SKU0005	Lazada	7
SO0000406	2024-02-27	SKU0006	E-Store	2
SO0000407	2024-02-27	SKU0015	Project	1
SO0000408	2024-02-27	SKU0013	Shopee	3
SO0000409	2024-02-27	SKU0011	TikTok	2
SO0000410	2024-02-28	SKU0002	E-Store	7
SO0000411	2024-02-28	SKU0003	Shopee	1
SO0000412	2024-02-28	SKU0026	Project	1
SO0000413	2024-02-28	SKU0030	TikTok	2
SO0000414	2024-02-28	SKU0008	Shopee	1
SO0000415	2024-02-28	SKU0021	Shopee	1
SO0000416	2024-02-29	SKU0020	Shopee	2
SO0000417	2024-02-29	SKU0014	Lazada	1
SO0000418	2024-02-29	SKU0026	Lazada	3
SO0000419	2024-02-29	SKU0002	Project	2
SO0000420	2024-02-29	SKU0025	Project	4
SO0000421	2024-02-29	SKU0024	Lazada	6
SO0000422	2024-02-29	SKU0028	Shopee	2
SO0000423	2024-02-29	SKU0022	Shopee	2
SO0000424	2024-03-01	SKU0026	TikTok	1
SO0000425	2024-03-01	SKU0027	Lazada	1
SO0000426	2024-03-01	SKU0012	TikTok	1
SO0000427	2024-03-02	SKU0026	E-Store	2
SO0000428	2024-03-02	SKU0023	Shopee	2
SO0000429	2024-03-02	SKU0004	E-Store	1
SO0000430	2024-03-02	SKU0030	Shopee	2
SO0000431	2024-03-02	SKU0016	Lazada	1
SO0000432	2024-03-03	SKU0022	Shopee	4
SO0000433	2024-03-03	SKU0023	TikTok	4
SO0000434	2024-03-03	SKU0008	E-Store	1
SO0000435	2024-03-04	SKU0024	TikTok	1
SO0000436	2024-03-04	SKU0010	Shopee	3
SO0000437	2024-03-04	SKU0017	Lazada	2
SO0000438	2024-03-04	SKU0006	Shopee	1
SO0000439	2024-03-04	SKU0022	E-Store	3
SO0000440	2024-03-04	SKU0001	TikTok	5
SO0000441	2024-03-04	SKU0009	Lazada	1
SO0000442	2024-03-04	SKU0014	Shopee	1
SO0000443	2024-03-04	SKU0020	Shopee	2
SO0000444	2024-03-04	SKU0028	E-Store	3
SO0000445	2024-03-05	SKU0003	TikTok	5
SO0000446	2024-03-05	SKU0014	Shopee	1
SO0000447	2024-03-05	SKU0002	Lazada	2
SO0000448	2024-03-05	SKU0015	Project	2
SO0000449	2024-03-05	SKU0024	Lazada	3
SO0000450	2024-03-06	SKU0024	Project	2
SO0000451	2024-03-06	SKU0006	Shopee	1
SO0000452	2024-03-06	SKU0029	E-Store	2
SO0000453	2024-03-06	SKU0012	Shopee	1
SO0000454	2024-03-06	SKU0013	E-Store	2
SO0000455	2024-03-07	SKU0020	Lazada	1
SO0000456	2024-03-07	SKU0021	Lazada	2
SO0000457	2024-03-07	SKU0003	TikTok	7
SO0000458	2024-03-08	SKU0007	Shopee	1
SO0000459	2024-03-08	SKU0029	Project	2
SO0000460	2024-03-08	SKU0027	Shopee	1
SO0000461	2024-03-08	SKU0005	Lazada	2
SO0000462	2024-03-08	SKU0028	Lazada	1
SO0000463	2024-03-08	SKU0009	Lazada	1
SO0000464	2024-03-08	SKU0015	Project	1
SO0000465	2024-03-09	SKU0003	E-Store	1
SO0000466	2024-03-09	SKU0022	TikTok	5
SO0000467	2024-03-09	SKU0008	TikTok	1
SO0000468	2024-03-09	SKU0002	TikTok	1
SO0000469	2024-03-09	SKU0006	E-Store	1
SO0000470	2024-03-09	SKU0026	Project	1
SO0000471	2024-03-09	SKU0030	Lazada	2
SO0000472	2024-03-09	SKU0014	E-Store	3
SO0000473	2024-03-10	SKU0011	TikTok	1
SO0000474	2024-03-10	SKU0030	Lazada	2
SO0000475	2024-03-10	SKU0001	Shopee	1
SO0000476	2024-03-10	SKU0008	Shopee	2
SO0000477	2024-03-10	SKU0021	E-Store	4
SO0000478	2024-03-10	SKU0023	TikTok	1
SO0000479	2024-03-11	SKU0017	Lazada	4
SO0000480	2024-03-11	SKU0005	Shopee	3
SO0000481	2024-03-11	SKU0013	Lazada	2
SO0000482	2024-03-11	SKU0030	E-Store	2
SO0000483	2024-03-11	SKU0002	Shopee	1
SO0000484	2024-03-11	SKU0024	Lazada	5
SO0000485	2024-03-11	SKU0016	Lazada	1
SO0000486	2024-03-12	SKU0001	Project	1
SO0000487	2024-03-12	SKU0003	Shopee	3
SO0000488	2024-03-12	SKU0021	Shopee	2
SO0000489	2024-03-12	SKU0005	Shopee	2
SO0000490	2024-03-13	SKU0017	Shopee	6
SO0000491	2024-03-13	SKU0001	E-Store	2
SO0000492	2024-03-13	SKU0021	TikTok	1
SO0000493	2024-03-13	SKU0013	E-Store	1
SO0000494	2024-03-13	SKU0005	Project	4
SO0000495	2024-03-14	SKU0012	TikTok	1
SO0000496	2024-03-14	SKU0024	Shopee	2
SO0000497	2024-03-14	SKU0018	Shopee	1
SO0000498	2024-03-14	SKU0002	TikTok	2
SO0000499	2024-03-14	SKU0021	Project	1
SO0000500	2024-03-14	SKU0026	TikTok	2
SO0000501	2024-03-14	SKU0005	Lazada	1
SO0000502	2024-03-14	SKU0020	Shopee	1
SO0000503	2024-03-14	SKU0029	Lazada	3
SO0000504	2024-03-14	SKU0001	Lazada	2
SO0000505	2024-03-14	SKU0023	Shopee	2
SO0000506	2024-03-15	SKU0030	E-Store	3
SO0000507	2024-03-15	SKU0025	E-Store	4
SO0000508	2024-03-15	SKU0001	TikTok	1
SO0000509	2024-03-15	SKU0014	Project	2
SO0000510	2024-03-15	SKU0023	TikTok	1
SO0000511	2024-03-16	SKU0018	Lazada	2
SO0000512	2024-03-16	SKU0024	Shopee	1
SO0000513	2024-03-16	SKU0013	Lazada	2
SO0000514	2024-03-16	SKU0002	E-Store	3
SO0000515	2024-03-16	SKU0027	Shopee	1
SO0000516	2024-03-16	SKU0016	Shopee	1
SO0000517	2024-03-17	SKU0002	TikTok	2
SO0000518	2024-03-17	SKU0023	Project	3
SO0000519	2024-03-17	SKU0017	TikTok	3
SO0000520	2024-03-17	SKU0028	Project	4
SO0000521	2024-03-17	SKU0029	Lazada	2
SO0000522	2024-03-17	SKU0012	Lazada	3
SO0000523	2024-03-18	SKU0010	Project	3
SO0000524	2024-03-18	SKU0018	Lazada	2
SO0000525	2024-03-18	SKU0029	E-Store	2
SO0000526	2024-03-18	SKU0028	E-Store	1
SO0000527	2024-03-18	SKU0020	E-Store	2
SO0000528	2024-03-18	SKU0025	Shopee	2
SO0000529	2024-03-18	SKU0012	E-Store	2
SO0000530	2024-03-18	SKU0015	E-Store	1
SO0000531	2024-03-18	SKU0017	Shopee	6
SO0000532	2024-03-18	SKU0011	Lazada	3
SO0000533	2024-03-18	SKU0013	TikTok	2
SO0000534	2024-03-19	SKU0002	Lazada	2
SO0000535	2024-03-19	SKU0024	Shopee	4
SO0000536	2024-03-19	SKU0028	E-Store	2
SO0000537	2024-03-19	SKU0013	Project	4
SO0000538	2024-03-19	SKU0030	Project	3
SO0000539	2024-03-19	SKU0001	E-Store	2
SO0000540	2024-03-19	SKU0020	E-Store	2
SO0000541	2024-03-19	SKU0026	Lazada	2
SO0000542	2024-03-20	SKU0022	E-Store	4
SO0000543	2024-03-20	SKU0006	TikTok	1
SO0000544	2024-03-20	SKU0028	TikTok	5
SO0000545	2024-03-20	SKU0027	E-Store	1
SO0000546	2024-03-20	SKU0023	Lazada	1
SO0000547	2024-03-20	SKU0011	Lazada	4
SO0000548	2024-03-20	SKU0005	E-Store	1
SO0000549	2024-03-20	SKU0009	Shopee	1
SO0000550	2024-03-21	SKU0010	TikTok	3
SO0000551	2024-03-21	SKU0021	E-Store	1
SO0000552	2024-03-21	SKU0018	TikTok	1
SO0000553	2024-03-21	SKU0023	Project	2
SO0000554	2024-03-21	SKU0011	Lazada	2
SO0000555	2024-03-22	SKU0029	Lazada	2
SO0000556	2024-03-22	SKU0027	Lazada	1
SO0000557	2024-03-22	SKU0012	Lazada	1
SO0000558	2024-03-22	SKU0015	Shopee	2
SO0000559	2024-03-22	SKU0004	Shopee	1
SO0000560	2024-03-22	SKU0005	Lazada	2
SO0000561	2024-03-22	SKU0003	Shopee	3
SO0000562	2024-03-22	SKU0024	TikTok	3
SO0000563	2024-03-23	SKU0011	Project	8
SO0000564	2024-03-23	SKU0007	Shopee	2
SO0000565	2024-03-23	SKU0023	Project	6
SO0000566	2024-03-23	SKU0026	E-Store	5
SO0000567	2024-03-23	SKU0013	Lazada	4
SO0000568	2024-03-23	SKU0001	Project	2
SO0000569	2024-03-23	SKU0003	TikTok	2
SO0000570	2024-03-23	SKU0018	Project	1
SO0000571	2024-03-24	SKU0007	Lazada	1
SO0000572	2024-03-24	SKU0027	E-Store	4
SO0000573	2024-03-24	SKU0010	Project	3
SO0000574	2024-03-24	SKU0008	E-Store	1
SO0000575	2024-03-24	SKU0029	E-Store	2
SO0000576	2024-03-24	SKU0012	Lazada	1
SO0000577	2024-03-24	SKU0001	TikTok	2
SO0000578	2024-03-24	SKU0009	Project	2
SO0000579	2024-03-25	SKU0008	Shopee	3
SO0000580	2024-03-25	SKU0025	Project	2
SO0000581	2024-03-25	SKU0010	Project	4
SO0000582	2024-03-25	SKU0006	Lazada	1
SO0000583	2024-03-25	SKU0003	Shopee	4
SO0000584	2024-03-25	SKU0009	Project	1
SO0000585	2024-03-25	SKU0001	Shopee	3
SO0000586	2024-03-26	SKU0016	Lazada	1
SO0000587	2024-03-26	SKU0002	E-Store	2
SO0000588	2024-03-26	SKU0026	Shopee	2
SO0000589	2024-03-26	SKU0015	E-Store	1
SO0000590	2024-03-27	SKU0018	TikTok	1
SO0000591	2024-03-27	SKU0001	Shopee	1
SO0000592	2024-03-27	SKU0020	E-Store	3
SO0000593	2024-03-27	SKU0008	TikTok	3
SO0000594	2024-03-27	SKU0015	Shopee	1
SO0000595	2024-03-27	SKU0005	Lazada	4
SO0000596	2024-03-27	SKU0007	Shopee	1
SO0000597	2024-03-28	SKU0010	Lazada	2
SO0000598	2024-03-28	SKU0014	Shopee	1
SO0000599	2024-03-28	SKU0003	E-Store	3
SO0000600	2024-03-28	SKU0024	Shopee	2
SO0000601	2024-03-28	SKU0030	E-Store	1
SO0000602	2024-03-29	SKU0018	E-Store	1
SO0000603	2024-03-29	SKU0001	E-Store	1
SO0000604	2024-03-29	SKU0017	Shopee	4
SO0000605	2024-03-29	SKU0003	Lazada	3
SO0000606	2024-03-29	SKU0013	Lazada	2
SO0000607	2024-03-30	SKU0002	TikTok	1
SO0000608	2024-03-30	SKU0005	Shopee	2
SO0000609	2024-03-30	SKU0029	TikTok	1
SO0000610	2024-03-30	SKU0027	TikTok	4
SO0000611	2024-03-31	SKU0003	Shopee	3
SO0000612	2024-03-31	SKU0026	TikTok	1
SO0000613	2024-03-31	SKU0001	Shopee	2
SO0000614	2024-04-01	SKU0017	E-Store	6
SO0000615	2024-04-01	SKU0022	TikTok	3
SO0000616	2024-04-01	SKU0003	E-Store	3
SO0000617	2024-04-01	SKU0014	TikTok	1
SO0000618	2024-04-01	SKU0028	Lazada	3
SO0000619	2024-04-01	SKU0013	E-Store	5
SO0000620	2024-04-01	SKU0007	E-Store	1
SO0000621	2024-04-02	SKU0023	Lazada	1
SO0000622	2024-04-02	SKU0022	Shopee	3
SO0000623	2024-04-02	SKU0012	TikTok	1
SO0000624	2024-04-02	SKU0010	TikTok	2
SO0000625	2024-04-02	SKU0014	Lazada	1
SO0000626	2024-04-02	SKU0029	E-Store	2
SO0000627	2024-04-03	SKU0001	Shopee	4
SO0000628	2024-04-03	SKU0002	Project	1
SO0000629	2024-04-03	SKU0013	Project	5
SO0000630	2024-04-04	SKU0029	Shopee	2
SO0000631	2024-04-04	SKU0021	Shopee	3
SO0000632	2024-04-04	SKU0016	TikTok	1
SO0000633	2024-04-04	SKU0015	Project	2
SO0000634	2024-04-04	SKU0027	TikTok	1
SO0000635	2024-04-04	SKU0024	TikTok	2
SO0000636	2024-04-04	SKU0010	Lazada	2
SO0000637	2024-04-05	SKU0013	Shopee	3
SO0000638	2024-04-05	SKU0011	Shopee	1
SO0000639	2024-04-05	SKU0020	E-Store	1
SO0000640	2024-04-05	SKU0008	Project	2
SO0000641	2024-04-05	SKU0001	Project	6
SO0000642	2024-04-05	SKU0017	TikTok	3
SO0000643	2024-04-05	SKU0002	Project	1
SO0000644	2024-04-05	SKU0025	E-Store	4
SO0000645	2024-04-06	SKU0024	Lazada	2
SO0000646	2024-04-06	SKU0017	Shopee	1
SO0000647	2024-04-06	SKU0003	E-Store	2
SO0000648	2024-04-06	SKU0029	Lazada	2
SO0000649	2024-04-06	SKU0030	Shopee	2
SO0000650	2024-04-06	SKU0002	Project	2
SO0000651	2024-04-06	SKU0004	TikTok	1
SO0000652	2024-04-06	SKU0022	Shopee	6
SO0000653	2024-04-07	SKU0023	TikTok	2
SO0000654	2024-04-07	SKU0006	E-Store	2
SO0000655	2024-04-07	SKU0012	E-Store	1
SO0000656	2024-04-07	SKU0016	Shopee	1
SO0000657	2024-04-07	SKU0029	TikTok	7
SO0000658	2024-04-07	SKU0010	TikTok	2
SO0000659	2024-04-07	SKU0001	E-Store	2
SO0000660	2024-04-08	SKU0008	Project	2
SO0000661	2024-04-08	SKU0013	TikTok	2
SO0000662	2024-04-08	SKU0030	E-Store	1
SO0000663	2024-04-08	SKU0002	E-Store	3
SO0000664	2024-04-08	SKU0006	Lazada	3
SO0000665	2024-04-08	SKU0005	Lazada	3
SO0000666	2024-04-08	SKU0016	Project	1
SO0000667	2024-04-08	SKU0023	E-Store	2
SO0000668	2024-04-08	SKU0022	E-Store	1
SO0000669	2024-04-09	SKU0001	Shopee	2
SO0000670	2024-04-09	SKU0017	Shopee	6
SO0000671	2024-04-09	SKU0027	Shopee	3
SO0000672	2024-04-09	SKU0003	Shopee	1
SO0000673	2024-04-09	SKU0020	Shopee	1
SO0000674	2024-04-09	SKU0013	E-Store	2
SO0000675	2024-04-09	SKU0022	Shopee	2
SO0000676	2024-04-09	SKU0011	Project	3
SO0000677	2024-04-10	SKU0022	TikTok	4
SO0000678	2024-04-10	SKU0016	E-Store	1
SO0000679	2024-04-10	SKU0014	TikTok	1
SO0000680	2024-04-11	SKU0029	Lazada	2
SO0000681	2024-04-11	SKU0025	TikTok	1
SO0000682	2024-04-11	SKU0005	Lazada	6
SO0000683	2024-04-11	SKU0024	Lazada	1
SO0000684	2024-04-11	SKU0007	Shopee	2
SO0000685	2024-04-11	SKU0030	Shopee	1
SO0000686	2024-04-11	SKU0016	Shopee	3
SO0000687	2024-04-12	SKU0009	TikTok	1
SO0000688	2024-04-12	SKU0029	E-Store	1
SO0000689	2024-04-12	SKU0019	Shopee	1
SO0000690	2024-04-12	SKU0017	E-Store	3
SO0000691	2024-04-13	SKU0023	Lazada	4
SO0000692	2024-04-13	SKU0022	TikTok	4
SO0000693	2024-04-13	SKU0026	TikTok	2
SO0000694	2024-04-13	SKU0025	Project	2
SO0000695	2024-04-13	SKU0012	Shopee	1
SO0000696	2024-04-13	SKU0011	Lazada	2
SO0000697	2024-04-14	SKU0015	Shopee	2
SO0000698	2024-04-14	SKU0020	Shopee	1
SO0000699	2024-04-14	SKU0010	Shopee	2
SO0000700	2024-04-14	SKU0017	TikTok	2
SO0000701	2024-04-14	SKU0026	Lazada	2
SO0000702	2024-04-14	SKU0021	Project	1
SO0000703	2024-04-14	SKU0025	Shopee	1
SO0000704	2024-04-15	SKU0012	Shopee	1
SO0000705	2024-04-15	SKU0029	Shopee	1
SO0000706	2024-04-15	SKU0015	E-Store	1
SO0000707	2024-04-15	SKU0023	E-Store	1
SO0000708	2024-04-16	SKU0024	Lazada	4
SO0000709	2024-04-16	SKU0013	Lazada	3
SO0000710	2024-04-16	SKU0030	Lazada	4
SO0000711	2024-04-16	SKU0025	E-Store	2
SO0000712	2024-04-16	SKU0002	Lazada	3
SO0000713	2024-04-16	SKU0022	E-Store	3
SO0000714	2024-04-16	SKU0017	E-Store	3
SO0000715	2024-04-16	SKU0026	Lazada	1
SO0000716	2024-04-17	SKU0008	Lazada	1
SO0000717	2024-04-17	SKU0011	Shopee	3
SO0000718	2024-04-17	SKU0020	TikTok	2
SO0000719	2024-04-18	SKU0010	Lazada	2
SO0000720	2024-04-18	SKU0023	Lazada	2
SO0000721	2024-04-18	SKU0017	TikTok	2
SO0000722	2024-04-18	SKU0028	Project	2
SO0000723	2024-04-18	SKU0003	Shopee	3
SO0000724	2024-04-18	SKU0021	Lazada	2
SO0000725	2024-04-18	SKU0018	Shopee	2
SO0000726	2024-04-19	SKU0010	Shopee	1
SO0000727	2024-04-19	SKU0025	Project	1
SO0000728	2024-04-19	SKU0005	Lazada	4
SO0000729	2024-04-19	SKU0012	Shopee	1
SO0000730	2024-04-19	SKU0023	TikTok	2
SO0000731	2024-04-19	SKU0030	Shopee	2
SO0000732	2024-04-20	SKU0010	TikTok	2
SO0000733	2024-04-20	SKU0029	Lazada	3
SO0000734	2024-04-20	SKU0028	Shopee	3
SO0000735	2024-04-20	SKU0009	E-Store	2
SO0000736	2024-04-20	SKU0025	Shopee	4
SO0000737	2024-04-20	SKU0026	Project	1
SO0000738	2024-04-20	SKU0018	TikTok	1
SO0000739	2024-04-20	SKU0022	TikTok	1
SO0000740	2024-04-21	SKU0010	TikTok	2
SO0000741	2024-04-21	SKU0008	Lazada	1
SO0000742	2024-04-21	SKU0002	Lazada	2
SO0000743	2024-04-21	SKU0011	TikTok	4
SO0000744	2024-04-21	SKU0030	Shopee	3
SO0000745	2024-04-21	SKU0028	Shopee	3
SO0000746	2024-04-21	SKU0016	Lazada	2
SO0000747	2024-04-21	SKU0021	Shopee	1
SO0000748	2024-04-22	SKU0011	Lazada	5
SO0000749	2024-04-22	SKU0030	TikTok	1
SO0000750	2024-04-22	SKU0028	E-Store	1
SO0000751	2024-04-22	SKU0017	Lazada	2
SO0000752	2024-04-22	SKU0013	Project	2
SO0000753	2024-04-23	SKU0025	Project	3
SO0000754	2024-04-23	SKU0003	Lazada	1
SO0000755	2024-04-23	SKU0030	Project	2
SO0000756	2024-04-24	SKU0015	Lazada	1
SO0000757	2024-04-24	SKU0014	Project	2
SO0000758	2024-04-24	SKU0024	Shopee	3
SO0000759	2024-04-24	SKU0007	Lazada	1
SO0000760	2024-04-24	SKU0016	Shopee	2
SO0000761	2024-04-25	SKU0027	E-Store	1
SO0000762	2024-04-25	SKU0022	Lazada	5
SO0000763	2024-04-25	SKU0028	Lazada	3
SO0000764	2024-04-25	SKU0005	Project	4
SO0000765	2024-04-25	SKU0011	Lazada	2
SO0000766	2024-04-25	SKU0020	E-Store	2
SO0000767	2024-04-25	SKU0025	Lazada	7
SO0000768	2024-04-25	SKU0017	Lazada	3
SO0000769	2024-04-26	SKU0010	TikTok	1
SO0000770	2024-04-26	SKU0003	Lazada	2
SO0000771	2024-04-26	SKU0005	E-Store	4
SO0000772	2024-04-26	SKU0027	Lazada	2
SO0000773	2024-04-26	SKU0012	Lazada	1
SO0000774	2024-04-26	SKU0021	TikTok	1
SO0000775	2024-04-27	SKU0013	TikTok	4
SO0000776	2024-04-27	SKU0020	Shopee	1
SO0000777	2024-04-27	SKU0018	Lazada	1
SO0000778	2024-04-27	SKU0030	Lazada	1
SO0000779	2024-04-27	SKU0029	E-Store	3
SO0000780	2024-04-27	SKU0007	Shopee	2
SO0000781	2024-04-28	SKU0011	E-Store	3
SO0000782	2024-04-28	SKU0021	TikTok	1
SO0000783	2024-04-28	SKU0012	Lazada	1
SO0000784	2024-04-28	SKU0009	E-Store	1
SO0000785	2024-04-28	SKU0016	Shopee	1
SO0000786	2024-04-28	SKU0015	E-Store	1
SO0000787	2024-04-29	SKU0014	Lazada	2
SO0000788	2024-04-29	SKU0017	Lazada	2
SO0000789	2024-04-29	SKU0029	Shopee	2
SO0000790	2024-04-29	SKU0030	Shopee	1
SO0000791	2024-04-29	SKU0002	E-Store	1
SO0000792	2024-04-29	SKU0027	E-Store	2
SO0000793	2024-04-30	SKU0011	Shopee	2
SO0000794	2024-04-30	SKU0018	TikTok	1
SO0000795	2024-04-30	SKU0010	E-Store	1
SO0000796	2024-04-30	SKU0013	E-Store	3
SO0000797	2024-04-30	SKU0001	Shopee	2
SO0000798	2024-04-30	SKU0009	Shopee	1
SO0000799	2024-04-30	SKU0030	Shopee	1
SO0000800	2024-04-30	SKU0006	TikTok	2
SO0000801	2024-05-01	SKU0022	E-Store	5
SO0000802	2024-05-01	SKU0002	Shopee	2
SO0000803	2024-05-01	SKU0026	Lazada	2
SO0000804	2024-05-01	SKU0011	Shopee	3
SO0000805	2024-05-01	SKU0008	Project	1
SO0000806	2024-05-01	SKU0005	TikTok	4
SO0000807	2024-05-02	SKU0005	Shopee	5
SO0000808	2024-05-02	SKU0020	Lazada	2
SO0000809	2024-05-02	SKU0017	TikTok	3
SO0000810	2024-05-02	SKU0014	TikTok	1
SO0000811	2024-05-02	SKU0028	TikTok	1
SO0000812	2024-05-02	SKU0015	E-Store	1
SO0000813	2024-05-02	SKU0024	TikTok	3
SO0000814	2024-05-02	SKU0013	TikTok	2
SO0000815	2024-05-02	SKU0023	TikTok	2
SO0000816	2024-05-03	SKU0005	Shopee	1
SO0000817	2024-05-03	SKU0022	Lazada	2
SO0000818	2024-05-03	SKU0003	Shopee	2
SO0000819	2024-05-03	SKU0001	E-Store	1
SO0000820	2024-05-03	SKU0026	Shopee	4
SO0000821	2024-05-04	SKU0011	Shopee	7
SO0000822	2024-05-04	SKU0026	Project	1
SO0000823	2024-05-04	SKU0027	E-Store	1
SO0000824	2024-05-04	SKU0028	TikTok	1
SO0000825	2024-05-04	SKU0009	Shopee	2
SO0000826	2024-05-04	SKU0005	E-Store	5
SO0000827	2024-05-04	SKU0023	TikTok	1
SO0000828	2024-05-04	SKU0016	Project	1
SO0000829	2024-05-04	SKU0029	Shopee	1
SO0000830	2024-05-05	SKU0027	Lazada	1
SO0000831	2024-05-05	SKU0025	E-Store	1
SO0000832	2024-05-05	SKU0008	TikTok	1
SO0000833	2024-05-05	SKU0006	TikTok	2
SO0000834	2024-05-05	SKU0029	E-Store	1
SO0000835	2024-05-05	SKU0016	Project	1
SO0000836	2024-05-06	SKU0018	Lazada	1
SO0000837	2024-05-06	SKU0013	Project	3
SO0000838	2024-05-06	SKU0007	Lazada	1
SO0000839	2024-05-06	SKU0011	Lazada	7
SO0000840	2024-05-06	SKU0005	TikTok	2
SO0000841	2024-05-06	SKU0008	Project	3
SO0000842	2024-05-07	SKU0017	E-Store	4
SO0000843	2024-05-07	SKU0001	Lazada	2
SO0000844	2024-05-07	SKU0021	Lazada	1
SO0000845	2024-05-07	SKU0005	Shopee	5
SO0000846	2024-05-07	SKU0015	Lazada	1
SO0000847	2024-05-08	SKU0003	Project	2
SO0000848	2024-05-08	SKU0002	Project	1
SO0000849	2024-05-08	SKU0006	E-Store	1
SO0000850	2024-05-08	SKU0008	Shopee	1
SO0000851	2024-05-08	SKU0014	E-Store	1
SO0000852	2024-05-09	SKU0025	E-Store	4
SO0000853	2024-05-09	SKU0024	E-Store	2
SO0000854	2024-05-09	SKU0026	E-Store	3
SO0000855	2024-05-09	SKU0017	Shopee	3
SO0000856	2024-05-09	SKU0020	E-Store	1
SO0000857	2024-05-10	SKU0004	TikTok	1
SO0000858	2024-05-10	SKU0017	Shopee	1
SO0000859	2024-05-10	SKU0005	Lazada	3
SO0000860	2024-05-10	SKU0001	TikTok	3
SO0000861	2024-05-10	SKU0028	Shopee	4
SO0000862	2024-05-10	SKU0012	Shopee	1
SO0000863	2024-05-10	SKU0026	E-Store	1
SO0000864	2024-05-11	SKU0015	Shopee	2
SO0000865	2024-05-11	SKU0023	E-Store	2
SO0000866	2024-05-11	SKU0001	Shopee	1
SO0000867	2024-05-11	SKU0005	Lazada	4
SO0000868	2024-05-11	SKU0018	E-Store	2
SO0000869	2024-05-11	SKU0006	E-Store	1
SO0000870	2024-05-11	SKU0025	TikTok	3
SO0000871	2024-05-11	SKU0014	Shopee	2
SO0000872	2024-05-12	SKU0020	Lazada	1
SO0000873	2024-05-12	SKU0002	E-Store	1
SO0000874	2024-05-12	SKU0019	Shopee	1
SO0000875	2024-05-12	SKU0014	TikTok	1
SO0000876	2024-05-12	SKU0023	E-Store	3
SO0000877	2024-05-13	SKU0006	Shopee	1
SO0000878	2024-05-13	SKU0015	Shopee	2
SO0000879	2024-05-13	SKU0030	Shopee	2
SO0000880	2024-05-13	SKU0020	TikTok	1
SO0000881	2024-05-13	SKU0016	TikTok	2
SO0000882	2024-05-13	SKU0013	Project	3
SO0000883	2024-05-13	SKU0018	Lazada	1
SO0000884	2024-05-14	SKU0011	Shopee	1
SO0000885	2024-05-14	SKU0029	Lazada	2
SO0000886	2024-05-14	SKU0027	Shopee	1
SO0000887	2024-05-14	SKU0003	Lazada	1
SO0000888	2024-05-14	SKU0022	Shopee	1
SO0000889	2024-05-14	SKU0017	Lazada	4
SO0000890	2024-05-15	SKU0023	Shopee	2
SO0000891	2024-05-15	SKU0005	Project	2
SO0000892	2024-05-15	SKU0011	Shopee	6
SO0000893	2024-05-15	SKU0014	Shopee	1
SO0000894	2024-05-15	SKU0027	E-Store	1
SO0000895	2024-05-15	SKU0002	Shopee	1
SO0000896	2024-05-15	SKU0025	Project	1
SO0000897	2024-05-16	SKU0023	E-Store	2
SO0000898	2024-05-16	SKU0003	Shopee	5
SO0000899	2024-05-17	SKU0014	TikTok	1
SO0000900	2024-05-17	SKU0017	Lazada	6
SO0000901	2024-05-17	SKU0020	E-Store	3
SO0000902	2024-05-17	SKU0026	Shopee	3
SO0000903	2024-05-17	SKU0004	TikTok	2
SO0000904	2024-05-17	SKU0009	Lazada	3
SO0000905	2024-05-18	SKU0003	Shopee	5
SO0000906	2024-05-18	SKU0018	Shopee	3
SO0000907	2024-05-18	SKU0029	Project	1
SO0000908	2024-05-18	SKU0010	E-Store	1
SO0000909	2024-05-18	SKU0008	Project	3
SO0000910	2024-05-19	SKU0025	Project	4
SO0000911	2024-05-19	SKU0030	Project	2
SO0000912	2024-05-19	SKU0023	Project	1
SO0000913	2024-05-19	SKU0022	Shopee	1
SO0000914	2024-05-19	SKU0027	Lazada	2
SO0000915	2024-05-19	SKU0013	Lazada	5
SO0000916	2024-05-20	SKU0020	Lazada	1
SO0000917	2024-05-20	SKU0010	Shopee	1
SO0000918	2024-05-20	SKU0017	Project	4
SO0000919	2024-05-20	SKU0023	Lazada	2
SO0000920	2024-05-20	SKU0018	Shopee	2
SO0000921	2024-05-20	SKU0008	Shopee	1
SO0000922	2024-05-20	SKU0027	E-Store	2
SO0000923	2024-05-21	SKU0003	Lazada	2
SO0000924	2024-05-21	SKU0026	Lazada	3
SO0000925	2024-05-21	SKU0029	E-Store	1
SO0000926	2024-05-21	SKU0006	E-Store	1
SO0000927	2024-05-21	SKU0017	TikTok	3
SO0000928	2024-05-22	SKU0020	TikTok	1
SO0000929	2024-05-22	SKU0024	Lazada	2
SO0000930	2024-05-22	SKU0014	Shopee	3
SO0000931	2024-05-22	SKU0023	E-Store	3
SO0000932	2024-05-23	SKU0018	Shopee	2
SO0000933	2024-05-23	SKU0003	Lazada	2
SO0000934	2024-05-23	SKU0002	Shopee	3
SO0000935	2024-05-23	SKU0014	Shopee	1
SO0000936	2024-05-23	SKU0025	Lazada	1
SO0000937	2024-05-23	SKU0026	Project	1
SO0000938	2024-05-24	SKU0021	Project	3
SO0000939	2024-05-24	SKU0011	Shopee	4
SO0000940	2024-05-24	SKU0002	Lazada	1
SO0000941	2024-05-24	SKU0019	TikTok	1
SO0000942	2024-05-24	SKU0009	Shopee	4
SO0000943	2024-05-25	SKU0017	Shopee	3
SO0000944	2024-05-25	SKU0029	E-Store	2
SO0000945	2024-05-25	SKU0012	E-Store	2
SO0000946	2024-05-25	SKU0026	TikTok	2
SO0000947	2024-05-25	SKU0023	Shopee	2
SO0000948	2024-05-25	SKU0016	Lazada	3
SO0000949	2024-05-25	SKU0013	Project	2
SO0000950	2024-05-25	SKU0002	TikTok	3
SO0000951	2024-05-26	SKU0013	Shopee	3
SO0000952	2024-05-26	SKU0002	Lazada	3
SO0000953	2024-05-26	SKU0011	TikTok	2
SO0000954	2024-05-26	SKU0005	Lazada	3
SO0000955	2024-05-27	SKU0002	Lazada	2
SO0000956	2024-05-27	SKU0001	TikTok	1
SO0000957	2024-05-27	SKU0006	E-Store	1
SO0000958	2024-05-27	SKU0022	Shopee	1
SO0000959	2024-05-27	SKU0005	E-Store	2
SO0000960	2024-05-28	SKU0024	Project	3
SO0000961	2024-05-28	SKU0012	E-Store	1
SO0000962	2024-05-28	SKU0030	Lazada	1
SO0000963	2024-05-29	SKU0007	Lazada	1
SO0000964	2024-05-29	SKU0001	Shopee	2
SO0000965	2024-05-29	SKU0013	TikTok	1
SO0000966	2024-05-29	SKU0028	E-Store	4
SO0000967	2024-05-29	SKU0017	Shopee	4
SO0000968	2024-05-30	SKU0012	Lazada	1
SO0000969	2024-05-30	SKU0005	Shopee	4
SO0000970	2024-05-30	SKU0009	Lazada	2
SO0000971	2024-05-30	SKU0027	Lazada	2
SO0000972	2024-05-30	SKU0001	Shopee	3
SO0000973	2024-05-30	SKU0010	Lazada	1
SO0000974	2024-05-31	SKU0029	TikTok	1
SO0000975	2024-05-31	SKU0026	TikTok	2
SO0000976	2024-05-31	SKU0018	Project	1
SO0000977	2024-05-31	SKU0002	TikTok	2
SO0000978	2024-05-31	SKU0011	Shopee	2
SO0000979	2024-05-31	SKU0013	TikTok	2
SO0000980	2024-05-31	SKU0023	Shopee	1
SO0000981	2024-05-31	SKU0003	E-Store	2
SO0000982	2024-05-31	SKU0005	TikTok	3
SO0000983	2024-06-01	SKU0016	E-Store	3
SO0000984	2024-06-01	SKU0029	Lazada	1
SO0000985	2024-06-01	SKU0027	Shopee	3
SO0000986	2024-06-01	SKU0013	TikTok	2
SO0000987	2024-06-01	SKU0028	E-Store	3
SO0000988	2024-06-01	SKU0009	Shopee	1
SO0000989	2024-06-02	SKU0013	E-Store	6
SO0000990	2024-06-02	SKU0022	Lazada	5
SO0000991	2024-06-02	SKU0016	Shopee	1
SO0000992	2024-06-02	SKU0018	Project	1
SO0000993	2024-06-02	SKU0006	Project	2
SO0000994	2024-06-02	SKU0017	Project	3
SO0000995	2024-06-03	SKU0002	Shopee	2
SO0000996	2024-06-03	SKU0013	Lazada	3
SO0000997	2024-06-03	SKU0027	Project	2
SO0000998	2024-06-03	SKU0010	Lazada	1
SO0000999	2024-06-04	SKU0024	Shopee	5
SO0001000	2024-06-04	SKU0012	Lazada	2
SO0001001	2024-06-04	SKU0023	E-Store	2
SO0001002	2024-06-04	SKU0013	Shopee	2
SO0001003	2024-06-04	SKU0014	E-Store	2
SO0001004	2024-06-04	SKU0027	Lazada	1
SO0001005	2024-06-04	SKU0003	Shopee	2
SO0001006	2024-06-04	SKU0010	E-Store	4
SO0001007	2024-06-05	SKU0013	Shopee	3
SO0001008	2024-06-05	SKU0026	Lazada	1
SO0001009	2024-06-05	SKU0023	E-Store	2
SO0001010	2024-06-05	SKU0005	Project	2
SO0001011	2024-06-05	SKU0011	Shopee	3
SO0001012	2024-06-06	SKU0005	Shopee	2
SO0001013	2024-06-06	SKU0016	E-Store	1
SO0001014	2024-06-06	SKU0022	E-Store	3
SO0001015	2024-06-06	SKU0010	E-Store	3
SO0001016	2024-06-07	SKU0001	Project	3
SO0001017	2024-06-07	SKU0020	Lazada	1
SO0001018	2024-06-07	SKU0026	Shopee	2
SO0001019	2024-06-07	SKU0011	Shopee	5
SO0001020	2024-06-07	SKU0023	TikTok	2
SO0001021	2024-06-07	SKU0013	Project	3
SO0001022	2024-06-07	SKU0017	TikTok	6
SO0001023	2024-06-08	SKU0026	Shopee	2
SO0001024	2024-06-08	SKU0007	Shopee	1
SO0001025	2024-06-08	SKU0029	E-Store	2
SO0001026	2024-06-08	SKU0010	TikTok	3
SO0001027	2024-06-08	SKU0024	Project	2
SO0001028	2024-06-09	SKU0024	Shopee	3
SO0001029	2024-06-09	SKU0005	Project	2
SO0001030	2024-06-09	SKU0025	E-Store	4
SO0001031	2024-06-09	SKU0028	E-Store	4
SO0001032	2024-06-09	SKU0002	E-Store	2
SO0001033	2024-06-10	SKU0012	Shopee	1
SO0001034	2024-06-10	SKU0004	Shopee	1
SO0001035	2024-06-10	SKU0029	Shopee	3
SO0001036	2024-06-10	SKU0013	Shopee	6
SO0001037	2024-06-10	SKU0010	E-Store	1
SO0001038	2024-06-10	SKU0016	Project	2
SO0001039	2024-06-11	SKU0026	Project	1
SO0001040	2024-06-11	SKU0011	TikTok	2
SO0001041	2024-06-11	SKU0024	E-Store	3
SO0001042	2024-06-11	SKU0029	E-Store	1
SO0001043	2024-06-12	SKU0022	Shopee	4
SO0001044	2024-06-12	SKU0010	TikTok	3
SO0001045	2024-06-12	SKU0016	TikTok	2
SO0001046	2024-06-12	SKU0030	Lazada	1
SO0001047	2024-06-13	SKU0029	Shopee	4
SO0001048	2024-06-13	SKU0009	E-Store	3
SO0001049	2024-06-13	SKU0002	Project	2
SO0001050	2024-06-13	SKU0001	E-Store	2
SO0001051	2024-06-13	SKU0003	Shopee	2
SO0001052	2024-06-13	SKU0030	Shopee	1
SO0001053	2024-06-14	SKU0025	E-Store	2
SO0001054	2024-06-14	SKU0004	Lazada	1
SO0001055	2024-06-14	SKU0013	Project	1
SO0001056	2024-06-14	SKU0003	E-Store	2
SO0001057	2024-06-14	SKU0011	Shopee	1
SO0001058	2024-06-14	SKU0017	TikTok	2
SO0001059	2024-06-14	SKU0024	E-Store	5
SO0001060	2024-06-14	SKU0002	Shopee	3
SO0001061	2024-06-14	SKU0001	Lazada	1
SO0001062	2024-06-15	SKU0016	Shopee	1
SO0001063	2024-06-15	SKU0023	TikTok	2
SO0001064	2024-06-15	SKU0017	Shopee	2
SO0001065	2024-06-15	SKU0029	Lazada	1
SO0001066	2024-06-16	SKU0025	Shopee	2
SO0001067	2024-06-16	SKU0013	E-Store	5
SO0001068	2024-06-16	SKU0026	Shopee	1
SO0001069	2024-06-16	SKU0014	Lazada	2
SO0001070	2024-06-16	SKU0016	Lazada	1
SO0001071	2024-06-16	SKU0020	Lazada	1
SO0001072	2024-06-17	SKU0014	Shopee	2
SO0001073	2024-06-17	SKU0013	Shopee	3
SO0001074	2024-06-17	SKU0002	Shopee	4
SO0001075	2024-06-17	SKU0017	Lazada	3
SO0001076	2024-06-17	SKU0003	Lazada	1
SO0001077	2024-06-17	SKU0029	E-Store	1
SO0001078	2024-06-17	SKU0027	TikTok	2
SO0001079	2024-06-17	SKU0028	E-Store	2
SO0001080	2024-06-18	SKU0015	Shopee	4
SO0001081	2024-06-18	SKU0023	Lazada	1
SO0001082	2024-06-18	SKU0030	Shopee	3
SO0001083	2024-06-18	SKU0013	Lazada	2
SO0001084	2024-06-18	SKU0002	Lazada	2
SO0001085	2024-06-18	SKU0008	Shopee	1
SO0001086	2024-06-18	SKU0017	Lazada	5
SO0001087	2024-06-19	SKU0024	Shopee	5
SO0001088	2024-06-19	SKU0021	TikTok	1
SO0001089	2024-06-19	SKU0023	TikTok	1
SO0001090	2024-06-19	SKU0001	Shopee	1
SO0001091	2024-06-19	SKU0009	Project	2
SO0001092	2024-06-19	SKU0030	E-Store	1
SO0001093	2024-06-19	SKU0020	Project	3
SO0001094	2024-06-19	SKU0012	Project	2
SO0001095	2024-06-20	SKU0017	Project	4
SO0001096	2024-06-20	SKU0016	Project	2
SO0001097	2024-06-20	SKU0018	Lazada	2
SO0001098	2024-06-20	SKU0023	Project	4
SO0001099	2024-06-20	SKU0008	Shopee	3
SO0001100	2024-06-20	SKU0026	Shopee	1
SO0001101	2024-06-20	SKU0029	Shopee	2
SO0001102	2024-06-20	SKU0002	Shopee	3
SO0001103	2024-06-20	SKU0003	Shopee	1
SO0001104	2024-06-21	SKU0011	Shopee	5
SO0001105	2024-06-21	SKU0014	TikTok	1
SO0001106	2024-06-21	SKU0025	E-Store	1
SO0001107	2024-06-21	SKU0024	Project	6
SO0001108	2024-06-21	SKU0008	E-Store	2
SO0001109	2024-06-21	SKU0029	TikTok	2
SO0001110	2024-06-22	SKU0025	Shopee	5
SO0001111	2024-06-22	SKU0001	E-Store	2
SO0001112	2024-06-22	SKU0023	Project	2
SO0001113	2024-06-22	SKU0021	TikTok	3
SO0001114	2024-06-22	SKU0028	Lazada	3
SO0001115	2024-06-22	SKU0002	Lazada	3
SO0001116	2024-06-23	SKU0003	Lazada	6
SO0001117	2024-06-23	SKU0002	E-Store	3
SO0001118	2024-06-23	SKU0017	Project	6
SO0001119	2024-06-23	SKU0022	Lazada	1
SO0001120	2024-06-23	SKU0027	E-Store	1
SO0001121	2024-06-23	SKU0004	Lazada	1
SO0001122	2024-06-23	SKU0009	Lazada	1
SO0001123	2024-06-23	SKU0001	Shopee	1
SO0001124	2024-06-23	SKU0023	Shopee	1
SO0001125	2024-06-24	SKU0011	E-Store	1
SO0001126	2024-06-24	SKU0010	Shopee	3
SO0001127	2024-06-24	SKU0002	TikTok	3
SO0001128	2024-06-24	SKU0020	Shopee	1
SO0001129	2024-06-24	SKU0023	Shopee	2
SO0001130	2024-06-24	SKU0015	E-Store	2
SO0001131	2024-06-24	SKU0024	Project	5
SO0001132	2024-06-24	SKU0029	TikTok	6
SO0001133	2024-06-24	SKU0016	Shopee	1
SO0001134	2024-06-24	SKU0025	Shopee	4
SO0001135	2024-06-25	SKU0007	Lazada	1
SO0001136	2024-06-25	SKU0015	Lazada	1
SO0001137	2024-06-25	SKU0027	Lazada	1
SO0001138	2024-06-25	SKU0005	Lazada	2
SO0001139	2024-06-25	SKU0021	Project	1
SO0001140	2024-06-25	SKU0001	Project	2
SO0001141	2024-06-25	SKU0013	E-Store	3
SO0001142	2024-06-25	SKU0006	Shopee	1
SO0001143	2024-06-26	SKU0002	Project	2
SO0001144	2024-06-26	SKU0024	Lazada	2
SO0001145	2024-06-26	SKU0005	Shopee	2
SO0001146	2024-06-26	SKU0010	E-Store	1
SO0001147	2024-06-27	SKU0002	Project	5
SO0001148	2024-06-27	SKU0027	E-Store	2
SO0001149	2024-06-27	SKU0006	TikTok	1
SO0001150	2024-06-27	SKU0028	E-Store	3
SO0001151	2024-06-27	SKU0030	Shopee	2
SO0001152	2024-06-27	SKU0005	E-Store	4
SO0001153	2024-06-27	SKU0010	Shopee	2
SO0001154	2024-06-27	SKU0016	TikTok	2
SO0001155	2024-06-27	SKU0023	E-Store	1
SO0001156	2024-06-28	SKU0026	Shopee	1
SO0001157	2024-06-28	SKU0021	E-Store	2
SO0001158	2024-06-28	SKU0010	Shopee	3
SO0001159	2024-06-28	SKU0022	Project	1
SO0001160	2024-06-29	SKU0004	Lazada	1
SO0001161	2024-06-29	SKU0010	E-Store	3
SO0001162	2024-06-29	SKU0008	E-Store	1
SO0001163	2024-06-30	SKU0007	Lazada	1
SO0001164	2024-06-30	SKU0026	Shopee	1
SO0001165	2024-06-30	SKU0011	TikTok	1
SO0001166	2024-06-30	SKU0028	TikTok	4
SO0001167	2024-06-30	SKU0015	Project	1
SO0001168	2024-06-30	SKU0020	TikTok	2
SO0001169	2024-07-01	SKU0010	Lazada	1
SO0001170	2024-07-01	SKU0017	TikTok	2
SO0001171	2024-07-01	SKU0002	TikTok	2
SO0001172	2024-07-01	SKU0024	Lazada	1
SO0001173	2024-07-01	SKU0029	E-Store	4
SO0001174	2024-07-01	SKU0013	Shopee	3
SO0001175	2024-07-01	SKU0022	E-Store	1
SO0001176	2024-07-01	SKU0021	Lazada	1
SO0001177	2024-07-01	SKU0009	Shopee	2
SO0001178	2024-07-01	SKU0025	TikTok	4
SO0001179	2024-07-02	SKU0027	TikTok	3
SO0001180	2024-07-02	SKU0013	Lazada	1
SO0001181	2024-07-02	SKU0007	Project	2
SO0001182	2024-07-02	SKU0003	Shopee	1
SO0001183	2024-07-02	SKU0005	Lazada	3
SO0001184	2024-07-02	SKU0015	E-Store	1
SO0001185	2024-07-02	SKU0021	E-Store	1
SO0001186	2024-07-03	SKU0002	Lazada	2
SO0001187	2024-07-03	SKU0005	Lazada	3
SO0001188	2024-07-03	SKU0015	E-Store	2
SO0001189	2024-07-03	SKU0028	TikTok	4
SO0001190	2024-07-03	SKU0012	E-Store	3
SO0001191	2024-07-03	SKU0003	TikTok	3
SO0001192	2024-07-03	SKU0013	Shopee	3
SO0001193	2024-07-03	SKU0018	Shopee	3
SO0001194	2024-07-03	SKU0026	Project	2
SO0001195	2024-07-04	SKU0002	Lazada	1
SO0001196	2024-07-04	SKU0023	TikTok	3
SO0001197	2024-07-04	SKU0011	TikTok	1
SO0001198	2024-07-04	SKU0013	Lazada	3
SO0001199	2024-07-04	SKU0029	Shopee	5
SO0001200	2024-07-05	SKU0017	Shopee	4
SO0001201	2024-07-05	SKU0009	TikTok	1
SO0001202	2024-07-05	SKU0018	E-Store	3
SO0001203	2024-07-05	SKU0007	TikTok	2
SO0001204	2024-07-05	SKU0028	TikTok	2
SO0001205	2024-07-06	SKU0012	Project	1
SO0001206	2024-07-06	SKU0009	E-Store	1
SO0001207	2024-07-06	SKU0027	E-Store	2
SO0001208	2024-07-06	SKU0021	Lazada	2
SO0001209	2024-07-06	SKU0018	Shopee	3
SO0001210	2024-07-06	SKU0023	Project	2
SO0001211	2024-07-06	SKU0004	Lazada	1
SO0001212	2024-07-06	SKU0026	TikTok	1
SO0001213	2024-07-06	SKU0010	E-Store	1
SO0001214	2024-07-06	SKU0022	E-Store	1
SO0001215	2024-07-06	SKU0016	E-Store	1
SO0001216	2024-07-06	SKU0001	TikTok	1
SO0001217	2024-07-07	SKU0013	Shopee	4
SO0001218	2024-07-07	SKU0003	Shopee	4
SO0001219	2024-07-07	SKU0014	E-Store	2
SO0001220	2024-07-07	SKU0015	Lazada	1
SO0001221	2024-07-07	SKU0022	E-Store	3
SO0001222	2024-07-07	SKU0011	E-Store	3
SO0001223	2024-07-07	SKU0030	E-Store	4
SO0001224	2024-07-08	SKU0009	E-Store	1
SO0001225	2024-07-08	SKU0015	Shopee	1
SO0001226	2024-07-08	SKU0011	Lazada	3
SO0001227	2024-07-08	SKU0012	Shopee	1
SO0001228	2024-07-08	SKU0027	Lazada	2
SO0001229	2024-07-08	SKU0029	E-Store	4
SO0001230	2024-07-08	SKU0001	Lazada	3
SO0001231	2024-07-09	SKU0010	E-Store	2
SO0001232	2024-07-09	SKU0026	Lazada	3
SO0001233	2024-07-09	SKU0003	E-Store	5
SO0001234	2024-07-09	SKU0011	Lazada	1
SO0001235	2024-07-09	SKU0008	E-Store	1
SO0001236	2024-07-09	SKU0018	E-Store	1
SO0001237	2024-07-09	SKU0021	TikTok	1
SO0001238	2024-07-10	SKU0022	Shopee	5
SO0001239	2024-07-10	SKU0028	Shopee	1
SO0001240	2024-07-10	SKU0007	E-Store	1
SO0001241	2024-07-10	SKU0026	Lazada	1
SO0001242	2024-07-10	SKU0021	Shopee	1
SO0001243	2024-07-10	SKU0011	TikTok	4
SO0001244	2024-07-10	SKU0016	Shopee	2
SO0001245	2024-07-11	SKU0014	Project	1
SO0001246	2024-07-11	SKU0020	E-Store	1
SO0001247	2024-07-11	SKU0001	Project	1
SO0001248	2024-07-11	SKU0030	Lazada	1
SO0001249	2024-07-11	SKU0009	E-Store	2
SO0001250	2024-07-11	SKU0028	Lazada	1
SO0001251	2024-07-12	SKU0013	Lazada	4
SO0001252	2024-07-12	SKU0002	TikTok	3
SO0001253	2024-07-12	SKU0028	Lazada	3
SO0001254	2024-07-12	SKU0008	TikTok	2
SO0001255	2024-07-12	SKU0024	Shopee	1
SO0001256	2024-07-13	SKU0029	Lazada	1
SO0001257	2024-07-13	SKU0028	Project	1
SO0001258	2024-07-13	SKU0002	TikTok	3
SO0001259	2024-07-13	SKU0017	E-Store	3
SO0001260	2024-07-14	SKU0009	E-Store	1
SO0001261	2024-07-14	SKU0020	E-Store	4
SO0001262	2024-07-14	SKU0011	E-Store	4
SO0001263	2024-07-14	SKU0017	Shopee	1
SO0001264	2024-07-14	SKU0030	Shopee	1
SO0001265	2024-07-15	SKU0023	E-Store	2
SO0001266	2024-07-15	SKU0027	E-Store	1
SO0001267	2024-07-15	SKU0025	E-Store	2
SO0001268	2024-07-15	SKU0006	Lazada	1
SO0001269	2024-07-15	SKU0017	Lazada	2
SO0001270	2024-07-15	SKU0008	E-Store	2
SO0001271	2024-07-15	SKU0015	TikTok	2
SO0001272	2024-07-15	SKU0030	Shopee	1
SO0001273	2024-07-15	SKU0002	E-Store	6
SO0001274	2024-07-16	SKU0020	E-Store	1
SO0001275	2024-07-16	SKU0024	E-Store	3
SO0001276	2024-07-16	SKU0029	E-Store	5
SO0001277	2024-07-16	SKU0027	TikTok	2
SO0001278	2024-07-17	SKU0017	Lazada	5
SO0001279	2024-07-17	SKU0025	E-Store	2
SO0001280	2024-07-17	SKU0005	E-Store	2
SO0001281	2024-07-17	SKU0006	Shopee	1
SO0001282	2024-07-17	SKU0019	Project	1
SO0001283	2024-07-17	SKU0020	Lazada	2
SO0001284	2024-07-17	SKU0018	Shopee	3
SO0001285	2024-07-17	SKU0008	Project	1
SO0001286	2024-07-17	SKU0012	Shopee	2
SO0001287	2024-07-18	SKU0026	Lazada	3
SO0001288	2024-07-18	SKU0004	Shopee	2
SO0001289	2024-07-18	SKU0001	E-Store	1
SO0001290	2024-07-18	SKU0027	Shopee	1
SO0001291	2024-07-18	SKU0013	E-Store	1
SO0001292	2024-07-18	SKU0010	Shopee	1
SO0001293	2024-07-19	SKU0029	Lazada	3
SO0001294	2024-07-19	SKU0014	E-Store	2
SO0001295	2024-07-19	SKU0024	Lazada	3
SO0001296	2024-07-19	SKU0006	E-Store	2
SO0001297	2024-07-19	SKU0027	Project	1
SO0001298	2024-07-19	SKU0011	Shopee	6
SO0001299	2024-07-19	SKU0028	Project	1
SO0001300	2024-07-20	SKU0008	Shopee	1
SO0001301	2024-07-20	SKU0027	E-Store	1
SO0001302	2024-07-20	SKU0021	Lazada	3
SO0001303	2024-07-20	SKU0009	Shopee	1
SO0001304	2024-07-20	SKU0026	Lazada	1
SO0001305	2024-07-20	SKU0010	Lazada	3
SO0001306	2024-07-20	SKU0025	E-Store	4
SO0001307	2024-07-21	SKU0030	Shopee	1
SO0001308	2024-07-21	SKU0018	TikTok	2
SO0001309	2024-07-21	SKU0008	Lazada	3
SO0001310	2024-07-21	SKU0011	E-Store	2
SO0001311	2024-07-21	SKU0023	Lazada	2
SO0001312	2024-07-21	SKU0014	Shopee	1
SO0001313	2024-07-21	SKU0006	Shopee	3
SO0001314	2024-07-21	SKU0025	E-Store	1
SO0001315	2024-07-21	SKU0029	Project	3
SO0001316	2024-07-21	SKU0024	Project	3
SO0001317	2024-07-22	SKU0025	Shopee	3
SO0001318	2024-07-22	SKU0005	E-Store	1
SO0001319	2024-07-22	SKU0004	E-Store	1
SO0001320	2024-07-22	SKU0012	Lazada	1
SO0001321	2024-07-23	SKU0003	TikTok	3
SO0001322	2024-07-23	SKU0020	Project	5
SO0001323	2024-07-23	SKU0025	Project	4
SO0001324	2024-07-24	SKU0024	Project	4
SO0001325	2024-07-24	SKU0028	TikTok	2
SO0001326	2024-07-24	SKU0012	Lazada	1
SO0001327	2024-07-24	SKU0030	Project	2
SO0001328	2024-07-24	SKU0008	E-Store	1
SO0001329	2024-07-24	SKU0027	TikTok	1
SO0001330	2024-07-24	SKU0002	E-Store	2
SO0001331	2024-07-24	SKU0017	Shopee	2
SO0001332	2024-07-25	SKU0022	Shopee	3
SO0001333	2024-07-25	SKU0001	Shopee	1
SO0001334	2024-07-25	SKU0025	TikTok	4
SO0001335	2024-07-25	SKU0018	Shopee	3
SO0001336	2024-07-25	SKU0011	E-Store	1
SO0001337	2024-07-25	SKU0016	Shopee	2
SO0001338	2024-07-26	SKU0014	Shopee	2
SO0001339	2024-07-26	SKU0030	Lazada	1
SO0001340	2024-07-26	SKU0023	Shopee	3
SO0001341	2024-07-26	SKU0010	Project	2
SO0001342	2024-07-26	SKU0018	Project	1
SO0001343	2024-07-26	SKU0013	E-Store	4
SO0001344	2024-07-26	SKU0026	Project	2
SO0001345	2024-07-26	SKU0003	TikTok	5
SO0001346	2024-07-26	SKU0007	Lazada	2
SO0001347	2024-07-27	SKU0015	TikTok	2
SO0001348	2024-07-27	SKU0029	TikTok	5
SO0001349	2024-07-27	SKU0030	Lazada	1
SO0001350	2024-07-27	SKU0022	Shopee	2
SO0001351	2024-07-27	SKU0001	Project	1
SO0001352	2024-07-28	SKU0025	Shopee	5
SO0001353	2024-07-28	SKU0002	TikTok	3
SO0001354	2024-07-28	SKU0018	Lazada	1
SO0001355	2024-07-28	SKU0003	TikTok	1
SO0001356	2024-07-28	SKU0015	E-Store	2
SO0001357	2024-07-28	SKU0007	Project	1
SO0001358	2024-07-28	SKU0004	E-Store	1
SO0001359	2024-07-28	SKU0006	Shopee	1
SO0001360	2024-07-28	SKU0022	TikTok	3
SO0001361	2024-07-29	SKU0008	Shopee	2
SO0001362	2024-07-29	SKU0030	Shopee	1
SO0001363	2024-07-29	SKU0015	E-Store	1
SO0001364	2024-07-29	SKU0017	E-Store	1
SO0001365	2024-07-29	SKU0011	TikTok	4
SO0001366	2024-07-29	SKU0010	TikTok	2
SO0001367	2024-07-29	SKU0009	Lazada	1
SO0001368	2024-07-30	SKU0008	Project	2
SO0001369	2024-07-30	SKU0024	Lazada	3
SO0001370	2024-07-30	SKU0026	E-Store	2
SO0001371	2024-07-30	SKU0025	E-Store	2
SO0001372	2024-07-30	SKU0010	E-Store	3
SO0001373	2024-07-30	SKU0022	Lazada	4
SO0001374	2024-07-30	SKU0029	Shopee	1
SO0001375	2024-07-31	SKU0013	E-Store	1
SO0001376	2024-07-31	SKU0014	Project	1
SO0001377	2024-07-31	SKU0023	Shopee	3
SO0001378	2024-07-31	SKU0017	Project	4
SO0001379	2024-07-31	SKU0001	TikTok	1
SO0001380	2024-07-31	SKU0015	TikTok	2
SO0001381	2024-07-31	SKU0008	TikTok	2
SO0001382	2024-08-01	SKU0025	Lazada	2
SO0001383	2024-08-01	SKU0010	TikTok	1
SO0001384	2024-08-01	SKU0023	Lazada	2
SO0001385	2024-08-01	SKU0002	Shopee	2
SO0001386	2024-08-01	SKU0017	Lazada	4
SO0001387	2024-08-01	SKU0024	Shopee	1
SO0001388	2024-08-01	SKU0028	E-Store	2
SO0001389	2024-08-01	SKU0014	Shopee	1
SO0001390	2024-08-02	SKU0026	Shopee	5
SO0001391	2024-08-02	SKU0012	TikTok	2
SO0001392	2024-08-02	SKU0017	E-Store	2
SO0001393	2024-08-02	SKU0008	TikTok	1
SO0001394	2024-08-02	SKU0003	Lazada	2
SO0001395	2024-08-02	SKU0011	Lazada	1
SO0001396	2024-08-03	SKU0013	TikTok	3
SO0001397	2024-08-03	SKU0029	Shopee	1
SO0001398	2024-08-03	SKU0014	Project	2
SO0001399	2024-08-04	SKU0018	Shopee	1
SO0001400	2024-08-04	SKU0027	Shopee	1
SO0001401	2024-08-04	SKU0022	Project	3
SO0001402	2024-08-04	SKU0030	Shopee	3
SO0001403	2024-08-04	SKU0029	Lazada	2
SO0001404	2024-08-04	SKU0010	Lazada	1
SO0001405	2024-08-04	SKU0011	Lazada	2
SO0001406	2024-08-04	SKU0021	Shopee	1
SO0001407	2024-08-05	SKU0027	Shopee	3
SO0001408	2024-08-05	SKU0024	E-Store	4
SO0001409	2024-08-05	SKU0003	Shopee	2
SO0001410	2024-08-05	SKU0017	Shopee	5
SO0001411	2024-08-05	SKU0020	Shopee	1
SO0001412	2024-08-06	SKU0027	E-Store	5
SO0001413	2024-08-06	SKU0004	E-Store	1
SO0001414	2024-08-06	SKU0005	Project	5
SO0001415	2024-08-06	SKU0028	TikTok	5
SO0001416	2024-08-06	SKU0023	Shopee	1
SO0001417	2024-08-06	SKU0009	Shopee	1
SO0001418	2024-08-06	SKU0008	Project	1
SO0001419	2024-08-07	SKU0004	Project	1
SO0001420	2024-08-07	SKU0029	TikTok	2
SO0001421	2024-08-07	SKU0005	E-Store	2
SO0001422	2024-08-07	SKU0027	Lazada	1
SO0001423	2024-08-07	SKU0011	E-Store	1
SO0001424	2024-08-07	SKU0010	Shopee	1
SO0001425	2024-08-08	SKU0023	Shopee	3
SO0001426	2024-08-08	SKU0013	Shopee	3
SO0001427	2024-08-08	SKU0003	Shopee	1
SO0001428	2024-08-08	SKU0021	Lazada	2
SO0001429	2024-08-08	SKU0027	Lazada	1
SO0001430	2024-08-09	SKU0013	Lazada	3
SO0001431	2024-08-09	SKU0003	Shopee	3
SO0001432	2024-08-09	SKU0025	Project	3
SO0001433	2024-08-09	SKU0008	Shopee	1
SO0001434	2024-08-09	SKU0005	Lazada	4
SO0001435	2024-08-09	SKU0022	Shopee	4
SO0001436	2024-08-10	SKU0016	TikTok	1
SO0001437	2024-08-10	SKU0022	E-Store	2
SO0001438	2024-08-10	SKU0026	Shopee	1
SO0001439	2024-08-10	SKU0009	Shopee	1
SO0001440	2024-08-10	SKU0027	Shopee	1
SO0001441	2024-08-10	SKU0008	Shopee	1
SO0001442	2024-08-10	SKU0002	E-Store	4
SO0001443	2024-08-11	SKU0002	Lazada	4
SO0001444	2024-08-11	SKU0026	TikTok	1
SO0001445	2024-08-11	SKU0003	Shopee	6
SO0001446	2024-08-11	SKU0024	Project	2
SO0001447	2024-08-11	SKU0001	E-Store	3
SO0001448	2024-08-11	SKU0018	Project	2
SO0001449	2024-08-12	SKU0021	E-Store	1
SO0001450	2024-08-12	SKU0023	Lazada	3
SO0001451	2024-08-12	SKU0014	Lazada	1
SO0001452	2024-08-12	SKU0016	TikTok	2
SO0001453	2024-08-12	SKU0012	E-Store	5
SO0001454	2024-08-12	SKU0025	Shopee	5
SO0001455	2024-08-13	SKU0011	E-Store	2
SO0001456	2024-08-13	SKU0020	Lazada	1
SO0001457	2024-08-13	SKU0016	TikTok	1
SO0001458	2024-08-13	SKU0005	TikTok	1
SO0001459	2024-08-13	SKU0025	TikTok	4
SO0001460	2024-08-14	SKU0023	Project	2
SO0001461	2024-08-14	SKU0022	E-Store	3
SO0001462	2024-08-14	SKU0014	Shopee	2
SO0001463	2024-08-14	SKU0006	TikTok	1
SO0001464	2024-08-14	SKU0017	E-Store	6
SO0001465	2024-08-15	SKU0009	Lazada	2
SO0001466	2024-08-15	SKU0011	E-Store	1
SO0001467	2024-08-15	SKU0008	Project	1
SO0001468	2024-08-15	SKU0026	Lazada	1
SO0001469	2024-08-15	SKU0022	TikTok	5
SO0001470	2024-08-16	SKU0001	TikTok	1
SO0001471	2024-08-16	SKU0011	Shopee	1
SO0001472	2024-08-16	SKU0024	Shopee	5
SO0001473	2024-08-16	SKU0026	Project	5
SO0001474	2024-08-16	SKU0025	Lazada	3
SO0001475	2024-08-17	SKU0004	Shopee	1
SO0001476	2024-08-17	SKU0011	TikTok	3
SO0001477	2024-08-17	SKU0028	Project	1
SO0001478	2024-08-17	SKU0007	E-Store	3
SO0001479	2024-08-17	SKU0010	E-Store	2
SO0001480	2024-08-17	SKU0005	Project	4
SO0001481	2024-08-17	SKU0023	Lazada	2
SO0001482	2024-08-18	SKU0003	Shopee	3
SO0001483	2024-08-18	SKU0018	Lazada	1
SO0001484	2024-08-18	SKU0027	Shopee	3
SO0001485	2024-08-18	SKU0017	Project	4
SO0001486	2024-08-18	SKU0001	Shopee	2
SO0001487	2024-08-18	SKU0021	Project	3
SO0001488	2024-08-18	SKU0009	E-Store	3
SO0001489	2024-08-19	SKU0027	E-Store	1
SO0001490	2024-08-19	SKU0026	Shopee	2
SO0001491	2024-08-19	SKU0002	TikTok	2
SO0001492	2024-08-19	SKU0029	E-Store	1
SO0001493	2024-08-19	SKU0009	Project	1
SO0001494	2024-08-19	SKU0017	TikTok	2
SO0001495	2024-08-19	SKU0011	Lazada	4
SO0001496	2024-08-20	SKU0013	Shopee	1
SO0001497	2024-08-20	SKU0003	TikTok	3
SO0001498	2024-08-20	SKU0022	Lazada	2
SO0001499	2024-08-20	SKU0021	E-Store	1
SO0001500	2024-08-20	SKU0012	Shopee	1
SO0001501	2024-08-20	SKU0007	Shopee	1
SO0001502	2024-08-20	SKU0028	Project	4
SO0001503	2024-08-21	SKU0017	Project	4
SO0001504	2024-08-21	SKU0006	Project	4
SO0001505	2024-08-21	SKU0012	E-Store	2
SO0001506	2024-08-21	SKU0029	TikTok	1
SO0001507	2024-08-21	SKU0009	E-Store	1
SO0001508	2024-08-22	SKU0011	Project	3
SO0001509	2024-08-22	SKU0025	Shopee	7
SO0001510	2024-08-22	SKU0014	TikTok	2
SO0001511	2024-08-22	SKU0012	Lazada	2
SO0001512	2024-08-22	SKU0026	Shopee	4
SO0001513	2024-08-23	SKU0002	Shopee	3
SO0001514	2024-08-23	SKU0010	Lazada	2
SO0001515	2024-08-23	SKU0012	Shopee	2
SO0001516	2024-08-23	SKU0022	Shopee	4
SO0001517	2024-08-23	SKU0029	E-Store	1
SO0001518	2024-08-23	SKU0001	Lazada	3
SO0001519	2024-08-23	SKU0024	Lazada	4
SO0001520	2024-08-24	SKU0030	TikTok	1
SO0001521	2024-08-24	SKU0010	Project	2
SO0001522	2024-08-24	SKU0026	E-Store	3
SO0001523	2024-08-24	SKU0006	Shopee	1
SO0001524	2024-08-24	SKU0029	TikTok	6
SO0001525	2024-08-25	SKU0023	Shopee	2
SO0001526	2024-08-25	SKU0017	Shopee	2
SO0001527	2024-08-25	SKU0028	TikTok	2
SO0001528	2024-08-25	SKU0030	TikTok	3
SO0001529	2024-08-25	SKU0020	Shopee	2
SO0001530	2024-08-26	SKU0025	E-Store	2
SO0001531	2024-08-26	SKU0008	Shopee	2
SO0001532	2024-08-26	SKU0030	Project	1
SO0001533	2024-08-26	SKU0003	E-Store	1
SO0001534	2024-08-26	SKU0002	TikTok	1
SO0001535	2024-08-26	SKU0001	Shopee	2
SO0001536	2024-08-26	SKU0021	TikTok	1
SO0001537	2024-08-26	SKU0028	E-Store	3
SO0001538	2024-08-26	SKU0013	TikTok	1
SO0001539	2024-08-26	SKU0026	Shopee	3
SO0001540	2024-08-27	SKU0030	Project	1
SO0001541	2024-08-27	SKU0007	E-Store	1
SO0001542	2024-08-27	SKU0002	Lazada	3
SO0001543	2024-08-27	SKU0026	Project	3
SO0001544	2024-08-27	SKU0003	E-Store	1
SO0001545	2024-08-27	SKU0011	Shopee	5
SO0001546	2024-08-27	SKU0022	Shopee	1
SO0001547	2024-08-28	SKU0015	Lazada	2
SO0001548	2024-08-28	SKU0023	Shopee	5
SO0001549	2024-08-28	SKU0001	Project	3
SO0001550	2024-08-28	SKU0024	E-Store	2
SO0001551	2024-08-28	SKU0005	Shopee	3
SO0001552	2024-08-29	SKU0016	E-Store	1
SO0001553	2024-08-29	SKU0027	Project	1
SO0001554	2024-08-29	SKU0024	Project	2
SO0001555	2024-08-29	SKU0009	E-Store	4
SO0001556	2024-08-29	SKU0022	Shopee	3
SO0001557	2024-08-29	SKU0005	E-Store	4
SO0001558	2024-08-30	SKU0012	Shopee	1
SO0001559	2024-08-30	SKU0022	TikTok	1
SO0001560	2024-08-30	SKU0024	Project	3
SO0001561	2024-08-30	SKU0020	Shopee	3
SO0001562	2024-08-30	SKU0014	Shopee	2
SO0001563	2024-08-30	SKU0003	E-Store	1
SO0001564	2024-08-30	SKU0029	E-Store	4
SO0001565	2024-08-30	SKU0001	Shopee	1
SO0001566	2024-08-30	SKU0006	Lazada	1
SO0001567	2024-08-30	SKU0013	Shopee	2
SO0001568	2024-08-31	SKU0005	Lazada	5
SO0001569	2024-08-31	SKU0001	TikTok	3
SO0001570	2024-08-31	SKU0028	Project	2
SO0001571	2024-08-31	SKU0014	Lazada	1
SO0001572	2024-08-31	SKU0018	TikTok	1
SO0001573	2024-08-31	SKU0016	Project	1
SO0001574	2024-08-31	SKU0010	TikTok	2
SO0001575	2024-08-31	SKU0009	Shopee	3
SO0001576	2024-09-01	SKU0006	Lazada	1
SO0001577	2024-09-02	SKU0022	Shopee	3
SO0001578	2024-09-02	SKU0002	TikTok	2
SO0001579	2024-09-02	SKU0016	Shopee	3
SO0001580	2024-09-02	SKU0028	E-Store	1
SO0001581	2024-09-02	SKU0008	Shopee	1
SO0001582	2024-09-02	SKU0013	TikTok	5
SO0001583	2024-09-03	SKU0014	Lazada	2
SO0001584	2024-09-03	SKU0028	TikTok	2
SO0001585	2024-09-03	SKU0022	Shopee	1
SO0001586	2024-09-03	SKU0027	TikTok	2
SO0001587	2024-09-03	SKU0025	E-Store	1
SO0001588	2024-09-03	SKU0002	Project	1
SO0001589	2024-09-04	SKU0024	Lazada	3
SO0001590	2024-09-04	SKU0002	Lazada	1
SO0001591	2024-09-04	SKU0011	E-Store	4
SO0001592	2024-09-04	SKU0022	E-Store	1
SO0001593	2024-09-04	SKU0029	Lazada	6
SO0001594	2024-09-04	SKU0003	Project	4
SO0001595	2024-09-04	SKU0026	Shopee	2
SO0001596	2024-09-05	SKU0011	TikTok	2
SO0001597	2024-09-05	SKU0017	Project	2
SO0001598	2024-09-05	SKU0012	E-Store	1
SO0001599	2024-09-05	SKU0025	Project	2
SO0001600	2024-09-05	SKU0006	Project	2
SO0001601	2024-09-05	SKU0022	E-Store	2
SO0001602	2024-09-05	SKU0030	E-Store	2
SO0001603	2024-09-05	SKU0008	Shopee	2
SO0001604	2024-09-05	SKU0029	Shopee	1
SO0001605	2024-09-05	SKU0005	E-Store	2
SO0001606	2024-09-06	SKU0023	Project	1
SO0001607	2024-09-06	SKU0006	TikTok	1
SO0001608	2024-09-06	SKU0013	E-Store	1
SO0001609	2024-09-06	SKU0002	Lazada	5
SO0001610	2024-09-06	SKU0017	TikTok	2
SO0001611	2024-09-06	SKU0001	TikTok	2
SO0001612	2024-09-06	SKU0010	Project	1
SO0001613	2024-09-06	SKU0030	TikTok	1
SO0001614	2024-09-06	SKU0028	Lazada	1
SO0001615	2024-09-06	SKU0018	Lazada	1
SO0001616	2024-09-07	SKU0026	Lazada	1
SO0001617	2024-09-07	SKU0011	TikTok	2
SO0001618	2024-09-07	SKU0002	Shopee	3
SO0001619	2024-09-07	SKU0003	E-Store	2
SO0001620	2024-09-07	SKU0013	Shopee	5
SO0001621	2024-09-07	SKU0001	Shopee	3
SO0001622	2024-09-07	SKU0005	TikTok	3
SO0001623	2024-09-07	SKU0016	E-Store	1
SO0001624	2024-09-07	SKU0029	Lazada	1
SO0001625	2024-09-08	SKU0024	E-Store	1
SO0001626	2024-09-08	SKU0023	Project	2
SO0001627	2024-09-08	SKU0013	Shopee	3
SO0001628	2024-09-08	SKU0022	Shopee	5
SO0001629	2024-09-08	SKU0015	TikTok	1
SO0001630	2024-09-08	SKU0026	E-Store	3
SO0001631	2024-09-08	SKU0003	Lazada	5
SO0001632	2024-09-09	SKU0026	Lazada	3
SO0001633	2024-09-09	SKU0010	TikTok	1
SO0001634	2024-09-09	SKU0011	TikTok	1
SO0001635	2024-09-09	SKU0013	E-Store	2
SO0001636	2024-09-10	SKU0015	TikTok	1
SO0001637	2024-09-10	SKU0023	TikTok	2
SO0001638	2024-09-10	SKU0010	E-Store	2
SO0001639	2024-09-10	SKU0026	Project	1
SO0001640	2024-09-10	SKU0009	Shopee	1
SO0001641	2024-09-11	SKU0013	Lazada	3
SO0001642	2024-09-11	SKU0014	Project	1
SO0001643	2024-09-11	SKU0028	TikTok	3
SO0001644	2024-09-11	SKU0001	Lazada	2
SO0001645	2024-09-11	SKU0026	Lazada	1
SO0001646	2024-09-12	SKU0003	Shopee	4
SO0001647	2024-09-12	SKU0020	Lazada	1
SO0001648	2024-09-12	SKU0012	Shopee	1
SO0001649	2024-09-12	SKU0029	TikTok	4
SO0001650	2024-09-12	SKU0026	Project	5
SO0001651	2024-09-12	SKU0010	TikTok	1
SO0001652	2024-09-13	SKU0010	TikTok	1
SO0001653	2024-09-13	SKU0023	TikTok	2
SO0001654	2024-09-13	SKU0013	Lazada	3
SO0001655	2024-09-13	SKU0015	Project	4
SO0001656	2024-09-14	SKU0003	Shopee	1
SO0001657	2024-09-14	SKU0008	Project	1
SO0001658	2024-09-14	SKU0024	TikTok	4
SO0001659	2024-09-14	SKU0030	E-Store	2
SO0001660	2024-09-14	SKU0014	E-Store	2
SO0001661	2024-09-15	SKU0027	Shopee	2
SO0001662	2024-09-15	SKU0026	Shopee	2
SO0001663	2024-09-15	SKU0024	Project	4
SO0001664	2024-09-15	SKU0028	Shopee	1
SO0001665	2024-09-15	SKU0025	E-Store	5
SO0001666	2024-09-15	SKU0005	Shopee	3
SO0001667	2024-09-15	SKU0023	Lazada	1
SO0001668	2024-09-15	SKU0008	Lazada	1
SO0001669	2024-09-16	SKU0022	E-Store	5
SO0001670	2024-09-16	SKU0016	Shopee	1
SO0001671	2024-09-16	SKU0015	E-Store	1
SO0001672	2024-09-16	SKU0001	Project	2
SO0001673	2024-09-16	SKU0017	E-Store	5
SO0001674	2024-09-17	SKU0013	TikTok	4
SO0001675	2024-09-17	SKU0020	E-Store	2
SO0001676	2024-09-17	SKU0023	TikTok	3
SO0001677	2024-09-17	SKU0017	Lazada	6
SO0001678	2024-09-17	SKU0011	Shopee	4
SO0001679	2024-09-17	SKU0025	Project	1
SO0001680	2024-09-17	SKU0014	Shopee	2
SO0001681	2024-09-18	SKU0008	TikTok	1
SO0001682	2024-09-18	SKU0025	Shopee	3
SO0001683	2024-09-18	SKU0029	E-Store	2
SO0001684	2024-09-18	SKU0003	Lazada	3
SO0001685	2024-09-18	SKU0013	E-Store	3
SO0001686	2024-09-18	SKU0011	Lazada	4
SO0001687	2024-09-19	SKU0025	Shopee	3
SO0001688	2024-09-19	SKU0013	Project	2
SO0001689	2024-09-19	SKU0020	TikTok	1
SO0001690	2024-09-19	SKU0012	Lazada	1
SO0001691	2024-09-19	SKU0018	Project	2
SO0001692	2024-09-19	SKU0011	TikTok	3
SO0001693	2024-09-19	SKU0005	E-Store	5
SO0001694	2024-09-19	SKU0023	TikTok	5
SO0001695	2024-09-20	SKU0001	Shopee	2
SO0001696	2024-09-20	SKU0016	Shopee	4
SO0001697	2024-09-20	SKU0012	TikTok	3
SO0001698	2024-09-20	SKU0003	Lazada	2
SO0001699	2024-09-20	SKU0018	Lazada	1
SO0001700	2024-09-20	SKU0011	Project	6
SO0001701	2024-09-20	SKU0022	Shopee	3
SO0001702	2024-09-20	SKU0013	Project	3
SO0001703	2024-09-20	SKU0025	E-Store	2
SO0001704	2024-09-20	SKU0009	E-Store	2
SO0001705	2024-09-21	SKU0010	Lazada	3
SO0001706	2024-09-21	SKU0020	Shopee	1
SO0001707	2024-09-21	SKU0015	Project	1
SO0001708	2024-09-21	SKU0021	Shopee	2
SO0001709	2024-09-21	SKU0005	Shopee	1
SO0001710	2024-09-21	SKU0024	TikTok	3
SO0001711	2024-09-21	SKU0011	Lazada	6
SO0001712	2024-09-21	SKU0028	E-Store	4
SO0001713	2024-09-22	SKU0029	TikTok	3
SO0001714	2024-09-22	SKU0005	E-Store	3
SO0001715	2024-09-22	SKU0008	E-Store	2
SO0001716	2024-09-22	SKU0002	Project	4
SO0001717	2024-09-22	SKU0006	Shopee	2
SO0001718	2024-09-22	SKU0010	Lazada	1
SO0001719	2024-09-22	SKU0014	E-Store	1
SO0001720	2024-09-22	SKU0013	Shopee	3
SO0001721	2024-09-23	SKU0010	TikTok	1
SO0001722	2024-09-23	SKU0017	Project	2
SO0001723	2024-09-23	SKU0012	Project	2
SO0001724	2024-09-23	SKU0020	E-Store	1
SO0001725	2024-09-23	SKU0016	E-Store	3
SO0001726	2024-09-24	SKU0012	TikTok	4
SO0001727	2024-09-24	SKU0020	Shopee	1
SO0001728	2024-09-24	SKU0017	TikTok	6
SO0001729	2024-09-24	SKU0015	Shopee	1
SO0001730	2024-09-24	SKU0008	Shopee	1
SO0001731	2024-09-24	SKU0025	TikTok	1
SO0001732	2024-09-24	SKU0002	Project	4
SO0001733	2024-09-24	SKU0016	Project	2
SO0001734	2024-09-24	SKU0024	Lazada	3
SO0001735	2024-09-25	SKU0001	Project	1
SO0001736	2024-09-25	SKU0023	Project	6
SO0001737	2024-09-25	SKU0022	Shopee	3
SO0001738	2024-09-25	SKU0008	Lazada	2
SO0001739	2024-09-25	SKU0020	TikTok	1
SO0001740	2024-09-25	SKU0024	Shopee	4
SO0001741	2024-09-25	SKU0015	Lazada	1
SO0001742	2024-09-26	SKU0011	Lazada	2
SO0001743	2024-09-26	SKU0026	Shopee	1
SO0001744	2024-09-26	SKU0002	Lazada	1
SO0001745	2024-09-26	SKU0004	Shopee	1
SO0001746	2024-09-26	SKU0017	TikTok	2
SO0001747	2024-09-26	SKU0024	E-Store	3
SO0001748	2024-09-26	SKU0030	Shopee	1
SO0001749	2024-09-27	SKU0025	Project	2
SO0001750	2024-09-27	SKU0002	Lazada	3
SO0001751	2024-09-27	SKU0014	Project	2
SO0001752	2024-09-27	SKU0012	Shopee	1
SO0001753	2024-09-27	SKU0023	Project	4
SO0001754	2024-09-27	SKU0016	Lazada	1
SO0001755	2024-09-27	SKU0029	Shopee	2
SO0001756	2024-09-27	SKU0013	TikTok	1
SO0001757	2024-09-27	SKU0007	TikTok	2
SO0001758	2024-09-27	SKU0015	E-Store	1
SO0001759	2024-09-28	SKU0007	E-Store	1
SO0001760	2024-09-28	SKU0002	Lazada	2
SO0001761	2024-09-28	SKU0011	E-Store	1
SO0001762	2024-09-28	SKU0006	E-Store	1
SO0001763	2024-09-28	SKU0028	TikTok	2
SO0001764	2024-09-29	SKU0029	Shopee	6
SO0001765	2024-09-29	SKU0016	Shopee	1
SO0001766	2024-09-29	SKU0010	Lazada	2
SO0001767	2024-09-29	SKU0002	E-Store	1
SO0001768	2024-09-29	SKU0025	Project	3
SO0001769	2024-09-29	SKU0013	Project	1
SO0001770	2024-09-29	SKU0027	E-Store	1
SO0001771	2024-09-29	SKU0028	Lazada	8
SO0001772	2024-09-30	SKU0016	E-Store	2
SO0001773	2024-09-30	SKU0026	E-Store	1
SO0001774	2024-09-30	SKU0027	Shopee	2
SO0001775	2024-09-30	SKU0020	Shopee	2
SO0001776	2024-09-30	SKU0010	Lazada	3
SO0001777	2024-09-30	SKU0011	Shopee	2
SO0001778	2024-10-01	SKU0005	E-Store	2
SO0001779	2024-10-01	SKU0022	E-Store	3
SO0001780	2024-10-01	SKU0010	E-Store	3
SO0001781	2024-10-01	SKU0008	E-Store	1
SO0001782	2024-10-01	SKU0024	Lazada	4
SO0001783	2024-10-01	SKU0009	E-Store	4
SO0001784	2024-10-02	SKU0014	Project	2
SO0001785	2024-10-02	SKU0027	Lazada	3
SO0001786	2024-10-02	SKU0018	E-Store	2
SO0001787	2024-10-02	SKU0026	E-Store	2
SO0001788	2024-10-02	SKU0012	Lazada	2
SO0001789	2024-10-03	SKU0008	Lazada	1
SO0001790	2024-10-03	SKU0012	Shopee	1
SO0001791	2024-10-03	SKU0017	Lazada	2
SO0001792	2024-10-03	SKU0022	E-Store	3
SO0001793	2024-10-03	SKU0023	TikTok	3
SO0001794	2024-10-03	SKU0011	Project	3
SO0001795	2024-10-04	SKU0015	TikTok	1
SO0001796	2024-10-04	SKU0005	Shopee	1
SO0001797	2024-10-04	SKU0022	TikTok	2
SO0001798	2024-10-04	SKU0017	Shopee	4
SO0001799	2024-10-04	SKU0016	Lazada	1
SO0001800	2024-10-04	SKU0028	Shopee	1
SO0001801	2024-10-04	SKU0003	Lazada	2
SO0001802	2024-10-04	SKU0027	E-Store	1
SO0001803	2024-10-04	SKU0008	E-Store	2
SO0001804	2024-10-04	SKU0023	TikTok	2
SO0001805	2024-10-05	SKU0007	TikTok	1
SO0001806	2024-10-05	SKU0014	TikTok	1
SO0001807	2024-10-05	SKU0016	TikTok	1
SO0001808	2024-10-05	SKU0005	TikTok	2
SO0001809	2024-10-05	SKU0006	Lazada	2
SO0001810	2024-10-05	SKU0029	E-Store	2
SO0001811	2024-10-05	SKU0023	E-Store	2
SO0001812	2024-10-05	SKU0027	Project	2
SO0001813	2024-10-05	SKU0026	Project	4
SO0001814	2024-10-05	SKU0030	TikTok	2
SO0001815	2024-10-06	SKU0014	TikTok	2
SO0001816	2024-10-06	SKU0029	Shopee	1
SO0001817	2024-10-06	SKU0002	TikTok	1
SO0001818	2024-10-06	SKU0025	Shopee	3
SO0001819	2024-10-07	SKU0005	Lazada	1
SO0001820	2024-10-07	SKU0011	E-Store	4
SO0001821	2024-10-07	SKU0007	Shopee	1
SO0001822	2024-10-07	SKU0026	Project	3
SO0001823	2024-10-07	SKU0003	Shopee	4
SO0001824	2024-10-07	SKU0002	Project	2
SO0001825	2024-10-08	SKU0010	Lazada	2
SO0001826	2024-10-08	SKU0030	TikTok	2
SO0001827	2024-10-08	SKU0023	TikTok	1
SO0001828	2024-10-08	SKU0001	TikTok	1
SO0001829	2024-10-08	SKU0006	TikTok	1
SO0001830	2024-10-08	SKU0027	E-Store	1
SO0001831	2024-10-08	SKU0002	E-Store	2
SO0001832	2024-10-09	SKU0009	E-Store	2
SO0001833	2024-10-09	SKU0022	Lazada	6
SO0001834	2024-10-09	SKU0015	Shopee	1
SO0001835	2024-10-09	SKU0005	Lazada	1
SO0001836	2024-10-09	SKU0018	Lazada	1
SO0001837	2024-10-10	SKU0006	Shopee	2
SO0001838	2024-10-10	SKU0005	Lazada	2
SO0001839	2024-10-10	SKU0013	Lazada	2
SO0001840	2024-10-10	SKU0011	Shopee	3
SO0001841	2024-10-10	SKU0025	Shopee	1
SO0001842	2024-10-11	SKU0016	Lazada	2
SO0001843	2024-10-11	SKU0024	E-Store	4
SO0001844	2024-10-11	SKU0005	E-Store	2
SO0001845	2024-10-11	SKU0015	Shopee	1
SO0001846	2024-10-12	SKU0008	Lazada	1
SO0001847	2024-10-12	SKU0030	Project	1
SO0001848	2024-10-12	SKU0009	E-Store	2
SO0001849	2024-10-12	SKU0018	E-Store	1
SO0001850	2024-10-13	SKU0008	Project	3
SO0001851	2024-10-13	SKU0030	Shopee	4
SO0001852	2024-10-13	SKU0028	Project	1
SO0001853	2024-10-13	SKU0025	E-Store	2
SO0001854	2024-10-13	SKU0029	Project	1
SO0001855	2024-10-13	SKU0020	Lazada	2
SO0001856	2024-10-13	SKU0004	Lazada	1
SO0001857	2024-10-13	SKU0013	Lazada	2
SO0001858	2024-10-13	SKU0005	Lazada	5
SO0001859	2024-10-14	SKU0028	Project	4
SO0001860	2024-10-14	SKU0027	TikTok	1
SO0001861	2024-10-14	SKU0001	E-Store	2
SO0001862	2024-10-14	SKU0006	TikTok	1
SO0001863	2024-10-14	SKU0020	Shopee	1
SO0001864	2024-10-14	SKU0021	Project	2
SO0001865	2024-10-15	SKU0030	Shopee	1
SO0001866	2024-10-15	SKU0011	E-Store	3
SO0001867	2024-10-15	SKU0029	E-Store	1
SO0001868	2024-10-15	SKU0023	Lazada	1
SO0001869	2024-10-15	SKU0024	Shopee	3
SO0001870	2024-10-15	SKU0028	E-Store	1
SO0001871	2024-10-15	SKU0005	Project	1
SO0001872	2024-10-15	SKU0001	TikTok	3
SO0001873	2024-10-16	SKU0013	Lazada	3
SO0001874	2024-10-16	SKU0003	TikTok	2
SO0001875	2024-10-16	SKU0024	E-Store	2
SO0001876	2024-10-16	SKU0002	Lazada	4
SO0001877	2024-10-16	SKU0006	Project	1
SO0001878	2024-10-16	SKU0026	E-Store	4
SO0001879	2024-10-16	SKU0005	Lazada	1
SO0001880	2024-10-16	SKU0010	Project	2
SO0001881	2024-10-17	SKU0017	E-Store	3
SO0001882	2024-10-17	SKU0029	E-Store	1
SO0001883	2024-10-17	SKU0025	Lazada	1
SO0001884	2024-10-17	SKU0009	Project	1
SO0001885	2024-10-17	SKU0027	Lazada	1
SO0001886	2024-10-18	SKU0029	TikTok	1
SO0001887	2024-10-18	SKU0014	Project	1
SO0001888	2024-10-18	SKU0018	TikTok	3
SO0001889	2024-10-18	SKU0006	Shopee	1
SO0001890	2024-10-18	SKU0013	Lazada	2
SO0001891	2024-10-18	SKU0009	Shopee	2
SO0001892	2024-10-18	SKU0012	Shopee	1
SO0001893	2024-10-18	SKU0001	E-Store	2
SO0001894	2024-10-18	SKU0020	Lazada	1
SO0001895	2024-10-18	SKU0027	Shopee	3
SO0001896	2024-10-19	SKU0024	E-Store	3
SO0001897	2024-10-19	SKU0014	Lazada	3
SO0001898	2024-10-19	SKU0012	Project	2
SO0001899	2024-10-19	SKU0011	E-Store	4
SO0001900	2024-10-19	SKU0005	TikTok	3
SO0001901	2024-10-19	SKU0015	TikTok	1
SO0001902	2024-10-19	SKU0017	TikTok	3
SO0001903	2024-10-20	SKU0029	TikTok	1
SO0001904	2024-10-20	SKU0017	E-Store	4
SO0001905	2024-10-20	SKU0006	Project	4
SO0001906	2024-10-20	SKU0009	E-Store	1
SO0001907	2024-10-20	SKU0014	TikTok	2
SO0001908	2024-10-20	SKU0022	Shopee	3
SO0001909	2024-10-20	SKU0026	Lazada	4
SO0001910	2024-10-21	SKU0012	Lazada	2
SO0001911	2024-10-21	SKU0028	Shopee	2
SO0001912	2024-10-21	SKU0014	E-Store	1
SO0001913	2024-10-22	SKU0021	Project	1
SO0001914	2024-10-22	SKU0013	Project	3
SO0001915	2024-10-22	SKU0014	TikTok	1
SO0001916	2024-10-22	SKU0025	Project	3
SO0001917	2024-10-22	SKU0001	E-Store	4
SO0001918	2024-10-23	SKU0025	Project	4
SO0001919	2024-10-23	SKU0001	Lazada	2
SO0001920	2024-10-23	SKU0022	Shopee	1
SO0001921	2024-10-23	SKU0028	E-Store	3
SO0001922	2024-10-23	SKU0023	E-Store	1
SO0001923	2024-10-23	SKU0020	Shopee	2
SO0001924	2024-10-23	SKU0003	TikTok	3
SO0001925	2024-10-24	SKU0006	Lazada	4
SO0001926	2024-10-24	SKU0025	TikTok	2
SO0001927	2024-10-24	SKU0015	Shopee	2
SO0001928	2024-10-24	SKU0005	TikTok	2
SO0001929	2024-10-24	SKU0028	Lazada	5
SO0001930	2024-10-24	SKU0010	Project	1
SO0001931	2024-10-25	SKU0001	Lazada	1
SO0001932	2024-10-25	SKU0005	Shopee	2
SO0001933	2024-10-25	SKU0011	Project	1
SO0001934	2024-10-25	SKU0014	Shopee	2
SO0001935	2024-10-25	SKU0004	Lazada	2
SO0001936	2024-10-26	SKU0023	Lazada	3
SO0001937	2024-10-26	SKU0018	Project	2
SO0001938	2024-10-26	SKU0020	Shopee	1
SO0001939	2024-10-26	SKU0028	Shopee	6
SO0001940	2024-10-26	SKU0022	Shopee	2
SO0001941	2024-10-26	SKU0026	TikTok	3
SO0001942	2024-10-27	SKU0021	Lazada	1
SO0001943	2024-10-27	SKU0003	Project	3
SO0001944	2024-10-27	SKU0022	Lazada	2
SO0001945	2024-10-27	SKU0028	Shopee	3
SO0001946	2024-10-28	SKU0003	Shopee	1
SO0001947	2024-10-28	SKU0013	E-Store	4
SO0001948	2024-10-28	SKU0025	Lazada	1
SO0001949	2024-10-28	SKU0006	E-Store	2
SO0001950	2024-10-28	SKU0014	Lazada	1
SO0001951	2024-10-29	SKU0016	Shopee	2
SO0001952	2024-10-29	SKU0023	Shopee	2
SO0001953	2024-10-29	SKU0027	Lazada	1
SO0001954	2024-10-29	SKU0002	TikTok	4
SO0001955	2024-10-29	SKU0014	TikTok	2
SO0001956	2024-10-29	SKU0007	Lazada	1
SO0001957	2024-10-29	SKU0030	TikTok	2
SO0001958	2024-10-29	SKU0025	E-Store	1
SO0001959	2024-10-30	SKU0011	Shopee	1
SO0001960	2024-10-30	SKU0002	TikTok	2
SO0001961	2024-10-30	SKU0005	Lazada	4
SO0001962	2024-10-30	SKU0004	Shopee	2
SO0001963	2024-10-30	SKU0022	TikTok	3
SO0001964	2024-10-30	SKU0015	Lazada	1
SO0001965	2024-10-30	SKU0025	Lazada	2
SO0001966	2024-10-30	SKU0008	E-Store	1
SO0001967	2024-10-30	SKU0014	Shopee	1
SO0001968	2024-10-30	SKU0012	Shopee	1
SO0001969	2024-10-31	SKU0006	Lazada	1
SO0001970	2024-10-31	SKU0027	Lazada	1
SO0001971	2024-10-31	SKU0013	E-Store	5
SO0001972	2024-10-31	SKU0023	Lazada	1
SO0001973	2024-10-31	SKU0003	Lazada	6
SO0001974	2024-10-31	SKU0001	Lazada	2
SO0001975	2024-10-31	SKU0002	Shopee	2
SO0001976	2024-10-31	SKU0014	TikTok	3
SO0001977	2024-10-31	SKU0026	E-Store	2
SO0001978	2024-11-01	SKU0025	Shopee	5
SO0001979	2024-11-01	SKU0021	Shopee	1
SO0001980	2024-11-01	SKU0023	E-Store	3
SO0001981	2024-11-01	SKU0007	Shopee	1
SO0001982	2024-11-01	SKU0005	TikTok	1
SO0001983	2024-11-02	SKU0013	Project	2
SO0001984	2024-11-02	SKU0004	Shopee	1
SO0001985	2024-11-02	SKU0008	Lazada	3
SO0001986	2024-11-02	SKU0003	Project	1
SO0001987	2024-11-02	SKU0018	TikTok	2
SO0001988	2024-11-02	SKU0017	Project	6
SO0001989	2024-11-03	SKU0026	Shopee	5
SO0001990	2024-11-03	SKU0006	Shopee	3
SO0001991	2024-11-03	SKU0002	TikTok	3
SO0001992	2024-11-03	SKU0024	TikTok	1
SO0001993	2024-11-03	SKU0019	TikTok	1
SO0001994	2024-11-03	SKU0011	Shopee	3
SO0001995	2024-11-03	SKU0001	Shopee	2
SO0001996	2024-11-04	SKU0014	Shopee	3
SO0001997	2024-11-04	SKU0024	E-Store	1
SO0001998	2024-11-04	SKU0028	Shopee	2
SO0001999	2024-11-04	SKU0006	Project	2
SO0002000	2024-11-04	SKU0004	Shopee	1
SO0002001	2024-11-05	SKU0028	E-Store	3
SO0002002	2024-11-05	SKU0002	Shopee	4
SO0002003	2024-11-05	SKU0025	Shopee	6
SO0002004	2024-11-05	SKU0006	Lazada	1
SO0002005	2024-11-05	SKU0018	Lazada	1
SO0002006	2024-11-05	SKU0026	Project	2
SO0002007	2024-11-05	SKU0012	Shopee	1
SO0002008	2024-11-06	SKU0029	TikTok	3
SO0002009	2024-11-06	SKU0003	Shopee	4
SO0002010	2024-11-06	SKU0022	E-Store	3
SO0002011	2024-11-06	SKU0020	Shopee	1
SO0002012	2024-11-06	SKU0014	Shopee	4
SO0002013	2024-11-07	SKU0001	Project	4
SO0002014	2024-11-07	SKU0005	Shopee	3
SO0002015	2024-11-07	SKU0020	Shopee	2
SO0002016	2024-11-07	SKU0022	Lazada	2
SO0002017	2024-11-07	SKU0013	Shopee	2
SO0002018	2024-11-07	SKU0028	Shopee	6
SO0002019	2024-11-08	SKU0002	Lazada	1
SO0002020	2024-11-08	SKU0018	Lazada	1
SO0002021	2024-11-08	SKU0013	E-Store	6
SO0002022	2024-11-08	SKU0020	TikTok	2
SO0002023	2024-11-08	SKU0003	Shopee	4
SO0002024	2024-11-08	SKU0028	E-Store	4
SO0002025	2024-11-08	SKU0025	Project	5
SO0002026	2024-11-09	SKU0009	Lazada	1
SO0002027	2024-11-09	SKU0025	Shopee	1
SO0002028	2024-11-09	SKU0024	E-Store	7
SO0002029	2024-11-09	SKU0003	E-Store	3
SO0002030	2024-11-09	SKU0023	Lazada	5
SO0002031	2024-11-09	SKU0029	Lazada	1
SO0002032	2024-11-10	SKU0010	Lazada	3
SO0002033	2024-11-10	SKU0029	Shopee	1
SO0002034	2024-11-10	SKU0003	Project	4
SO0002035	2024-11-10	SKU0015	Lazada	1
SO0002036	2024-11-10	SKU0002	E-Store	3
SO0002037	2024-11-11	SKU0009	E-Store	2
SO0002038	2024-11-11	SKU0024	Shopee	1
SO0002039	2024-11-11	SKU0015	Shopee	1
SO0002040	2024-11-11	SKU0007	TikTok	1
SO0002041	2024-11-11	SKU0003	Lazada	2
SO0002042	2024-11-12	SKU0022	TikTok	4
SO0002043	2024-11-12	SKU0020	Lazada	2
SO0002044	2024-11-12	SKU0028	Shopee	1
SO0002045	2024-11-12	SKU0005	Shopee	8
SO0002046	2024-11-12	SKU0002	Lazada	4
SO0002047	2024-11-12	SKU0013	TikTok	6
SO0002048	2024-11-12	SKU0015	Project	1
SO0002049	2024-11-12	SKU0009	E-Store	2
SO0002050	2024-11-12	SKU0011	Lazada	7
SO0002051	2024-11-12	SKU0030	E-Store	2
SO0002052	2024-11-13	SKU0001	Lazada	2
SO0002053	2024-11-13	SKU0023	Project	1
SO0002054	2024-11-13	SKU0005	Shopee	2
SO0002055	2024-11-13	SKU0003	E-Store	3
SO0002056	2024-11-13	SKU0014	Project	1
SO0002057	2024-11-13	SKU0021	Project	1
SO0002058	2024-11-13	SKU0018	Lazada	1
SO0002059	2024-11-13	SKU0016	Shopee	1
SO0002060	2024-11-13	SKU0009	TikTok	1
SO0002061	2024-11-14	SKU0017	TikTok	3
SO0002062	2024-11-14	SKU0007	Shopee	1
SO0002063	2024-11-14	SKU0022	Shopee	7
SO0002064	2024-11-14	SKU0029	TikTok	5
SO0002065	2024-11-15	SKU0005	Lazada	3
SO0002066	2024-11-15	SKU0028	E-Store	1
SO0002067	2024-11-15	SKU0026	Lazada	5
SO0002068	2024-11-15	SKU0013	Lazada	8
SO0002069	2024-11-15	SKU0018	E-Store	2
SO0002070	2024-11-16	SKU0009	Shopee	2
SO0002071	2024-11-16	SKU0005	Lazada	3
SO0002072	2024-11-16	SKU0029	Lazada	1
SO0002073	2024-11-16	SKU0008	Shopee	1
SO0002074	2024-11-16	SKU0027	Shopee	1
SO0002075	2024-11-16	SKU0023	Shopee	2
SO0002076	2024-11-16	SKU0017	Shopee	5
SO0002077	2024-11-16	SKU0024	Lazada	2
SO0002078	2024-11-16	SKU0016	Shopee	2
SO0002079	2024-11-17	SKU0007	Project	3
SO0002080	2024-11-17	SKU0005	Lazada	1
SO0002081	2024-11-17	SKU0029	E-Store	1
SO0002082	2024-11-17	SKU0004	Shopee	1
SO0002083	2024-11-17	SKU0025	Shopee	2
SO0002084	2024-11-17	SKU0016	Project	3
SO0002085	2024-11-18	SKU0009	TikTok	4
SO0002086	2024-11-18	SKU0002	Shopee	3
SO0002087	2024-11-18	SKU0013	E-Store	3
SO0002088	2024-11-18	SKU0026	TikTok	1
SO0002089	2024-11-18	SKU0005	Shopee	5
SO0002090	2024-11-18	SKU0030	TikTok	2
SO0002091	2024-11-18	SKU0017	Project	2
SO0002092	2024-11-18	SKU0008	Project	1
SO0002093	2024-11-19	SKU0005	Project	5
SO0002094	2024-11-19	SKU0017	Shopee	2
SO0002095	2024-11-19	SKU0029	Lazada	3
SO0002096	2024-11-19	SKU0014	E-Store	3
SO0002097	2024-11-19	SKU0009	TikTok	2
SO0002098	2024-11-19	SKU0020	Lazada	1
SO0002099	2024-11-20	SKU0013	TikTok	2
SO0002100	2024-11-20	SKU0026	Project	3
SO0002101	2024-11-20	SKU0004	Lazada	1
SO0002102	2024-11-20	SKU0022	Shopee	4
SO0002103	2024-11-20	SKU0018	Lazada	2
SO0002104	2024-11-20	SKU0023	TikTok	3
SO0002105	2024-11-20	SKU0005	Lazada	3
SO0002106	2024-11-20	SKU0030	Shopee	3
SO0002107	2024-11-20	SKU0014	Shopee	3
SO0002108	2024-11-20	SKU0001	Lazada	1
SO0002109	2024-11-20	SKU0016	TikTok	2
SO0002110	2024-11-21	SKU0028	Lazada	3
SO0002111	2024-11-21	SKU0004	E-Store	1
SO0002112	2024-11-21	SKU0007	Lazada	1
SO0002113	2024-11-21	SKU0025	Shopee	5
SO0002114	2024-11-21	SKU0012	Shopee	2
SO0002115	2024-11-21	SKU0022	Project	3
SO0002116	2024-11-21	SKU0026	E-Store	2
SO0002117	2024-11-21	SKU0015	TikTok	1
SO0002118	2024-11-21	SKU0002	Lazada	1
SO0002119	2024-11-22	SKU0025	Project	1
SO0002120	2024-11-22	SKU0013	TikTok	5
SO0002121	2024-11-22	SKU0007	Shopee	2
SO0002122	2024-11-22	SKU0011	TikTok	2
SO0002123	2024-11-22	SKU0006	Lazada	1
SO0002124	2024-11-22	SKU0012	TikTok	1
SO0002125	2024-11-23	SKU0014	Project	1
SO0002126	2024-11-23	SKU0002	Shopee	1
SO0002127	2024-11-23	SKU0016	Shopee	1
SO0002128	2024-11-23	SKU0011	E-Store	1
SO0002129	2024-11-23	SKU0022	Shopee	6
SO0002130	2024-11-23	SKU0008	TikTok	2
SO0002131	2024-11-23	SKU0010	Project	4
SO0002132	2024-11-24	SKU0024	Shopee	6
SO0002133	2024-11-24	SKU0002	TikTok	1
SO0002134	2024-11-24	SKU0013	Shopee	4
SO0002135	2024-11-24	SKU0016	E-Store	1
SO0002136	2024-11-24	SKU0009	Shopee	1
SO0002137	2024-11-24	SKU0005	Project	3
SO0002138	2024-11-24	SKU0011	Lazada	3
SO0002139	2024-11-25	SKU0009	E-Store	1
SO0002140	2024-11-25	SKU0017	Project	2
SO0002141	2024-11-25	SKU0023	E-Store	6
SO0002142	2024-11-26	SKU0019	E-Store	1
SO0002143	2024-11-26	SKU0008	TikTok	1
SO0002144	2024-11-26	SKU0025	E-Store	4
SO0002145	2024-11-26	SKU0028	Shopee	1
SO0002146	2024-11-26	SKU0023	TikTok	1
SO0002147	2024-11-26	SKU0003	Lazada	3
SO0002148	2024-11-27	SKU0020	E-Store	2
SO0002149	2024-11-27	SKU0029	E-Store	3
SO0002150	2024-11-27	SKU0023	Shopee	4
SO0002151	2024-11-27	SKU0001	Lazada	3
SO0002152	2024-11-27	SKU0009	Project	2
SO0002153	2024-11-27	SKU0025	TikTok	5
SO0002154	2024-11-27	SKU0012	TikTok	1
SO0002155	2024-11-27	SKU0028	E-Store	1
SO0002156	2024-11-27	SKU0024	E-Store	4
SO0002157	2024-11-27	SKU0011	Shopee	2
SO0002158	2024-11-28	SKU0024	Shopee	4
SO0002159	2024-11-28	SKU0027	Shopee	1
SO0002160	2024-11-28	SKU0006	Shopee	3
SO0002161	2024-11-28	SKU0014	E-Store	1
SO0002162	2024-11-28	SKU0029	E-Store	5
SO0002163	2024-11-28	SKU0001	TikTok	3
SO0002164	2024-11-28	SKU0005	Lazada	7
SO0002165	2024-11-28	SKU0002	Lazada	2
SO0002166	2024-11-28	SKU0018	TikTok	1
SO0002167	2024-11-28	SKU0011	Lazada	2
SO0002168	2024-11-29	SKU0014	Shopee	1
SO0002169	2024-11-29	SKU0003	TikTok	3
SO0002170	2024-11-29	SKU0023	TikTok	2
SO0002171	2024-11-29	SKU0001	Shopee	9
SO0002172	2024-11-29	SKU0009	Shopee	1
SO0002173	2024-11-29	SKU0005	TikTok	1
SO0002174	2024-11-29	SKU0019	Lazada	1
SO0002175	2024-11-30	SKU0015	Shopee	2
SO0002176	2024-11-30	SKU0030	E-Store	2
SO0002177	2024-11-30	SKU0028	TikTok	5
SO0002178	2024-11-30	SKU0014	Lazada	1
SO0002179	2024-11-30	SKU0016	Lazada	1
SO0002180	2024-11-30	SKU0017	Shopee	3
SO0002181	2024-11-30	SKU0001	Lazada	2
SO0002182	2024-11-30	SKU0025	Lazada	3
SO0002183	2024-11-30	SKU0027	Lazada	2
SO0002184	2024-11-30	SKU0008	Project	1
SO0002185	2024-12-01	SKU0005	Project	4
SO0002186	2024-12-01	SKU0004	Lazada	1
SO0002187	2024-12-01	SKU0014	TikTok	1
SO0002188	2024-12-01	SKU0012	Lazada	1
SO0002189	2024-12-01	SKU0025	E-Store	4
SO0002190	2024-12-02	SKU0029	Shopee	3
SO0002191	2024-12-02	SKU0018	Shopee	1
SO0002192	2024-12-02	SKU0011	Project	1
SO0002193	2024-12-02	SKU0005	TikTok	3
SO0002194	2024-12-03	SKU0029	Lazada	1
SO0002195	2024-12-03	SKU0008	Shopee	2
SO0002196	2024-12-03	SKU0020	Project	1
SO0002197	2024-12-03	SKU0011	Shopee	4
SO0002198	2024-12-03	SKU0013	Shopee	3
SO0002199	2024-12-03	SKU0002	Shopee	1
SO0002200	2024-12-04	SKU0008	Shopee	2
SO0002201	2024-12-04	SKU0010	Lazada	3
SO0002202	2024-12-04	SKU0025	Project	1
SO0002203	2024-12-04	SKU0012	Lazada	3
SO0002204	2024-12-05	SKU0011	TikTok	3
SO0002205	2024-12-05	SKU0013	Shopee	4
SO0002206	2024-12-05	SKU0007	TikTok	2
SO0002207	2024-12-05	SKU0018	Shopee	1
SO0002208	2024-12-05	SKU0001	Lazada	2
SO0002209	2024-12-05	SKU0025	E-Store	2
SO0002210	2024-12-05	SKU0002	Lazada	6
SO0002211	2024-12-05	SKU0027	Shopee	1
SO0002212	2024-12-05	SKU0003	TikTok	5
SO0002213	2024-12-05	SKU0008	Project	2
SO0002214	2024-12-06	SKU0025	Project	5
SO0002215	2024-12-06	SKU0009	Project	1
SO0002216	2024-12-06	SKU0021	Project	1
SO0002217	2024-12-06	SKU0011	Shopee	1
SO0002218	2024-12-06	SKU0018	E-Store	1
SO0002219	2024-12-06	SKU0010	E-Store	1
SO0002220	2024-12-06	SKU0008	Project	1
SO0002221	2024-12-07	SKU0024	Shopee	4
SO0002222	2024-12-07	SKU0009	TikTok	1
SO0002223	2024-12-07	SKU0025	E-Store	2
SO0002224	2024-12-07	SKU0015	TikTok	1
SO0002225	2024-12-07	SKU0030	Project	3
SO0002226	2024-12-07	SKU0001	Lazada	6
SO0002227	2024-12-07	SKU0002	TikTok	4
SO0002228	2024-12-07	SKU0005	TikTok	1
SO0002229	2024-12-08	SKU0026	Lazada	1
SO0002230	2024-12-08	SKU0005	Lazada	2
SO0002231	2024-12-08	SKU0028	E-Store	1
SO0002232	2024-12-08	SKU0017	Project	2
SO0002233	2024-12-08	SKU0022	Shopee	3
SO0002234	2024-12-08	SKU0009	Shopee	3
SO0002235	2024-12-09	SKU0006	Shopee	2
SO0002236	2024-12-09	SKU0005	Shopee	7
SO0002237	2024-12-09	SKU0003	Shopee	6
SO0002238	2024-12-09	SKU0016	TikTok	2
SO0002239	2024-12-09	SKU0013	Shopee	4
SO0002240	2024-12-09	SKU0014	Lazada	1
SO0002241	2024-12-09	SKU0001	Lazada	4
SO0002242	2024-12-09	SKU0029	Shopee	5
SO0002243	2024-12-09	SKU0030	Shopee	1
SO0002244	2024-12-09	SKU0020	TikTok	2
SO0002245	2024-12-09	SKU0007	Shopee	1
SO0002246	2024-12-10	SKU0017	Project	3
SO0002247	2024-12-10	SKU0005	TikTok	2
SO0002248	2024-12-10	SKU0012	Project	2
SO0002249	2024-12-10	SKU0006	E-Store	2
SO0002250	2024-12-10	SKU0029	E-Store	3
SO0002251	2024-12-10	SKU0025	Shopee	3
SO0002252	2024-12-11	SKU0010	Shopee	2
SO0002253	2024-12-11	SKU0001	Project	3
SO0002254	2024-12-11	SKU0002	Shopee	2
SO0002255	2024-12-11	SKU0029	Lazada	2
SO0002256	2024-12-11	SKU0028	E-Store	5
SO0002257	2024-12-11	SKU0026	TikTok	2
SO0002258	2024-12-12	SKU0015	TikTok	1
SO0002259	2024-12-12	SKU0010	Shopee	3
SO0002260	2024-12-12	SKU0023	E-Store	5
SO0002261	2024-12-12	SKU0027	Project	3
SO0002262	2024-12-13	SKU0015	TikTok	1
SO0002263	2024-12-13	SKU0010	Shopee	2
SO0002264	2024-12-13	SKU0002	E-Store	4
SO0002265	2024-12-13	SKU0013	Shopee	4
SO0002266	2024-12-13	SKU0018	Shopee	2
SO0002267	2024-12-13	SKU0016	E-Store	1
SO0002268	2024-12-13	SKU0029	Project	4
SO0002269	2024-12-14	SKU0001	Project	4
SO0002270	2024-12-14	SKU0028	E-Store	2
SO0002271	2024-12-14	SKU0021	E-Store	1
SO0002272	2024-12-14	SKU0030	E-Store	2
SO0002273	2024-12-14	SKU0025	Shopee	1
SO0002274	2024-12-14	SKU0024	E-Store	2
SO0002275	2024-12-14	SKU0026	Project	4
SO0002276	2024-12-15	SKU0020	Lazada	1
SO0002277	2024-12-15	SKU0002	Shopee	1
SO0002278	2024-12-15	SKU0024	Lazada	4
SO0002279	2024-12-15	SKU0013	E-Store	1
SO0002280	2024-12-15	SKU0030	E-Store	5
SO0002281	2024-12-15	SKU0004	Lazada	1
SO0002282	2024-12-16	SKU0020	Project	2
SO0002283	2024-12-16	SKU0011	E-Store	4
SO0002284	2024-12-16	SKU0030	E-Store	5
SO0002285	2024-12-16	SKU0009	Lazada	2
SO0002286	2024-12-16	SKU0024	Shopee	4
SO0002287	2024-12-16	SKU0008	TikTok	1
SO0002288	2024-12-16	SKU0003	Project	1
SO0002289	2024-12-17	SKU0027	Lazada	2
SO0002290	2024-12-17	SKU0013	Shopee	3
SO0002291	2024-12-17	SKU0014	Project	1
SO0002292	2024-12-17	SKU0023	TikTok	1
SO0002293	2024-12-17	SKU0016	Shopee	1
SO0002294	2024-12-17	SKU0008	Lazada	3
SO0002295	2024-12-17	SKU0010	TikTok	3
SO0002296	2024-12-17	SKU0011	Lazada	5
SO0002297	2024-12-18	SKU0028	Project	1
SO0002298	2024-12-18	SKU0010	Shopee	1
SO0002299	2024-12-18	SKU0023	E-Store	4
SO0002300	2024-12-19	SKU0024	Shopee	4
SO0002301	2024-12-19	SKU0023	Lazada	6
SO0002302	2024-12-19	SKU0030	Shopee	2
SO0002303	2024-12-19	SKU0007	E-Store	1
SO0002304	2024-12-19	SKU0016	E-Store	3
SO0002305	2024-12-19	SKU0017	Shopee	2
SO0002306	2024-12-20	SKU0016	Shopee	2
SO0002307	2024-12-20	SKU0013	Lazada	3
SO0002308	2024-12-20	SKU0005	Project	3
SO0002309	2024-12-20	SKU0026	Lazada	4
SO0002310	2024-12-20	SKU0006	E-Store	2
SO0002311	2024-12-20	SKU0030	Project	3
SO0002312	2024-12-20	SKU0008	Lazada	1
SO0002313	2024-12-20	SKU0020	Lazada	2
SO0002314	2024-12-20	SKU0023	Project	3
SO0002315	2024-12-21	SKU0012	Lazada	1
SO0002316	2024-12-21	SKU0026	TikTok	4
SO0002317	2024-12-21	SKU0002	Shopee	2
SO0002318	2024-12-21	SKU0023	Shopee	2
SO0002319	2024-12-21	SKU0013	E-Store	3
SO0002320	2024-12-21	SKU0009	Shopee	1
SO0002321	2024-12-21	SKU0022	TikTok	4
SO0002322	2024-12-21	SKU0001	E-Store	7
SO0002323	2024-12-21	SKU0027	TikTok	3
SO0002324	2024-12-22	SKU0027	Shopee	2
SO0002325	2024-12-22	SKU0030	Lazada	3
SO0002326	2024-12-22	SKU0025	Shopee	3
SO0002327	2024-12-22	SKU0009	Lazada	2
SO0002328	2024-12-22	SKU0006	TikTok	2
SO0002329	2024-12-22	SKU0005	Shopee	4
SO0002330	2024-12-22	SKU0011	Shopee	6
SO0002331	2024-12-22	SKU0021	TikTok	1
SO0002332	2024-12-22	SKU0029	Shopee	2
SO0002333	2024-12-23	SKU0002	TikTok	2
SO0002334	2024-12-23	SKU0012	Project	3
SO0002335	2024-12-23	SKU0026	E-Store	2
SO0002336	2024-12-23	SKU0001	TikTok	1
SO0002337	2024-12-23	SKU0030	Project	2
SO0002338	2024-12-23	SKU0025	TikTok	7
SO0002339	2024-12-23	SKU0011	Shopee	4
SO0002340	2024-12-24	SKU0016	Lazada	2
SO0002341	2024-12-24	SKU0002	Project	2
SO0002342	2024-12-24	SKU0023	E-Store	1
SO0002343	2024-12-24	SKU0010	Lazada	4
SO0002344	2024-12-24	SKU0012	TikTok	1
SO0002345	2024-12-24	SKU0025	E-Store	2
SO0002346	2024-12-24	SKU0022	Shopee	4
SO0002347	2024-12-24	SKU0018	Shopee	1
SO0002348	2024-12-24	SKU0017	Lazada	1
SO0002349	2024-12-24	SKU0003	Project	5
SO0002350	2024-12-25	SKU0003	Shopee	5
SO0002351	2024-12-25	SKU0022	Lazada	2
SO0002352	2024-12-25	SKU0024	Project	5
SO0002353	2024-12-25	SKU0027	TikTok	2
SO0002354	2024-12-25	SKU0020	Shopee	1
SO0002355	2024-12-25	SKU0016	Shopee	1
SO0002356	2024-12-26	SKU0030	Shopee	3
SO0002357	2024-12-26	SKU0007	Shopee	1
SO0002358	2024-12-26	SKU0022	E-Store	3
SO0002359	2024-12-26	SKU0016	Shopee	3
SO0002360	2024-12-26	SKU0028	TikTok	8
SO0002361	2024-12-26	SKU0010	Lazada	2
SO0002362	2024-12-26	SKU0018	Lazada	4
SO0002363	2024-12-26	SKU0005	Shopee	1
SO0002364	2024-12-26	SKU0021	E-Store	2
SO0002365	2024-12-27	SKU0022	Shopee	1
SO0002366	2024-12-27	SKU0018	TikTok	2
SO0002367	2024-12-27	SKU0007	Lazada	1
SO0002368	2024-12-27	SKU0024	Lazada	7
SO0002369	2024-12-27	SKU0027	Lazada	3
SO0002370	2024-12-27	SKU0021	Shopee	1
SO0002371	2024-12-27	SKU0029	Project	1
SO0002372	2024-12-28	SKU0023	Shopee	5
SO0002373	2024-12-28	SKU0026	Shopee	1
SO0002374	2024-12-28	SKU0014	E-Store	3
SO0002375	2024-12-28	SKU0024	Lazada	6
SO0002376	2024-12-28	SKU0008	E-Store	1
SO0002377	2024-12-28	SKU0030	TikTok	2
SO0002378	2024-12-28	SKU0012	E-Store	3
SO0002379	2024-12-29	SKU0005	Lazada	5
SO0002380	2024-12-29	SKU0030	TikTok	4
SO0002381	2024-12-29	SKU0017	Shopee	6
SO0002382	2024-12-29	SKU0024	E-Store	2
SO0002383	2024-12-29	SKU0016	Lazada	1
SO0002384	2024-12-30	SKU0028	Shopee	2
SO0002385	2024-12-30	SKU0001	Shopee	2
SO0002386	2024-12-30	SKU0012	Shopee	1
SO0002387	2024-12-30	SKU0005	Shopee	6
SO0002388	2024-12-30	SKU0021	Project	3
SO0002389	2024-12-30	SKU0009	E-Store	2
SO0002390	2024-12-30	SKU0017	Lazada	5
SO0002391	2024-12-31	SKU0013	Lazada	1
SO0002392	2024-12-31	SKU0008	Project	1
SO0002393	2024-12-31	SKU0006	Project	1
SO0002394	2024-12-31	SKU0017	TikTok	4
SO0002395	2024-12-31	SKU0027	Project	1
SO0002396	2024-12-31	SKU0010	Shopee	2
SO0002397	2024-12-31	SKU0018	Shopee	1
SO0002398	2024-12-31	SKU0026	E-Store	3
SO0002399	2024-12-31	SKU0023	Lazada	2
SO0002400	2025-01-01	SKU0028	TikTok	2
SO0002401	2025-01-01	SKU0008	Lazada	1
SO0002402	2025-01-01	SKU0026	Lazada	2
SO0002403	2025-01-01	SKU0002	E-Store	3
SO0002404	2025-01-01	SKU0022	Shopee	4
SO0002405	2025-01-01	SKU0027	Project	4
SO0002406	2025-01-01	SKU0013	E-Store	5
SO0002407	2025-01-01	SKU0018	Shopee	1
SO0002408	2025-01-02	SKU0021	E-Store	1
SO0002409	2025-01-02	SKU0016	Lazada	3
SO0002410	2025-01-02	SKU0002	Shopee	6
SO0002411	2025-01-02	SKU0018	E-Store	2
SO0002412	2025-01-03	SKU0001	Lazada	1
SO0002413	2025-01-03	SKU0025	TikTok	1
SO0002414	2025-01-03	SKU0029	TikTok	2
SO0002415	2025-01-03	SKU0012	E-Store	3
SO0002416	2025-01-03	SKU0017	Shopee	3
SO0002417	2025-01-04	SKU0022	Project	8
SO0002418	2025-01-04	SKU0029	Project	2
SO0002419	2025-01-04	SKU0027	E-Store	4
SO0002420	2025-01-04	SKU0016	E-Store	1
SO0002421	2025-01-04	SKU0005	TikTok	2
SO0002422	2025-01-04	SKU0024	Lazada	3
SO0002423	2025-01-04	SKU0026	Shopee	3
SO0002424	2025-01-04	SKU0007	Shopee	1
SO0002425	2025-01-05	SKU0029	Lazada	4
SO0002426	2025-01-05	SKU0011	E-Store	2
SO0002427	2025-01-05	SKU0016	Lazada	1
SO0002428	2025-01-05	SKU0001	E-Store	2
SO0002429	2025-01-05	SKU0017	TikTok	1
SO0002430	2025-01-05	SKU0010	E-Store	2
SO0002431	2025-01-06	SKU0003	Project	5
SO0002432	2025-01-06	SKU0008	Lazada	1
SO0002433	2025-01-06	SKU0024	TikTok	3
SO0002434	2025-01-06	SKU0017	E-Store	9
SO0002435	2025-01-06	SKU0005	Project	5
SO0002436	2025-01-07	SKU0028	Lazada	2
SO0002437	2025-01-07	SKU0021	Lazada	3
SO0002438	2025-01-07	SKU0030	Lazada	2
SO0002439	2025-01-07	SKU0024	Shopee	3
SO0002440	2025-01-07	SKU0017	E-Store	2
SO0002441	2025-01-07	SKU0022	Lazada	5
SO0002442	2025-01-07	SKU0029	Shopee	6
SO0002443	2025-01-08	SKU0029	Lazada	1
SO0002444	2025-01-08	SKU0026	Shopee	3
SO0002445	2025-01-08	SKU0016	Lazada	2
SO0002446	2025-01-08	SKU0015	Shopee	4
SO0002447	2025-01-08	SKU0009	Lazada	5
SO0002448	2025-01-08	SKU0025	E-Store	5
SO0002449	2025-01-09	SKU0024	Shopee	3
SO0002450	2025-01-09	SKU0025	Project	4
SO0002451	2025-01-09	SKU0002	Shopee	2
SO0002452	2025-01-09	SKU0011	Shopee	6
SO0002453	2025-01-09	SKU0016	Shopee	2
SO0002454	2025-01-09	SKU0023	E-Store	3
SO0002455	2025-01-09	SKU0001	Shopee	4
SO0002456	2025-01-10	SKU0026	Project	1
SO0002457	2025-01-10	SKU0016	TikTok	2
SO0002458	2025-01-10	SKU0010	Shopee	2
SO0002459	2025-01-10	SKU0007	Shopee	1
SO0002460	2025-01-10	SKU0011	E-Store	4
SO0002461	2025-01-10	SKU0005	Shopee	3
SO0002462	2025-01-10	SKU0009	Shopee	2
SO0002463	2025-01-11	SKU0013	TikTok	3
SO0002464	2025-01-11	SKU0005	E-Store	5
SO0002465	2025-01-11	SKU0009	E-Store	1
SO0002466	2025-01-11	SKU0002	TikTok	1
SO0002467	2025-01-11	SKU0006	Shopee	1
SO0002468	2025-01-11	SKU0007	TikTok	2
SO0002469	2025-01-11	SKU0029	Lazada	1
SO0002470	2025-01-11	SKU0016	Shopee	2
SO0002471	2025-01-11	SKU0003	Shopee	5
SO0002472	2025-01-11	SKU0024	Shopee	5
SO0002473	2025-01-11	SKU0026	Shopee	2
SO0002474	2025-01-12	SKU0008	E-Store	1
SO0002475	2025-01-12	SKU0024	E-Store	6
SO0002476	2025-01-12	SKU0012	Shopee	3
SO0002477	2025-01-12	SKU0021	E-Store	1
SO0002478	2025-01-12	SKU0029	TikTok	1
SO0002479	2025-01-12	SKU0004	Lazada	1
SO0002480	2025-01-12	SKU0028	Lazada	3
SO0002481	2025-01-13	SKU0005	E-Store	7
SO0002482	2025-01-13	SKU0011	E-Store	2
SO0002483	2025-01-13	SKU0028	TikTok	3
SO0002484	2025-01-13	SKU0027	TikTok	3
SO0002485	2025-01-13	SKU0001	E-Store	1
SO0002486	2025-01-13	SKU0003	E-Store	1
SO0002487	2025-01-13	SKU0025	E-Store	3
SO0002488	2025-01-13	SKU0009	E-Store	2
SO0002489	2025-01-14	SKU0021	TikTok	1
SO0002490	2025-01-14	SKU0015	TikTok	2
SO0002491	2025-01-14	SKU0022	Shopee	4
SO0002492	2025-01-14	SKU0009	Shopee	1
SO0002493	2025-01-14	SKU0011	Shopee	5
SO0002494	2025-01-14	SKU0014	Shopee	2
SO0002495	2025-01-14	SKU0017	TikTok	4
SO0002496	2025-01-15	SKU0012	Lazada	2
SO0002497	2025-01-15	SKU0021	E-Store	1
SO0002498	2025-01-15	SKU0026	E-Store	2
SO0002499	2025-01-15	SKU0027	E-Store	2
SO0002500	2025-01-15	SKU0009	Shopee	1
SO0002501	2025-01-15	SKU0025	Shopee	3
SO0002502	2025-01-15	SKU0030	Lazada	2
SO0002503	2025-01-15	SKU0008	E-Store	2
SO0002504	2025-01-15	SKU0028	TikTok	2
SO0002505	2025-01-16	SKU0023	Shopee	2
SO0002506	2025-01-16	SKU0020	TikTok	1
SO0002507	2025-01-16	SKU0007	Shopee	1
SO0002508	2025-01-16	SKU0030	TikTok	3
SO0002509	2025-01-16	SKU0026	Lazada	5
SO0002510	2025-01-16	SKU0015	E-Store	1
SO0002511	2025-01-16	SKU0006	E-Store	1
SO0002512	2025-01-16	SKU0013	E-Store	5
SO0002513	2025-01-17	SKU0017	E-Store	5
SO0002514	2025-01-17	SKU0021	TikTok	1
SO0002515	2025-01-17	SKU0024	Shopee	2
SO0002516	2025-01-17	SKU0004	Shopee	1
SO0002517	2025-01-17	SKU0029	Lazada	2
SO0002518	2025-01-17	SKU0028	Shopee	1
SO0002519	2025-01-18	SKU0023	E-Store	1
SO0002520	2025-01-18	SKU0030	Shopee	1
SO0002521	2025-01-18	SKU0003	Shopee	3
SO0002522	2025-01-18	SKU0004	E-Store	1
SO0002523	2025-01-18	SKU0009	Lazada	3
SO0002524	2025-01-19	SKU0014	Shopee	1
SO0002525	2025-01-19	SKU0013	E-Store	7
SO0002526	2025-01-19	SKU0002	Shopee	2
SO0002527	2025-01-19	SKU0030	Shopee	3
SO0002528	2025-01-19	SKU0023	Project	3
SO0002529	2025-01-19	SKU0005	TikTok	8
SO0002530	2025-01-19	SKU0008	E-Store	1
SO0002531	2025-01-19	SKU0020	Project	3
SO0002532	2025-01-19	SKU0021	TikTok	1
SO0002533	2025-01-19	SKU0010	Lazada	3
SO0002534	2025-01-20	SKU0013	TikTok	3
SO0002535	2025-01-20	SKU0003	TikTok	3
SO0002536	2025-01-20	SKU0024	Project	4
SO0002537	2025-01-20	SKU0021	Lazada	1
SO0002538	2025-01-20	SKU0005	Shopee	3
SO0002539	2025-01-20	SKU0008	Shopee	1
SO0002540	2025-01-20	SKU0015	Lazada	2
SO0002541	2025-01-20	SKU0002	Project	3
SO0002542	2025-01-21	SKU0001	E-Store	3
SO0002543	2025-01-21	SKU0016	TikTok	1
SO0002544	2025-01-21	SKU0015	TikTok	1
SO0002545	2025-01-21	SKU0013	Shopee	5
SO0002546	2025-01-21	SKU0023	Shopee	3
SO0002547	2025-01-22	SKU0007	E-Store	1
SO0002548	2025-01-22	SKU0022	Shopee	3
SO0002549	2025-01-22	SKU0005	E-Store	2
SO0002550	2025-01-22	SKU0030	TikTok	3
SO0002551	2025-01-22	SKU0015	Lazada	1
SO0002552	2025-01-22	SKU0019	Lazada	1
SO0002553	2025-01-22	SKU0018	TikTok	1
SO0002554	2025-01-22	SKU0023	Shopee	5
SO0002555	2025-01-23	SKU0003	TikTok	3
SO0002556	2025-01-23	SKU0028	TikTok	5
SO0002557	2025-01-23	SKU0025	E-Store	4
SO0002558	2025-01-23	SKU0010	Shopee	3
SO0002559	2025-01-23	SKU0030	Project	4
SO0002560	2025-01-23	SKU0011	Shopee	4
SO0002561	2025-01-24	SKU0003	Shopee	1
SO0002562	2025-01-24	SKU0017	TikTok	3
SO0002563	2025-01-24	SKU0024	Shopee	4
SO0002564	2025-01-24	SKU0013	E-Store	2
SO0002565	2025-01-24	SKU0030	Shopee	3
SO0002566	2025-01-24	SKU0028	E-Store	3
SO0002567	2025-01-24	SKU0012	Shopee	2
SO0002568	2025-01-24	SKU0020	E-Store	1
SO0002569	2025-01-25	SKU0018	Project	1
SO0002570	2025-01-25	SKU0013	TikTok	8
SO0002571	2025-01-25	SKU0022	TikTok	4
SO0002572	2025-01-25	SKU0008	TikTok	2
SO0002573	2025-01-25	SKU0021	Shopee	2
SO0002574	2025-01-25	SKU0001	E-Store	3
SO0002575	2025-01-25	SKU0012	Project	1
SO0002576	2025-01-26	SKU0021	Shopee	3
SO0002577	2025-01-26	SKU0028	E-Store	1
SO0002578	2025-01-26	SKU0002	E-Store	2
SO0002579	2025-01-26	SKU0026	E-Store	2
SO0002580	2025-01-26	SKU0018	TikTok	3
SO0002581	2025-01-26	SKU0009	E-Store	4
SO0002582	2025-01-27	SKU0011	Shopee	4
SO0002583	2025-01-27	SKU0030	E-Store	4
SO0002584	2025-01-27	SKU0002	E-Store	4
SO0002585	2025-01-27	SKU0010	TikTok	1
SO0002586	2025-01-27	SKU0012	Lazada	1
SO0002587	2025-01-27	SKU0013	Shopee	3
SO0002588	2025-01-27	SKU0028	Shopee	4
SO0002589	2025-01-27	SKU0024	TikTok	3
SO0002590	2025-01-27	SKU0003	Project	1
SO0002591	2025-01-28	SKU0021	TikTok	1
SO0002592	2025-01-28	SKU0002	Shopee	4
SO0002593	2025-01-28	SKU0009	Lazada	2
SO0002594	2025-01-28	SKU0014	Project	1
SO0002595	2025-01-28	SKU0024	Shopee	3
SO0002596	2025-01-28	SKU0003	Project	4
SO0002597	2025-01-28	SKU0006	E-Store	3
SO0002598	2025-01-28	SKU0028	Shopee	2
SO0002599	2025-01-28	SKU0016	Project	1
SO0002600	2025-01-28	SKU0015	Shopee	1
SO0002601	2025-01-29	SKU0003	Project	1
SO0002602	2025-01-29	SKU0009	Shopee	1
SO0002603	2025-01-29	SKU0022	E-Store	4
SO0002604	2025-01-29	SKU0028	Lazada	4
SO0002605	2025-01-29	SKU0001	E-Store	1
SO0002606	2025-01-29	SKU0029	Shopee	4
SO0002607	2025-01-29	SKU0011	TikTok	3
SO0002608	2025-01-30	SKU0014	Lazada	3
SO0002609	2025-01-30	SKU0027	Lazada	2
SO0002610	2025-01-30	SKU0015	E-Store	1
SO0002611	2025-01-30	SKU0008	Lazada	1
SO0002612	2025-01-30	SKU0005	E-Store	7
SO0002613	2025-01-30	SKU0023	Lazada	7
SO0002614	2025-01-30	SKU0020	Lazada	1
SO0002615	2025-01-30	SKU0028	TikTok	3
SO0002616	2025-01-30	SKU0009	Shopee	2
SO0002617	2025-01-30	SKU0030	Lazada	1
SO0002618	2025-01-30	SKU0024	Lazada	1
SO0002619	2025-01-31	SKU0018	Lazada	1
SO0002620	2025-01-31	SKU0010	E-Store	2
SO0002621	2025-01-31	SKU0030	Shopee	1
SO0002622	2025-01-31	SKU0025	Lazada	5
SO0002623	2025-02-01	SKU0022	Lazada	6
SO0002624	2025-02-01	SKU0015	Lazada	3
SO0002625	2025-02-01	SKU0003	Project	3
SO0002626	2025-02-01	SKU0006	TikTok	1
SO0002627	2025-02-01	SKU0017	TikTok	6
SO0002628	2025-02-01	SKU0025	Lazada	2
SO0002629	2025-02-01	SKU0029	Shopee	1
SO0002630	2025-02-01	SKU0020	E-Store	2
SO0002631	2025-02-02	SKU0024	Shopee	5
SO0002632	2025-02-02	SKU0019	Project	1
SO0002633	2025-02-02	SKU0001	TikTok	5
SO0002634	2025-02-02	SKU0008	Lazada	3
SO0002635	2025-02-02	SKU0005	Shopee	3
SO0002636	2025-02-03	SKU0013	Project	5
SO0002637	2025-02-03	SKU0017	Shopee	6
SO0002638	2025-02-03	SKU0009	E-Store	3
SO0002639	2025-02-03	SKU0026	E-Store	3
SO0002640	2025-02-04	SKU0023	Lazada	3
SO0002641	2025-02-04	SKU0005	TikTok	4
SO0002642	2025-02-04	SKU0025	E-Store	2
SO0002643	2025-02-04	SKU0026	E-Store	1
SO0002644	2025-02-04	SKU0015	E-Store	1
SO0002645	2025-02-04	SKU0009	E-Store	2
SO0002646	2025-02-04	SKU0013	TikTok	5
SO0002647	2025-02-04	SKU0029	E-Store	3
SO0002648	2025-02-04	SKU0003	Shopee	5
SO0002649	2025-02-05	SKU0001	Project	3
SO0002650	2025-02-05	SKU0010	Shopee	3
SO0002651	2025-02-05	SKU0009	E-Store	7
SO0002652	2025-02-05	SKU0020	Lazada	2
SO0002653	2025-02-05	SKU0014	Shopee	2
SO0002654	2025-02-05	SKU0029	Shopee	2
SO0002655	2025-02-05	SKU0013	Lazada	1
SO0002656	2025-02-06	SKU0023	Shopee	1
SO0002657	2025-02-06	SKU0026	Shopee	4
SO0002658	2025-02-06	SKU0025	Lazada	7
SO0002659	2025-02-06	SKU0013	Shopee	3
SO0002660	2025-02-06	SKU0021	Lazada	1
SO0002661	2025-02-06	SKU0006	E-Store	3
SO0002662	2025-02-06	SKU0010	TikTok	1
SO0002663	2025-02-07	SKU0002	Lazada	6
SO0002664	2025-02-07	SKU0030	Shopee	2
SO0002665	2025-02-07	SKU0007	E-Store	1
SO0002666	2025-02-07	SKU0003	Lazada	3
SO0002667	2025-02-07	SKU0023	Shopee	3
SO0002668	2025-02-07	SKU0009	Project	3
SO0002669	2025-02-07	SKU0027	E-Store	1
SO0002670	2025-02-07	SKU0024	Lazada	4
SO0002671	2025-02-08	SKU0022	E-Store	5
SO0002672	2025-02-08	SKU0003	Shopee	2
SO0002673	2025-02-08	SKU0030	TikTok	1
SO0002674	2025-02-08	SKU0009	Lazada	2
SO0002675	2025-02-08	SKU0026	Project	1
SO0002676	2025-02-08	SKU0001	E-Store	4
SO0002677	2025-02-09	SKU0020	Project	3
SO0002678	2025-02-09	SKU0017	E-Store	7
SO0002679	2025-02-09	SKU0011	Shopee	3
SO0002680	2025-02-09	SKU0007	Lazada	1
SO0002681	2025-02-09	SKU0030	E-Store	3
SO0002682	2025-02-09	SKU0025	Project	1
SO0002683	2025-02-09	SKU0027	Lazada	2
SO0002684	2025-02-09	SKU0005	TikTok	2
SO0002685	2025-02-09	SKU0018	Shopee	1
SO0002686	2025-02-10	SKU0003	TikTok	1
SO0002687	2025-02-10	SKU0024	TikTok	1
SO0002688	2025-02-10	SKU0013	E-Store	4
SO0002689	2025-02-10	SKU0027	E-Store	1
SO0002690	2025-02-10	SKU0030	E-Store	2
SO0002691	2025-02-10	SKU0017	Shopee	3
SO0002692	2025-02-10	SKU0026	Lazada	4
SO0002693	2025-02-11	SKU0006	Shopee	2
SO0002694	2025-02-11	SKU0018	Shopee	1
SO0002695	2025-02-11	SKU0021	E-Store	2
SO0002696	2025-02-11	SKU0014	TikTok	1
SO0002697	2025-02-11	SKU0001	Project	1
SO0002698	2025-02-12	SKU0003	Shopee	5
SO0002699	2025-02-12	SKU0023	E-Store	2
SO0002700	2025-02-12	SKU0030	TikTok	2
SO0002701	2025-02-12	SKU0001	E-Store	2
SO0002702	2025-02-12	SKU0010	E-Store	1
SO0002703	2025-02-12	SKU0021	TikTok	1
SO0002704	2025-02-12	SKU0012	Shopee	2
SO0002705	2025-02-13	SKU0003	E-Store	2
SO0002706	2025-02-13	SKU0026	Shopee	2
SO0002707	2025-02-13	SKU0002	E-Store	3
SO0002708	2025-02-14	SKU0024	Project	4
SO0002709	2025-02-14	SKU0007	Shopee	1
SO0002710	2025-02-14	SKU0003	Shopee	3
SO0002711	2025-02-14	SKU0014	Lazada	4
SO0002712	2025-02-14	SKU0026	Project	3
SO0002713	2025-02-14	SKU0022	Project	4
SO0002714	2025-02-14	SKU0021	E-Store	1
SO0002715	2025-02-14	SKU0016	Lazada	1
SO0002716	2025-02-14	SKU0030	TikTok	3
SO0002717	2025-02-14	SKU0023	Shopee	3
SO0002718	2025-02-14	SKU0025	Shopee	3
SO0002719	2025-02-15	SKU0010	TikTok	3
SO0002720	2025-02-15	SKU0023	E-Store	6
SO0002721	2025-02-15	SKU0017	Shopee	5
SO0002722	2025-02-15	SKU0013	Shopee	4
SO0002723	2025-02-15	SKU0005	Shopee	4
SO0002724	2025-02-15	SKU0003	E-Store	5
SO0002725	2025-02-15	SKU0029	TikTok	3
SO0002726	2025-02-15	SKU0020	Shopee	3
SO0002727	2025-02-15	SKU0028	Shopee	4
SO0002728	2025-02-15	SKU0007	TikTok	1
SO0002729	2025-02-15	SKU0011	Project	3
SO0002730	2025-02-16	SKU0024	Project	4
SO0002731	2025-02-16	SKU0025	Shopee	3
SO0002732	2025-02-16	SKU0015	E-Store	4
SO0002733	2025-02-16	SKU0012	E-Store	2
SO0002734	2025-02-16	SKU0014	E-Store	1
SO0002735	2025-02-16	SKU0001	Shopee	2
SO0002736	2025-02-16	SKU0018	Project	1
SO0002737	2025-02-16	SKU0022	E-Store	3
SO0002738	2025-02-17	SKU0011	TikTok	2
SO0002739	2025-02-17	SKU0013	Shopee	3
SO0002740	2025-02-17	SKU0012	Project	2
SO0002741	2025-02-17	SKU0028	E-Store	4
SO0002742	2025-02-17	SKU0023	Shopee	2
SO0002743	2025-02-17	SKU0024	Shopee	5
SO0002744	2025-02-18	SKU0029	Lazada	1
SO0002745	2025-02-18	SKU0001	Project	1
SO0002746	2025-02-18	SKU0022	Shopee	5
SO0002747	2025-02-18	SKU0015	Lazada	1
SO0002748	2025-02-18	SKU0005	Shopee	5
SO0002749	2025-02-18	SKU0020	Lazada	2
SO0002750	2025-02-18	SKU0024	Project	1
SO0002751	2025-02-18	SKU0013	TikTok	6
SO0002752	2025-02-18	SKU0009	Lazada	1
SO0002753	2025-02-18	SKU0025	E-Store	6
SO0002754	2025-02-19	SKU0015	Lazada	1
SO0002755	2025-02-19	SKU0029	TikTok	5
SO0002756	2025-02-19	SKU0026	E-Store	2
SO0002757	2025-02-19	SKU0010	Project	3
SO0002758	2025-02-19	SKU0018	Shopee	1
SO0002759	2025-02-20	SKU0027	Shopee	2
SO0002760	2025-02-20	SKU0005	TikTok	6
SO0002761	2025-02-20	SKU0003	Lazada	5
SO0002762	2025-02-20	SKU0010	Project	2
SO0002763	2025-02-20	SKU0023	TikTok	3
SO0002764	2025-02-20	SKU0018	Project	3
SO0002765	2025-02-20	SKU0030	Shopee	2
SO0002766	2025-02-20	SKU0015	TikTok	1
SO0002767	2025-02-21	SKU0023	TikTok	4
SO0002768	2025-02-21	SKU0001	TikTok	3
SO0002769	2025-02-21	SKU0008	E-Store	2
SO0002770	2025-02-21	SKU0017	Shopee	1
SO0002771	2025-02-21	SKU0016	Lazada	1
SO0002772	2025-02-22	SKU0022	TikTok	3
SO0002773	2025-02-22	SKU0005	Lazada	2
SO0002774	2025-02-22	SKU0014	TikTok	1
SO0002775	2025-02-22	SKU0012	Project	2
SO0002776	2025-02-22	SKU0011	Lazada	5
SO0002777	2025-02-22	SKU0026	E-Store	2
SO0002778	2025-02-22	SKU0025	Shopee	3
SO0002779	2025-02-22	SKU0021	Shopee	2
SO0002780	2025-02-23	SKU0027	Project	2
SO0002781	2025-02-23	SKU0022	E-Store	2
SO0002782	2025-02-23	SKU0021	E-Store	1
SO0002783	2025-02-23	SKU0003	E-Store	5
SO0002784	2025-02-23	SKU0023	E-Store	3
SO0002785	2025-02-23	SKU0028	Lazada	2
SO0002786	2025-02-24	SKU0024	E-Store	5
SO0002787	2025-02-24	SKU0003	Project	7
SO0002788	2025-02-25	SKU0002	Project	2
SO0002789	2025-02-25	SKU0016	Lazada	1
SO0002790	2025-02-25	SKU0012	E-Store	2
SO0002791	2025-02-25	SKU0029	Shopee	3
SO0002792	2025-02-26	SKU0028	Lazada	3
SO0002793	2025-02-26	SKU0029	Shopee	3
SO0002794	2025-02-26	SKU0014	E-Store	2
SO0002795	2025-02-26	SKU0009	Shopee	5
SO0002796	2025-02-27	SKU0009	Lazada	3
SO0002797	2025-02-27	SKU0003	Project	4
SO0002798	2025-02-27	SKU0012	TikTok	1
SO0002799	2025-02-27	SKU0007	Shopee	1
SO0002800	2025-02-27	SKU0022	TikTok	2
SO0002801	2025-02-27	SKU0029	Project	5
SO0002802	2025-02-27	SKU0001	Shopee	3
SO0002803	2025-02-27	SKU0011	Shopee	2
SO0002804	2025-02-27	SKU0023	Lazada	2
SO0002805	2025-02-28	SKU0006	Lazada	2
SO0002806	2025-02-28	SKU0005	E-Store	2
SO0002807	2025-03-01	SKU0005	Lazada	1
SO0002808	2025-03-01	SKU0009	E-Store	1
SO0002809	2025-03-01	SKU0017	Lazada	6
SO0002810	2025-03-01	SKU0026	Lazada	4
SO0002811	2025-03-01	SKU0004	Project	1
SO0002812	2025-03-01	SKU0013	Shopee	2
SO0002813	2025-03-01	SKU0006	TikTok	2
SO0002814	2025-03-01	SKU0014	Lazada	1
SO0002815	2025-03-01	SKU0015	E-Store	1
SO0002816	2025-03-01	SKU0011	Shopee	3
SO0002817	2025-03-01	SKU0030	Shopee	1
SO0002818	2025-03-02	SKU0023	TikTok	2
SO0002819	2025-03-02	SKU0020	Shopee	2
SO0002820	2025-03-02	SKU0001	Lazada	2
SO0002821	2025-03-02	SKU0008	E-Store	1
SO0002822	2025-03-03	SKU0001	Project	4
SO0002823	2025-03-03	SKU0020	E-Store	2
SO0002824	2025-03-03	SKU0010	TikTok	1
SO0002825	2025-03-03	SKU0008	E-Store	2
SO0002826	2025-03-03	SKU0025	Shopee	3
SO0002827	2025-03-03	SKU0017	E-Store	1
SO0002828	2025-03-04	SKU0008	Lazada	2
SO0002829	2025-03-04	SKU0009	Project	2
SO0002830	2025-03-04	SKU0027	Shopee	1
SO0002831	2025-03-04	SKU0030	E-Store	1
SO0002832	2025-03-04	SKU0001	Shopee	2
SO0002833	2025-03-04	SKU0025	Lazada	1
SO0002834	2025-03-04	SKU0016	TikTok	2
SO0002835	2025-03-04	SKU0005	Lazada	1
SO0002836	2025-03-05	SKU0010	Lazada	1
SO0002837	2025-03-05	SKU0026	E-Store	4
SO0002838	2025-03-05	SKU0012	Shopee	1
SO0002839	2025-03-05	SKU0024	Project	2
SO0002840	2025-03-05	SKU0011	Shopee	2
SO0002841	2025-03-05	SKU0020	Shopee	1
SO0002842	2025-03-05	SKU0021	Shopee	1
SO0002843	2025-03-05	SKU0030	TikTok	1
SO0002844	2025-03-05	SKU0017	Shopee	3
SO0002845	2025-03-06	SKU0029	Lazada	2
SO0002846	2025-03-06	SKU0030	Shopee	2
SO0002847	2025-03-06	SKU0022	E-Store	4
SO0002848	2025-03-06	SKU0015	Shopee	1
SO0002849	2025-03-07	SKU0022	Lazada	5
SO0002850	2025-03-07	SKU0023	Project	3
SO0002851	2025-03-07	SKU0008	Lazada	1
SO0002852	2025-03-07	SKU0001	Lazada	2
SO0002853	2025-03-07	SKU0014	Lazada	2
SO0002854	2025-03-07	SKU0025	TikTok	2
SO0002855	2025-03-07	SKU0010	Shopee	2
SO0002856	2025-03-08	SKU0022	Project	2
SO0002857	2025-03-08	SKU0018	E-Store	1
SO0002858	2025-03-08	SKU0017	E-Store	2
SO0002859	2025-03-08	SKU0030	TikTok	1
SO0002860	2025-03-08	SKU0019	TikTok	1
SO0002861	2025-03-08	SKU0002	Project	1
SO0002862	2025-03-08	SKU0016	Shopee	1
SO0002863	2025-03-08	SKU0028	E-Store	2
SO0002864	2025-03-08	SKU0003	Shopee	1
SO0002865	2025-03-09	SKU0023	Lazada	2
SO0002866	2025-03-09	SKU0002	TikTok	4
SO0002867	2025-03-09	SKU0024	E-Store	5
SO0002868	2025-03-09	SKU0015	TikTok	3
SO0002869	2025-03-09	SKU0004	Lazada	2
SO0002870	2025-03-09	SKU0005	Lazada	6
SO0002871	2025-03-09	SKU0008	Shopee	1
SO0002872	2025-03-09	SKU0003	Project	1
SO0002873	2025-03-10	SKU0025	Project	1
SO0002874	2025-03-10	SKU0028	Lazada	1
SO0002875	2025-03-10	SKU0021	Shopee	1
SO0002876	2025-03-10	SKU0006	Lazada	1
SO0002877	2025-03-10	SKU0013	E-Store	5
SO0002878	2025-03-11	SKU0010	Project	4
SO0002879	2025-03-11	SKU0011	TikTok	4
SO0002880	2025-03-11	SKU0021	Shopee	1
SO0002881	2025-03-11	SKU0003	E-Store	4
SO0002882	2025-03-11	SKU0006	Shopee	1
SO0002883	2025-03-12	SKU0028	Project	4
SO0002884	2025-03-12	SKU0026	Project	2
SO0002885	2025-03-12	SKU0006	TikTok	1
SO0002886	2025-03-12	SKU0029	E-Store	1
SO0002887	2025-03-12	SKU0002	Shopee	5
SO0002888	2025-03-12	SKU0010	Shopee	2
SO0002889	2025-03-12	SKU0013	Shopee	4
SO0002890	2025-03-12	SKU0024	Lazada	3
SO0002891	2025-03-12	SKU0030	Shopee	1
SO0002892	2025-03-13	SKU0023	Lazada	3
SO0002893	2025-03-13	SKU0030	E-Store	1
SO0002894	2025-03-13	SKU0022	E-Store	2
SO0002895	2025-03-13	SKU0003	Project	1
SO0002896	2025-03-13	SKU0018	Project	2
SO0002897	2025-03-13	SKU0012	E-Store	1
SO0002898	2025-03-13	SKU0006	Shopee	3
SO0002899	2025-03-14	SKU0018	Shopee	2
SO0002900	2025-03-14	SKU0016	Project	1
SO0002901	2025-03-14	SKU0024	Shopee	2
SO0002902	2025-03-14	SKU0025	Shopee	1
SO0002903	2025-03-14	SKU0014	Shopee	2
SO0002904	2025-03-14	SKU0022	TikTok	5
SO0002905	2025-03-14	SKU0027	Shopee	1
SO0002906	2025-03-14	SKU0013	Project	1
SO0002907	2025-03-14	SKU0001	Project	2
SO0002908	2025-03-15	SKU0005	Shopee	5
SO0002909	2025-03-15	SKU0022	TikTok	1
SO0002910	2025-03-15	SKU0018	Shopee	1
SO0002911	2025-03-15	SKU0026	Shopee	1
SO0002912	2025-03-15	SKU0017	TikTok	5
SO0002913	2025-03-15	SKU0002	TikTok	2
SO0002914	2025-03-16	SKU0005	Shopee	1
SO0002915	2025-03-16	SKU0021	Project	2
SO0002916	2025-03-16	SKU0026	Shopee	3
SO0002917	2025-03-16	SKU0013	Lazada	3
SO0002918	2025-03-16	SKU0023	E-Store	5
SO0002919	2025-03-16	SKU0024	E-Store	4
SO0002920	2025-03-16	SKU0022	Shopee	2
SO0002921	2025-03-16	SKU0006	TikTok	2
SO0002922	2025-03-17	SKU0005	E-Store	1
SO0002923	2025-03-17	SKU0002	Shopee	4
SO0002924	2025-03-17	SKU0022	Lazada	6
SO0002925	2025-03-17	SKU0018	E-Store	2
SO0002926	2025-03-17	SKU0010	E-Store	5
SO0002927	2025-03-17	SKU0017	Lazada	4
SO0002928	2025-03-17	SKU0006	Lazada	2
SO0002929	2025-03-18	SKU0022	TikTok	6
SO0002930	2025-03-18	SKU0004	Shopee	1
SO0002931	2025-03-18	SKU0005	Lazada	6
SO0002932	2025-03-18	SKU0002	Shopee	4
SO0002933	2025-03-18	SKU0003	E-Store	2
SO0002934	2025-03-19	SKU0029	TikTok	1
SO0002935	2025-03-19	SKU0030	E-Store	2
SO0002936	2025-03-19	SKU0025	TikTok	1
SO0002937	2025-03-19	SKU0024	E-Store	4
SO0002938	2025-03-19	SKU0013	Shopee	3
SO0002939	2025-03-20	SKU0007	E-Store	2
SO0002940	2025-03-20	SKU0017	E-Store	2
SO0002941	2025-03-20	SKU0011	Lazada	3
SO0002942	2025-03-20	SKU0002	Lazada	2
SO0002943	2025-03-20	SKU0006	Lazada	2
SO0002944	2025-03-20	SKU0021	Lazada	1
SO0002945	2025-03-20	SKU0025	Shopee	2
SO0002946	2025-03-20	SKU0010	Lazada	5
SO0002947	2025-03-21	SKU0028	Lazada	2
SO0002948	2025-03-21	SKU0004	Shopee	1
SO0002949	2025-03-21	SKU0022	E-Store	1
SO0002950	2025-03-22	SKU0006	E-Store	1
SO0002951	2025-03-22	SKU0030	TikTok	4
SO0002952	2025-03-22	SKU0013	Project	2
SO0002953	2025-03-22	SKU0018	Project	2
SO0002954	2025-03-22	SKU0007	Lazada	2
SO0002955	2025-03-22	SKU0010	Lazada	7
SO0002956	2025-03-23	SKU0022	Lazada	3
SO0002957	2025-03-23	SKU0001	Lazada	4
SO0002958	2025-03-23	SKU0013	TikTok	2
SO0002959	2025-03-23	SKU0020	E-Store	1
SO0002960	2025-03-23	SKU0002	TikTok	1
SO0002961	2025-03-24	SKU0026	Lazada	3
SO0002962	2025-03-24	SKU0014	E-Store	2
SO0002963	2025-03-24	SKU0002	Lazada	2
SO0002964	2025-03-24	SKU0025	Lazada	1
SO0002965	2025-03-24	SKU0024	TikTok	6
SO0002966	2025-03-24	SKU0001	Project	2
SO0002967	2025-03-25	SKU0027	E-Store	1
SO0002968	2025-03-25	SKU0016	Lazada	1
SO0002969	2025-03-25	SKU0003	Project	5
SO0002970	2025-03-26	SKU0006	Lazada	1
SO0002971	2025-03-26	SKU0005	E-Store	1
SO0002972	2025-03-26	SKU0003	E-Store	4
SO0002973	2025-03-26	SKU0029	E-Store	3
SO0002974	2025-03-26	SKU0017	Project	4
SO0002975	2025-03-27	SKU0023	Lazada	1
SO0002976	2025-03-27	SKU0030	TikTok	1
SO0002977	2025-03-27	SKU0014	E-Store	1
SO0002978	2025-03-27	SKU0010	Lazada	3
SO0002979	2025-03-27	SKU0005	Lazada	3
SO0002980	2025-03-28	SKU0011	Lazada	3
SO0002981	2025-03-28	SKU0003	Project	2
SO0002982	2025-03-28	SKU0001	Lazada	3
SO0002983	2025-03-28	SKU0026	Shopee	2
SO0002984	2025-03-28	SKU0022	TikTok	1
SO0002985	2025-03-29	SKU0027	E-Store	1
SO0002986	2025-03-29	SKU0003	Shopee	1
SO0002987	2025-03-29	SKU0022	TikTok	4
SO0002988	2025-03-29	SKU0002	E-Store	3
SO0002989	2025-03-29	SKU0015	Lazada	2
SO0002990	2025-03-29	SKU0013	Shopee	5
SO0002991	2025-03-29	SKU0006	TikTok	1
SO0002992	2025-03-30	SKU0016	Project	1
SO0002993	2025-03-30	SKU0008	E-Store	1
SO0002994	2025-03-30	SKU0026	TikTok	2
SO0002995	2025-03-30	SKU0005	Shopee	6
SO0002996	2025-03-30	SKU0024	TikTok	4
SO0002997	2025-03-30	SKU0019	TikTok	1
SO0002998	2025-03-30	SKU0009	Shopee	2
SO0002999	2025-03-30	SKU0003	E-Store	2
SO0003000	2025-03-30	SKU0027	E-Store	5
SO0003001	2025-03-31	SKU0013	E-Store	5
SO0003002	2025-03-31	SKU0012	Shopee	2
SO0003003	2025-03-31	SKU0024	E-Store	4
SO0003004	2025-03-31	SKU0008	Lazada	1
SO0003005	2025-03-31	SKU0011	E-Store	1
SO0003006	2025-03-31	SKU0028	Shopee	2
SO0003007	2025-03-31	SKU0006	Project	2
SO0003008	2025-03-31	SKU0003	Shopee	1
SO0003009	2025-03-31	SKU0010	Shopee	2
SO0003010	2025-03-31	SKU0002	Lazada	4
SO0003011	2025-04-01	SKU0024	Shopee	1
SO0003012	2025-04-01	SKU0018	E-Store	2
SO0003013	2025-04-01	SKU0022	Lazada	1
SO0003014	2025-04-01	SKU0028	Project	4
SO0003015	2025-04-01	SKU0021	Shopee	1
SO0003016	2025-04-01	SKU0013	Project	2
SO0003017	2025-04-01	SKU0012	TikTok	1
SO0003018	2025-04-01	SKU0009	Lazada	4
SO0003019	2025-04-01	SKU0016	Project	1
SO0003020	2025-04-02	SKU0016	Shopee	2
SO0003021	2025-04-02	SKU0001	E-Store	3
SO0003022	2025-04-02	SKU0017	Lazada	2
SO0003023	2025-04-02	SKU0022	TikTok	3
SO0003024	2025-04-03	SKU0022	Shopee	3
SO0003025	2025-04-03	SKU0014	Project	4
SO0003026	2025-04-03	SKU0002	TikTok	3
SO0003027	2025-04-03	SKU0023	E-Store	3
SO0003028	2025-04-03	SKU0008	Lazada	1
SO0003029	2025-04-04	SKU0006	E-Store	3
SO0003030	2025-04-04	SKU0026	Lazada	2
SO0003031	2025-04-04	SKU0023	Lazada	2
SO0003032	2025-04-04	SKU0005	E-Store	5
SO0003033	2025-04-04	SKU0008	TikTok	1
SO0003034	2025-04-05	SKU0020	Shopee	2
SO0003035	2025-04-05	SKU0010	Shopee	1
SO0003036	2025-04-05	SKU0013	TikTok	4
SO0003037	2025-04-05	SKU0027	TikTok	2
SO0003038	2025-04-05	SKU0002	Lazada	2
SO0003039	2025-04-05	SKU0001	Lazada	3
SO0003040	2025-04-05	SKU0017	Project	3
SO0003041	2025-04-06	SKU0025	Lazada	3
SO0003042	2025-04-06	SKU0017	Project	4
SO0003043	2025-04-06	SKU0015	Shopee	1
SO0003044	2025-04-06	SKU0018	E-Store	2
SO0003045	2025-04-06	SKU0006	Lazada	2
SO0003046	2025-04-06	SKU0021	TikTok	1
SO0003047	2025-04-06	SKU0011	Shopee	1
SO0003048	2025-04-06	SKU0003	TikTok	4
SO0003049	2025-04-06	SKU0013	TikTok	4
SO0003050	2025-04-07	SKU0016	E-Store	1
SO0003051	2025-04-07	SKU0025	Shopee	3
SO0003052	2025-04-07	SKU0012	TikTok	1
SO0003053	2025-04-07	SKU0017	Lazada	1
SO0003054	2025-04-07	SKU0027	TikTok	2
SO0003055	2025-04-08	SKU0025	Lazada	2
SO0003056	2025-04-08	SKU0015	Lazada	1
SO0003057	2025-04-08	SKU0001	Shopee	1
SO0003058	2025-04-08	SKU0003	E-Store	2
SO0003059	2025-04-08	SKU0028	Shopee	4
SO0003060	2025-04-08	SKU0027	Shopee	2
SO0003061	2025-04-08	SKU0026	E-Store	2
SO0003062	2025-04-09	SKU0006	Project	1
SO0003063	2025-04-09	SKU0030	Project	2
SO0003064	2025-04-09	SKU0025	Shopee	1
SO0003065	2025-04-09	SKU0016	Shopee	1
SO0003066	2025-04-10	SKU0026	Shopee	1
SO0003067	2025-04-10	SKU0012	Shopee	2
SO0003068	2025-04-10	SKU0008	E-Store	1
SO0003069	2025-04-10	SKU0014	E-Store	1
SO0003070	2025-04-10	SKU0011	Project	3
SO0003071	2025-04-11	SKU0020	Lazada	1
SO0003072	2025-04-11	SKU0021	Shopee	1
SO0003073	2025-04-11	SKU0001	Project	2
SO0003074	2025-04-11	SKU0022	Shopee	1
SO0003075	2025-04-11	SKU0011	Shopee	2
SO0003076	2025-04-11	SKU0017	E-Store	6
SO0003077	2025-04-11	SKU0003	Lazada	2
SO0003078	2025-04-12	SKU0003	Shopee	2
SO0003079	2025-04-12	SKU0026	E-Store	1
SO0003080	2025-04-12	SKU0022	E-Store	1
SO0003081	2025-04-12	SKU0030	E-Store	2
SO0003082	2025-04-12	SKU0010	Project	3
SO0003083	2025-04-12	SKU0013	E-Store	2
SO0003084	2025-04-13	SKU0009	TikTok	3
SO0003085	2025-04-13	SKU0020	TikTok	2
SO0003086	2025-04-13	SKU0003	TikTok	2
SO0003087	2025-04-13	SKU0012	Shopee	1
SO0003088	2025-04-13	SKU0027	TikTok	3
SO0003089	2025-04-13	SKU0017	TikTok	2
SO0003090	2025-04-13	SKU0026	TikTok	1
SO0003091	2025-04-14	SKU0010	TikTok	1
SO0003092	2025-04-14	SKU0003	E-Store	4
SO0003093	2025-04-14	SKU0012	E-Store	2
SO0003094	2025-04-14	SKU0014	Shopee	1
SO0003095	2025-04-14	SKU0020	Project	3
SO0003096	2025-04-15	SKU0013	E-Store	1
SO0003097	2025-04-15	SKU0017	Lazada	5
SO0003098	2025-04-15	SKU0018	Project	2
SO0003099	2025-04-15	SKU0006	TikTok	3
SO0003100	2025-04-15	SKU0016	Lazada	2
SO0003101	2025-04-15	SKU0020	Lazada	1
SO0003102	2025-04-16	SKU0010	Shopee	2
SO0003103	2025-04-16	SKU0021	Lazada	1
SO0003104	2025-04-16	SKU0011	Project	4
SO0003105	2025-04-16	SKU0008	Shopee	3
SO0003106	2025-04-16	SKU0002	Shopee	4
SO0003107	2025-04-16	SKU0007	Lazada	1
SO0003108	2025-04-17	SKU0012	Project	1
SO0003109	2025-04-17	SKU0023	Shopee	1
SO0003110	2025-04-17	SKU0005	Lazada	1
SO0003111	2025-04-17	SKU0001	TikTok	3
SO0003112	2025-04-17	SKU0006	E-Store	1
SO0003113	2025-04-17	SKU0024	Shopee	1
SO0003114	2025-04-17	SKU0011	TikTok	1
SO0003115	2025-04-17	SKU0009	Shopee	1
SO0003116	2025-04-18	SKU0010	Project	3
SO0003117	2025-04-18	SKU0007	Project	2
SO0003118	2025-04-18	SKU0026	Project	2
SO0003119	2025-04-18	SKU0001	Lazada	5
SO0003120	2025-04-18	SKU0021	Shopee	1
SO0003121	2025-04-18	SKU0029	Shopee	4
SO0003122	2025-04-18	SKU0024	Project	3
SO0003123	2025-04-18	SKU0005	Lazada	6
SO0003124	2025-04-18	SKU0014	Project	1
SO0003125	2025-04-18	SKU0023	Shopee	2
SO0003126	2025-04-19	SKU0002	Shopee	3
SO0003127	2025-04-19	SKU0005	Shopee	4
SO0003128	2025-04-19	SKU0011	E-Store	2
SO0003129	2025-04-19	SKU0009	E-Store	2
SO0003130	2025-04-19	SKU0024	Lazada	6
SO0003131	2025-04-19	SKU0023	Shopee	2
SO0003132	2025-04-19	SKU0030	TikTok	1
SO0003133	2025-04-20	SKU0014	TikTok	2
SO0003134	2025-04-20	SKU0001	Shopee	2
SO0003135	2025-04-20	SKU0023	TikTok	2
SO0003136	2025-04-20	SKU0026	E-Store	1
SO0003137	2025-04-20	SKU0024	Shopee	2
SO0003138	2025-04-20	SKU0017	TikTok	4
SO0003139	2025-04-20	SKU0025	Lazada	1
SO0003140	2025-04-21	SKU0004	Shopee	1
SO0003141	2025-04-21	SKU0023	TikTok	1
SO0003142	2025-04-21	SKU0006	TikTok	2
SO0003143	2025-04-21	SKU0001	E-Store	2
SO0003144	2025-04-21	SKU0020	Lazada	5
SO0003145	2025-04-21	SKU0017	E-Store	2
SO0003146	2025-04-21	SKU0015	TikTok	2
SO0003147	2025-04-21	SKU0011	Shopee	1
SO0003148	2025-04-22	SKU0016	Shopee	3
SO0003149	2025-04-22	SKU0006	Project	1
SO0003150	2025-04-22	SKU0011	E-Store	5
SO0003151	2025-04-22	SKU0012	Project	1
SO0003152	2025-04-22	SKU0013	Project	3
SO0003153	2025-04-22	SKU0003	Lazada	2
SO0003154	2025-04-22	SKU0030	TikTok	4
SO0003155	2025-04-23	SKU0018	TikTok	2
SO0003156	2025-04-23	SKU0009	TikTok	2
SO0003157	2025-04-23	SKU0017	Lazada	4
SO0003158	2025-04-23	SKU0022	Shopee	3
SO0003159	2025-04-23	SKU0011	E-Store	6
SO0003160	2025-04-23	SKU0020	Shopee	1
SO0003161	2025-04-23	SKU0003	Shopee	2
SO0003162	2025-04-23	SKU0026	Shopee	1
SO0003163	2025-04-23	SKU0021	Lazada	1
SO0003164	2025-04-23	SKU0015	TikTok	5
SO0003165	2025-04-24	SKU0022	TikTok	1
SO0003166	2025-04-24	SKU0017	Lazada	2
SO0003167	2025-04-24	SKU0010	TikTok	3
SO0003168	2025-04-24	SKU0009	Shopee	1
SO0003169	2025-04-24	SKU0027	Project	2
SO0003170	2025-04-24	SKU0025	E-Store	1
SO0003171	2025-04-24	SKU0030	TikTok	1
SO0003172	2025-04-24	SKU0016	E-Store	1
SO0003173	2025-04-24	SKU0014	Lazada	1
SO0003174	2025-04-24	SKU0007	TikTok	1
SO0003175	2025-04-25	SKU0025	E-Store	4
SO0003176	2025-04-25	SKU0008	Lazada	1
SO0003177	2025-04-25	SKU0016	E-Store	2
SO0003178	2025-04-25	SKU0005	Shopee	2
SO0003179	2025-04-25	SKU0001	Shopee	5
SO0003180	2025-04-25	SKU0026	E-Store	1
SO0003181	2025-04-26	SKU0030	E-Store	3
SO0003182	2025-04-26	SKU0026	TikTok	4
SO0003183	2025-04-26	SKU0013	E-Store	3
SO0003184	2025-04-26	SKU0006	Shopee	1
SO0003185	2025-04-26	SKU0024	Shopee	1
SO0003186	2025-04-26	SKU0017	Lazada	1
SO0003187	2025-04-27	SKU0009	E-Store	2
SO0003188	2025-04-27	SKU0024	Project	6
SO0003189	2025-04-27	SKU0015	Lazada	1
SO0003190	2025-04-27	SKU0029	Lazada	1
SO0003191	2025-04-27	SKU0022	TikTok	2
SO0003192	2025-04-27	SKU0001	Shopee	1
SO0003193	2025-04-27	SKU0002	Shopee	2
SO0003194	2025-04-27	SKU0028	Shopee	3
SO0003195	2025-04-28	SKU0011	Lazada	3
SO0003196	2025-04-28	SKU0002	Project	2
SO0003197	2025-04-28	SKU0022	TikTok	3
SO0003198	2025-04-28	SKU0026	Project	3
SO0003199	2025-04-28	SKU0015	Project	2
SO0003200	2025-04-28	SKU0008	Project	3
SO0003201	2025-04-28	SKU0024	TikTok	2
SO0003202	2025-04-28	SKU0029	TikTok	3
SO0003203	2025-04-29	SKU0020	Lazada	1
SO0003204	2025-04-29	SKU0025	TikTok	3
SO0003205	2025-04-29	SKU0021	Project	1
SO0003206	2025-04-29	SKU0013	E-Store	4
SO0003207	2025-04-29	SKU0018	Shopee	1
SO0003208	2025-04-29	SKU0024	Shopee	2
SO0003209	2025-04-29	SKU0029	Shopee	5
SO0003210	2025-04-30	SKU0026	Shopee	2
SO0003211	2025-04-30	SKU0002	Lazada	1
SO0003212	2025-04-30	SKU0005	Lazada	6
SO0003213	2025-04-30	SKU0025	TikTok	3
SO0003214	2025-04-30	SKU0016	Lazada	1
SO0003215	2025-04-30	SKU0027	E-Store	3
SO0003216	2025-05-01	SKU0029	Shopee	2
SO0003217	2025-05-01	SKU0018	Project	1
SO0003218	2025-05-01	SKU0002	Lazada	5
SO0003219	2025-05-01	SKU0005	TikTok	1
SO0003220	2025-05-01	SKU0003	TikTok	2
SO0003221	2025-05-01	SKU0017	TikTok	2
SO0003222	2025-05-01	SKU0023	TikTok	3
SO0003223	2025-05-01	SKU0025	TikTok	4
SO0003224	2025-05-02	SKU0026	Shopee	1
SO0003225	2025-05-02	SKU0024	Project	2
SO0003226	2025-05-02	SKU0025	Shopee	2
SO0003227	2025-05-02	SKU0028	Project	3
SO0003228	2025-05-02	SKU0003	E-Store	2
SO0003229	2025-05-02	SKU0006	TikTok	1
SO0003230	2025-05-02	SKU0001	Lazada	4
SO0003231	2025-05-03	SKU0018	E-Store	4
SO0003232	2025-05-03	SKU0025	Lazada	6
SO0003233	2025-05-03	SKU0016	TikTok	3
SO0003234	2025-05-03	SKU0017	E-Store	6
SO0003235	2025-05-03	SKU0015	Shopee	1
SO0003236	2025-05-03	SKU0009	TikTok	1
SO0003237	2025-05-03	SKU0013	TikTok	4
SO0003238	2025-05-03	SKU0022	Shopee	1
SO0003239	2025-05-03	SKU0023	Lazada	1
SO0003240	2025-05-04	SKU0017	Lazada	1
SO0003241	2025-05-04	SKU0016	Shopee	2
SO0003242	2025-05-04	SKU0025	TikTok	4
SO0003243	2025-05-04	SKU0015	E-Store	1
SO0003244	2025-05-04	SKU0013	E-Store	2
SO0003245	2025-05-04	SKU0007	E-Store	1
SO0003246	2025-05-04	SKU0006	Shopee	2
SO0003247	2025-05-04	SKU0022	TikTok	6
SO0003248	2025-05-04	SKU0024	Lazada	3
SO0003249	2025-05-05	SKU0010	Shopee	3
SO0003250	2025-05-05	SKU0030	Lazada	3
SO0003251	2025-05-05	SKU0029	E-Store	2
SO0003252	2025-05-05	SKU0018	Shopee	1
SO0003253	2025-05-05	SKU0026	Project	1
SO0003254	2025-05-05	SKU0023	Lazada	4
SO0003255	2025-05-06	SKU0018	Shopee	1
SO0003256	2025-05-06	SKU0001	TikTok	4
SO0003257	2025-05-06	SKU0027	E-Store	1
SO0003258	2025-05-06	SKU0009	TikTok	3
SO0003259	2025-05-06	SKU0028	Lazada	2
SO0003260	2025-05-06	SKU0020	Shopee	1
SO0003261	2025-05-06	SKU0011	Shopee	2
SO0003262	2025-05-07	SKU0001	E-Store	3
SO0003263	2025-05-07	SKU0017	Shopee	2
SO0003264	2025-05-07	SKU0009	Project	1
SO0003265	2025-05-07	SKU0030	Lazada	1
SO0003266	2025-05-07	SKU0025	E-Store	1
SO0003267	2025-05-08	SKU0010	E-Store	1
SO0003268	2025-05-08	SKU0003	TikTok	5
SO0003269	2025-05-08	SKU0020	Shopee	1
SO0003270	2025-05-08	SKU0025	Lazada	1
SO0003271	2025-05-08	SKU0027	TikTok	2
SO0003272	2025-05-08	SKU0017	TikTok	3
SO0003273	2025-05-08	SKU0022	E-Store	5
SO0003274	2025-05-09	SKU0013	E-Store	2
SO0003275	2025-05-09	SKU0009	Project	2
SO0003276	2025-05-09	SKU0006	Lazada	1
SO0003277	2025-05-09	SKU0011	TikTok	3
SO0003278	2025-05-09	SKU0015	E-Store	1
SO0003279	2025-05-09	SKU0008	Shopee	4
SO0003280	2025-05-10	SKU0018	Lazada	1
SO0003281	2025-05-10	SKU0023	Project	2
SO0003282	2025-05-10	SKU0008	TikTok	1
SO0003283	2025-05-10	SKU0030	E-Store	2
SO0003284	2025-05-10	SKU0022	Project	3
SO0003285	2025-05-10	SKU0009	TikTok	2
SO0003286	2025-05-10	SKU0006	Shopee	1
SO0003287	2025-05-11	SKU0001	Lazada	4
SO0003288	2025-05-11	SKU0011	E-Store	2
SO0003289	2025-05-11	SKU0018	E-Store	1
SO0003290	2025-05-11	SKU0017	Project	3
SO0003291	2025-05-11	SKU0029	TikTok	4
SO0003292	2025-05-11	SKU0005	E-Store	3
SO0003293	2025-05-11	SKU0013	E-Store	6
SO0003294	2025-05-12	SKU0025	Project	1
SO0003295	2025-05-12	SKU0016	Shopee	5
SO0003296	2025-05-12	SKU0002	Shopee	3
SO0003297	2025-05-12	SKU0022	TikTok	5
SO0003298	2025-05-12	SKU0018	Lazada	1
SO0003299	2025-05-13	SKU0023	TikTok	1
SO0003300	2025-05-13	SKU0026	E-Store	2
SO0003301	2025-05-13	SKU0014	Lazada	1
SO0003302	2025-05-13	SKU0013	Project	3
SO0003303	2025-05-13	SKU0002	Lazada	3
SO0003304	2025-05-14	SKU0025	Shopee	1
SO0003305	2025-05-14	SKU0029	E-Store	4
SO0003306	2025-05-14	SKU0006	TikTok	1
SO0003307	2025-05-14	SKU0028	E-Store	3
SO0003308	2025-05-14	SKU0004	E-Store	1
SO0003309	2025-05-14	SKU0018	Lazada	1
SO0003310	2025-05-15	SKU0005	Shopee	5
SO0003311	2025-05-15	SKU0020	Lazada	2
SO0003312	2025-05-15	SKU0008	TikTok	1
SO0003313	2025-05-15	SKU0029	Shopee	2
SO0003314	2025-05-15	SKU0022	E-Store	3
SO0003315	2025-05-15	SKU0018	TikTok	2
SO0003316	2025-05-15	SKU0021	Lazada	1
SO0003317	2025-05-16	SKU0027	Lazada	1
SO0003318	2025-05-16	SKU0003	TikTok	2
SO0003319	2025-05-16	SKU0024	Lazada	3
SO0003320	2025-05-16	SKU0002	E-Store	2
SO0003321	2025-05-16	SKU0017	E-Store	5
SO0003322	2025-05-17	SKU0001	E-Store	3
SO0003323	2025-05-17	SKU0026	Shopee	1
SO0003324	2025-05-17	SKU0007	Project	1
SO0003325	2025-05-18	SKU0030	Lazada	2
SO0003326	2025-05-18	SKU0021	E-Store	2
SO0003327	2025-05-18	SKU0017	Lazada	1
SO0003328	2025-05-18	SKU0001	E-Store	4
SO0003329	2025-05-18	SKU0027	TikTok	1
SO0003330	2025-05-18	SKU0024	Shopee	4
SO0003331	2025-05-18	SKU0013	E-Store	1
SO0003332	2025-05-18	SKU0006	TikTok	1
SO0003333	2025-05-18	SKU0003	Project	1
SO0003334	2025-05-18	SKU0028	TikTok	7
SO0003335	2025-05-18	SKU0009	E-Store	2
SO0003336	2025-05-19	SKU0017	Lazada	2
SO0003337	2025-05-19	SKU0020	Shopee	3
SO0003338	2025-05-19	SKU0009	Shopee	1
SO0003339	2025-05-19	SKU0024	Project	4
SO0003340	2025-05-19	SKU0001	TikTok	2
SO0003341	2025-05-19	SKU0002	Shopee	3
SO0003342	2025-05-19	SKU0025	TikTok	2
SO0003343	2025-05-19	SKU0026	Lazada	2
SO0003344	2025-05-19	SKU0030	Shopee	4
SO0003345	2025-05-20	SKU0012	Shopee	1
SO0003346	2025-05-20	SKU0005	Shopee	3
SO0003347	2025-05-20	SKU0017	Shopee	3
SO0003348	2025-05-20	SKU0001	Shopee	2
SO0003349	2025-05-20	SKU0009	E-Store	2
SO0003350	2025-05-20	SKU0004	E-Store	1
SO0003351	2025-05-20	SKU0030	Shopee	1
SO0003352	2025-05-21	SKU0016	Lazada	1
SO0003353	2025-05-21	SKU0017	TikTok	2
SO0003354	2025-05-21	SKU0014	TikTok	1
SO0003355	2025-05-22	SKU0001	E-Store	2
SO0003356	2025-05-22	SKU0015	Shopee	1
SO0003357	2025-05-22	SKU0025	E-Store	1
SO0003358	2025-05-22	SKU0003	Lazada	3
SO0003359	2025-05-22	SKU0028	Lazada	4
SO0003360	2025-05-22	SKU0021	Project	1
SO0003361	2025-05-22	SKU0029	TikTok	1
SO0003362	2025-05-22	SKU0002	E-Store	5
SO0003363	2025-05-22	SKU0010	TikTok	1
SO0003364	2025-05-22	SKU0024	Shopee	1
SO0003365	2025-05-22	SKU0027	Project	3
SO0003366	2025-05-23	SKU0020	Shopee	1
SO0003367	2025-05-23	SKU0026	Shopee	2
SO0003368	2025-05-23	SKU0001	E-Store	2
SO0003369	2025-05-23	SKU0002	Project	4
SO0003370	2025-05-23	SKU0015	Shopee	1
SO0003371	2025-05-24	SKU0013	Lazada	1
SO0003372	2025-05-24	SKU0011	Lazada	5
SO0003373	2025-05-24	SKU0018	Lazada	2
SO0003374	2025-05-24	SKU0028	Shopee	6
SO0003375	2025-05-24	SKU0016	E-Store	2
SO0003376	2025-05-24	SKU0024	TikTok	5
SO0003377	2025-05-24	SKU0029	Lazada	3
SO0003378	2025-05-24	SKU0023	Shopee	2
SO0003379	2025-05-25	SKU0026	Shopee	2
SO0003380	2025-05-25	SKU0018	TikTok	1
SO0003381	2025-05-25	SKU0013	Lazada	2
SO0003382	2025-05-25	SKU0009	Shopee	4
SO0003383	2025-05-25	SKU0024	TikTok	4
SO0003384	2025-05-25	SKU0002	Lazada	1
SO0003385	2025-05-25	SKU0023	TikTok	3
SO0003386	2025-05-25	SKU0025	Lazada	2
SO0003387	2025-05-25	SKU0004	E-Store	2
SO0003388	2025-05-25	SKU0027	Project	2
SO0003389	2025-05-25	SKU0014	Shopee	3
SO0003390	2025-05-25	SKU0017	E-Store	2
SO0003391	2025-05-26	SKU0022	E-Store	1
SO0003392	2025-05-26	SKU0025	TikTok	6
SO0003393	2025-05-26	SKU0003	Shopee	3
SO0003394	2025-05-26	SKU0005	Project	6
SO0003395	2025-05-26	SKU0008	Lazada	1
SO0003396	2025-05-26	SKU0029	TikTok	4
SO0003397	2025-05-26	SKU0016	Project	1
SO0003398	2025-05-26	SKU0015	TikTok	4
SO0003399	2025-05-27	SKU0017	Lazada	5
SO0003400	2025-05-27	SKU0011	Lazada	1
SO0003401	2025-05-27	SKU0010	TikTok	1
SO0003402	2025-05-28	SKU0003	Shopee	4
SO0003403	2025-05-28	SKU0025	Shopee	2
SO0003404	2025-05-28	SKU0001	Lazada	2
SO0003405	2025-05-28	SKU0006	TikTok	2
SO0003406	2025-05-28	SKU0008	Shopee	1
SO0003407	2025-05-28	SKU0029	Shopee	2
SO0003408	2025-05-28	SKU0021	Project	1
SO0003409	2025-05-28	SKU0005	E-Store	1
SO0003410	2025-05-28	SKU0017	Project	3
SO0003411	2025-05-29	SKU0012	TikTok	1
SO0003412	2025-05-29	SKU0024	Shopee	4
SO0003413	2025-05-29	SKU0029	Project	1
SO0003414	2025-05-29	SKU0023	E-Store	5
SO0003415	2025-05-29	SKU0022	E-Store	5
SO0003416	2025-05-30	SKU0003	Shopee	2
SO0003417	2025-05-30	SKU0024	Shopee	3
SO0003418	2025-05-30	SKU0013	Shopee	2
SO0003419	2025-05-30	SKU0020	TikTok	1
SO0003420	2025-05-30	SKU0007	Shopee	1
SO0003421	2025-05-30	SKU0011	Shopee	3
SO0003422	2025-05-30	SKU0002	Shopee	5
SO0003423	2025-05-30	SKU0029	TikTok	2
SO0003424	2025-05-31	SKU0005	Project	3
SO0003425	2025-05-31	SKU0012	Lazada	1
SO0003426	2025-05-31	SKU0004	Project	1
SO0003427	2025-05-31	SKU0003	Shopee	5
SO0003428	2025-05-31	SKU0022	E-Store	3
SO0003429	2025-05-31	SKU0029	Shopee	1
SO0003430	2025-05-31	SKU0023	TikTok	6
SO0003431	2025-05-31	SKU0027	Shopee	2
SO0003432	2025-05-31	SKU0020	Shopee	1
SO0003433	2025-06-01	SKU0009	E-Store	1
SO0003434	2025-06-01	SKU0021	Lazada	1
SO0003435	2025-06-01	SKU0014	Project	1
SO0003436	2025-06-01	SKU0024	Project	4
SO0003437	2025-06-01	SKU0005	Shopee	1
SO0003438	2025-06-01	SKU0010	E-Store	1
SO0003439	2025-06-02	SKU0011	Shopee	4
SO0003440	2025-06-02	SKU0026	Shopee	5
SO0003441	2025-06-02	SKU0002	Shopee	4
SO0003442	2025-06-02	SKU0001	TikTok	1
SO0003443	2025-06-02	SKU0019	Shopee	1
SO0003444	2025-06-03	SKU0024	Lazada	1
SO0003445	2025-06-03	SKU0015	Shopee	3
SO0003446	2025-06-03	SKU0028	E-Store	1
SO0003447	2025-06-03	SKU0010	Shopee	1
SO0003448	2025-06-03	SKU0002	E-Store	2
SO0003449	2025-06-03	SKU0019	E-Store	1
SO0003450	2025-06-03	SKU0017	TikTok	3
SO0003451	2025-06-04	SKU0013	Lazada	2
SO0003452	2025-06-04	SKU0002	E-Store	1
SO0003453	2025-06-04	SKU0001	E-Store	4
SO0003454	2025-06-04	SKU0029	TikTok	2
SO0003455	2025-06-04	SKU0025	Project	2
SO0003456	2025-06-04	SKU0023	Lazada	1
SO0003457	2025-06-05	SKU0003	Shopee	2
SO0003458	2025-06-05	SKU0013	Project	2
SO0003459	2025-06-05	SKU0017	Project	3
SO0003460	2025-06-05	SKU0028	Project	1
SO0003461	2025-06-05	SKU0022	TikTok	1
SO0003462	2025-06-05	SKU0014	Project	2
SO0003463	2025-06-05	SKU0021	TikTok	1
SO0003464	2025-06-05	SKU0029	Shopee	3
SO0003465	2025-06-06	SKU0026	Shopee	2
SO0003466	2025-06-06	SKU0001	Shopee	2
SO0003467	2025-06-06	SKU0012	Project	1
SO0003468	2025-06-06	SKU0010	Project	2
SO0003469	2025-06-07	SKU0010	Lazada	1
SO0003470	2025-06-07	SKU0002	E-Store	3
SO0003471	2025-06-07	SKU0005	E-Store	4
SO0003472	2025-06-07	SKU0028	Project	5
SO0003473	2025-06-07	SKU0008	Shopee	2
SO0003474	2025-06-08	SKU0005	E-Store	4
SO0003475	2025-06-08	SKU0001	E-Store	5
SO0003476	2025-06-08	SKU0002	E-Store	3
SO0003477	2025-06-08	SKU0012	Lazada	2
SO0003478	2025-06-08	SKU0027	Project	2
SO0003479	2025-06-08	SKU0006	Project	1
SO0003480	2025-06-09	SKU0028	E-Store	4
SO0003481	2025-06-09	SKU0018	Shopee	1
SO0003482	2025-06-09	SKU0027	Lazada	2
SO0003483	2025-06-09	SKU0003	TikTok	3
SO0003484	2025-06-09	SKU0002	TikTok	2
SO0003485	2025-06-10	SKU0028	Shopee	3
SO0003486	2025-06-10	SKU0004	Shopee	1
SO0003487	2025-06-10	SKU0021	Shopee	2
SO0003488	2025-06-10	SKU0006	Lazada	3
SO0003489	2025-06-10	SKU0010	Project	1
SO0003490	2025-06-10	SKU0023	Project	2
SO0003491	2025-06-11	SKU0010	TikTok	2
SO0003492	2025-06-11	SKU0011	Project	5
SO0003493	2025-06-11	SKU0006	Project	2
SO0003494	2025-06-11	SKU0014	Lazada	3
SO0003495	2025-06-11	SKU0009	Shopee	1
SO0003496	2025-06-11	SKU0024	Project	3
SO0003497	2025-06-11	SKU0003	Lazada	2
SO0003498	2025-06-12	SKU0004	E-Store	1
SO0003499	2025-06-12	SKU0005	TikTok	3
SO0003500	2025-06-12	SKU0028	Shopee	1
SO0003501	2025-06-12	SKU0021	TikTok	4
SO0003502	2025-06-12	SKU0013	Lazada	3
SO0003503	2025-06-13	SKU0009	Project	1
SO0003504	2025-06-13	SKU0001	Shopee	2
SO0003505	2025-06-13	SKU0021	Shopee	1
SO0003506	2025-06-13	SKU0029	E-Store	2
SO0003507	2025-06-13	SKU0015	Lazada	1
SO0003508	2025-06-13	SKU0005	Shopee	4
SO0003509	2025-06-13	SKU0020	TikTok	2
SO0003510	2025-06-13	SKU0011	E-Store	5
SO0003511	2025-06-13	SKU0003	E-Store	4
SO0003512	2025-06-13	SKU0030	Shopee	5
SO0003513	2025-06-14	SKU0024	TikTok	2
SO0003514	2025-06-14	SKU0003	TikTok	1
SO0003515	2025-06-14	SKU0025	E-Store	1
SO0003516	2025-06-14	SKU0016	Shopee	1
SO0003517	2025-06-14	SKU0028	TikTok	2
SO0003518	2025-06-14	SKU0001	TikTok	1
SO0003519	2025-06-14	SKU0007	Lazada	1
SO0003520	2025-06-15	SKU0022	TikTok	4
SO0003521	2025-06-15	SKU0008	TikTok	3
SO0003522	2025-06-15	SKU0011	E-Store	2
SO0003523	2025-06-15	SKU0016	Lazada	1
SO0003524	2025-06-15	SKU0006	Lazada	1
SO0003525	2025-06-15	SKU0028	Lazada	4
SO0003526	2025-06-15	SKU0018	Shopee	1
SO0003527	2025-06-15	SKU0003	Lazada	4
SO0003528	2025-06-15	SKU0027	Shopee	1
SO0003529	2025-06-16	SKU0001	E-Store	1
SO0003530	2025-06-16	SKU0014	E-Store	2
SO0003531	2025-06-16	SKU0008	TikTok	1
SO0003532	2025-06-16	SKU0005	TikTok	3
SO0003533	2025-06-16	SKU0009	Lazada	3
SO0003534	2025-06-17	SKU0015	E-Store	2
SO0003535	2025-06-17	SKU0011	TikTok	1
SO0003536	2025-06-17	SKU0020	E-Store	1
SO0003537	2025-06-17	SKU0003	Lazada	3
SO0003538	2025-06-17	SKU0014	Shopee	2
SO0003539	2025-06-17	SKU0013	TikTok	2
SO0003540	2025-06-17	SKU0029	TikTok	3
SO0003541	2025-06-18	SKU0023	Shopee	3
SO0003542	2025-06-18	SKU0017	Shopee	5
SO0003543	2025-06-18	SKU0028	Lazada	3
SO0003544	2025-06-18	SKU0012	E-Store	2
SO0003545	2025-06-18	SKU0026	Project	3
SO0003546	2025-06-18	SKU0015	Shopee	1
SO0003547	2025-06-19	SKU0027	Shopee	3
SO0003548	2025-06-19	SKU0026	E-Store	2
SO0003549	2025-06-19	SKU0013	TikTok	1
SO0003550	2025-06-20	SKU0010	Shopee	4
SO0003551	2025-06-20	SKU0024	E-Store	5
SO0003552	2025-06-20	SKU0025	Shopee	1
SO0003553	2025-06-20	SKU0030	E-Store	1
SO0003554	2025-06-20	SKU0027	Shopee	2
SO0003555	2025-06-20	SKU0001	TikTok	1
SO0003556	2025-06-20	SKU0003	Shopee	3
SO0003557	2025-06-20	SKU0018	E-Store	1
SO0003558	2025-06-21	SKU0015	Lazada	1
SO0003559	2025-06-21	SKU0029	Lazada	3
SO0003560	2025-06-21	SKU0021	Shopee	1
SO0003561	2025-06-21	SKU0016	Project	1
SO0003562	2025-06-21	SKU0005	E-Store	4
SO0003563	2025-06-21	SKU0020	Shopee	1
SO0003564	2025-06-21	SKU0011	TikTok	1
SO0003565	2025-06-21	SKU0026	TikTok	1
SO0003566	2025-06-21	SKU0027	E-Store	2
SO0003567	2025-06-21	SKU0024	Shopee	3
SO0003568	2025-06-22	SKU0021	Shopee	2
SO0003569	2025-06-22	SKU0023	E-Store	3
SO0003570	2025-06-22	SKU0026	Project	3
SO0003571	2025-06-23	SKU0009	Project	2
SO0003572	2025-06-23	SKU0001	Lazada	4
SO0003573	2025-06-23	SKU0021	E-Store	2
SO0003574	2025-06-23	SKU0020	TikTok	1
SO0003575	2025-06-23	SKU0015	E-Store	2
SO0003576	2025-06-24	SKU0021	Shopee	1
SO0003577	2025-06-24	SKU0018	TikTok	1
SO0003578	2025-06-24	SKU0008	Lazada	1
SO0003579	2025-06-24	SKU0024	E-Store	2
SO0003580	2025-06-24	SKU0005	Lazada	2
SO0003581	2025-06-24	SKU0010	Project	1
SO0003582	2025-06-24	SKU0014	Project	1
SO0003583	2025-06-24	SKU0001	TikTok	2
SO0003584	2025-06-24	SKU0003	Shopee	3
SO0003585	2025-06-24	SKU0017	Project	4
SO0003586	2025-06-25	SKU0005	Shopee	2
SO0003587	2025-06-25	SKU0025	Shopee	2
SO0003588	2025-06-25	SKU0023	TikTok	1
SO0003589	2025-06-25	SKU0004	TikTok	1
SO0003590	2025-06-25	SKU0024	E-Store	2
SO0003591	2025-06-25	SKU0021	TikTok	1
SO0003592	2025-06-26	SKU0020	Shopee	1
SO0003593	2025-06-26	SKU0029	TikTok	1
SO0003594	2025-06-26	SKU0028	Shopee	6
SO0003595	2025-06-26	SKU0002	Lazada	1
SO0003596	2025-06-26	SKU0017	TikTok	2
SO0003597	2025-06-26	SKU0026	Lazada	3
SO0003598	2025-06-26	SKU0003	E-Store	4
SO0003599	2025-06-26	SKU0024	E-Store	3
SO0003600	2025-06-27	SKU0026	E-Store	2
SO0003601	2025-06-27	SKU0010	Lazada	1
SO0003602	2025-06-27	SKU0016	E-Store	1
SO0003603	2025-06-27	SKU0008	Lazada	3
SO0003604	2025-06-27	SKU0023	Project	1
SO0003605	2025-06-27	SKU0009	Lazada	2
SO0003606	2025-06-27	SKU0011	Project	1
SO0003607	2025-06-27	SKU0022	E-Store	8
SO0003608	2025-06-28	SKU0006	E-Store	2
SO0003609	2025-06-28	SKU0009	E-Store	1
SO0003610	2025-06-28	SKU0005	TikTok	2
SO0003611	2025-06-28	SKU0012	Project	2
SO0003612	2025-06-28	SKU0008	TikTok	2
SO0003613	2025-06-28	SKU0027	Lazada	1
SO0003614	2025-06-28	SKU0029	E-Store	4
SO0003615	2025-06-28	SKU0020	Shopee	1
SO0003616	2025-06-28	SKU0010	Project	1
SO0003617	2025-06-29	SKU0005	E-Store	4
SO0003618	2025-06-29	SKU0013	Shopee	2
SO0003619	2025-06-29	SKU0006	E-Store	3
SO0003620	2025-06-29	SKU0028	TikTok	1
SO0003621	2025-06-29	SKU0011	Shopee	1
SO0003622	2025-06-29	SKU0026	Project	1
SO0003623	2025-06-29	SKU0002	E-Store	4
SO0003624	2025-06-30	SKU0025	Lazada	1
SO0003625	2025-06-30	SKU0011	Shopee	2
SO0003626	2025-06-30	SKU0024	E-Store	1
SO0003627	2025-06-30	SKU0003	TikTok	1
SO0003628	2025-06-30	SKU0023	Shopee	3
SO0003629	2025-06-30	SKU0013	Project	2
SO0003630	2025-06-30	SKU0029	Project	3
SO0003631	2025-06-30	SKU0001	Project	1
SO0003632	2025-07-01	SKU0002	E-Store	2
SO0003633	2025-07-01	SKU0028	Shopee	5
SO0003634	2025-07-01	SKU0009	Shopee	1
SO0003635	2025-07-01	SKU0016	Lazada	1
SO0003636	2025-07-02	SKU0023	TikTok	3
SO0003637	2025-07-02	SKU0009	E-Store	4
SO0003638	2025-07-02	SKU0006	Shopee	1
SO0003639	2025-07-02	SKU0028	Lazada	1
SO0003640	2025-07-02	SKU0003	E-Store	3
SO0003641	2025-07-02	SKU0027	Lazada	3
SO0003642	2025-07-03	SKU0002	E-Store	2
SO0003643	2025-07-03	SKU0029	E-Store	3
SO0003644	2025-07-03	SKU0009	Project	4
SO0003645	2025-07-03	SKU0026	E-Store	1
SO0003646	2025-07-03	SKU0010	Shopee	1
SO0003647	2025-07-03	SKU0016	Project	1
SO0003648	2025-07-03	SKU0005	Shopee	7
SO0003649	2025-07-03	SKU0024	Lazada	3
SO0003650	2025-07-04	SKU0003	Shopee	4
SO0003651	2025-07-04	SKU0002	E-Store	3
SO0003652	2025-07-04	SKU0005	Shopee	3
SO0003653	2025-07-04	SKU0022	E-Store	1
SO0003654	2025-07-04	SKU0025	Shopee	2
SO0003655	2025-07-04	SKU0024	Shopee	4
SO0003656	2025-07-04	SKU0013	Shopee	2
SO0003657	2025-07-05	SKU0008	Shopee	1
SO0003658	2025-07-05	SKU0029	Project	3
SO0003659	2025-07-05	SKU0023	Shopee	3
SO0003660	2025-07-05	SKU0024	TikTok	6
SO0003661	2025-07-05	SKU0002	Shopee	1
SO0003662	2025-07-05	SKU0017	E-Store	4
SO0003663	2025-07-05	SKU0021	E-Store	2
SO0003664	2025-07-05	SKU0025	TikTok	4
SO0003665	2025-07-05	SKU0020	E-Store	1
SO0003666	2025-07-05	SKU0028	Lazada	3
SO0003667	2025-07-06	SKU0022	Project	5
SO0003668	2025-07-06	SKU0010	TikTok	1
SO0003669	2025-07-06	SKU0005	Lazada	1
SO0003670	2025-07-06	SKU0011	Project	1
SO0003671	2025-07-06	SKU0023	Shopee	3
SO0003672	2025-07-06	SKU0007	Shopee	1
SO0003673	2025-07-06	SKU0017	Shopee	3
SO0003674	2025-07-06	SKU0006	TikTok	2
SO0003675	2025-07-06	SKU0003	Lazada	6
SO0003676	2025-07-06	SKU0012	TikTok	1
SO0003677	2025-07-06	SKU0001	E-Store	3
SO0003678	2025-07-06	SKU0021	E-Store	2
SO0003679	2025-07-07	SKU0028	E-Store	2
SO0003680	2025-07-07	SKU0020	Project	1
SO0003681	2025-07-07	SKU0015	TikTok	2
SO0003682	2025-07-07	SKU0022	E-Store	4
SO0003683	2025-07-07	SKU0011	Project	2
SO0003684	2025-07-07	SKU0019	Project	1
SO0003685	2025-07-08	SKU0008	Project	1
SO0003686	2025-07-08	SKU0024	Shopee	5
SO0003687	2025-07-08	SKU0027	Shopee	1
SO0003688	2025-07-08	SKU0030	Lazada	2
SO0003689	2025-07-09	SKU0006	Shopee	2
SO0003690	2025-07-09	SKU0025	Shopee	4
SO0003691	2025-07-09	SKU0014	Lazada	1
SO0003692	2025-07-09	SKU0017	Lazada	6
SO0003693	2025-07-09	SKU0022	Lazada	3
SO0003694	2025-07-09	SKU0008	Shopee	1
SO0003695	2025-07-10	SKU0014	TikTok	1
SO0003696	2025-07-10	SKU0002	Shopee	1
SO0003697	2025-07-10	SKU0020	Lazada	1
SO0003698	2025-07-10	SKU0030	Lazada	2
SO0003699	2025-07-11	SKU0005	TikTok	1
SO0003700	2025-07-11	SKU0013	TikTok	5
SO0003701	2025-07-11	SKU0023	TikTok	5
SO0003702	2025-07-11	SKU0025	Shopee	5
SO0003703	2025-07-11	SKU0004	Lazada	1
SO0003704	2025-07-11	SKU0026	Shopee	1
SO0003705	2025-07-11	SKU0010	Shopee	2
SO0003706	2025-07-11	SKU0001	E-Store	1
SO0003707	2025-07-11	SKU0008	Project	2
SO0003708	2025-07-11	SKU0011	Project	3
SO0003709	2025-07-12	SKU0008	TikTok	3
SO0003710	2025-07-12	SKU0002	Lazada	3
SO0003711	2025-07-12	SKU0028	Shopee	4
SO0003712	2025-07-12	SKU0018	Shopee	1
SO0003713	2025-07-12	SKU0029	E-Store	2
SO0003714	2025-07-12	SKU0011	E-Store	2
SO0003715	2025-07-12	SKU0013	Lazada	3
SO0003716	2025-07-13	SKU0001	Lazada	2
SO0003717	2025-07-13	SKU0029	Lazada	3
SO0003718	2025-07-13	SKU0014	E-Store	1
SO0003719	2025-07-13	SKU0027	Project	1
SO0003720	2025-07-13	SKU0019	Shopee	1
SO0003721	2025-07-13	SKU0005	Lazada	5
SO0003722	2025-07-14	SKU0005	Lazada	1
SO0003723	2025-07-14	SKU0025	Shopee	3
SO0003724	2025-07-14	SKU0013	Shopee	2
SO0003725	2025-07-14	SKU0002	E-Store	1
SO0003726	2025-07-14	SKU0030	Shopee	1
SO0003727	2025-07-14	SKU0010	Lazada	3
SO0003728	2025-07-14	SKU0021	Shopee	2
SO0003729	2025-07-14	SKU0001	Lazada	5
SO0003730	2025-07-15	SKU0026	Shopee	2
SO0003731	2025-07-15	SKU0015	E-Store	1
SO0003732	2025-07-15	SKU0005	Lazada	8
SO0003733	2025-07-15	SKU0016	Lazada	1
SO0003734	2025-07-15	SKU0001	E-Store	2
SO0003735	2025-07-15	SKU0018	E-Store	1
SO0003736	2025-07-15	SKU0010	Lazada	2
SO0003737	2025-07-16	SKU0017	TikTok	2
SO0003738	2025-07-16	SKU0018	Shopee	1
SO0003739	2025-07-16	SKU0024	Shopee	3
SO0003740	2025-07-16	SKU0028	E-Store	1
SO0003741	2025-07-16	SKU0011	Shopee	2
SO0003742	2025-07-16	SKU0013	TikTok	3
SO0003743	2025-07-16	SKU0010	Lazada	1
SO0003744	2025-07-17	SKU0003	TikTok	2
SO0003745	2025-07-17	SKU0012	TikTok	1
SO0003746	2025-07-17	SKU0017	Project	2
SO0003747	2025-07-17	SKU0030	TikTok	2
SO0003748	2025-07-17	SKU0018	Shopee	1
SO0003749	2025-07-17	SKU0015	Shopee	2
SO0003750	2025-07-17	SKU0011	Project	2
SO0003751	2025-07-18	SKU0027	Project	4
SO0003752	2025-07-18	SKU0011	E-Store	1
SO0003753	2025-07-18	SKU0020	Shopee	1
SO0003754	2025-07-18	SKU0001	Shopee	2
SO0003755	2025-07-18	SKU0025	Shopee	1
SO0003756	2025-07-18	SKU0029	E-Store	1
SO0003757	2025-07-18	SKU0022	TikTok	2
SO0003758	2025-07-18	SKU0016	E-Store	3
SO0003759	2025-07-19	SKU0028	Project	1
SO0003760	2025-07-19	SKU0022	E-Store	1
SO0003761	2025-07-19	SKU0001	Lazada	3
SO0003762	2025-07-19	SKU0023	E-Store	1
SO0003763	2025-07-19	SKU0002	TikTok	4
SO0003764	2025-07-20	SKU0012	Lazada	1
SO0003765	2025-07-20	SKU0025	TikTok	5
SO0003766	2025-07-20	SKU0005	E-Store	1
SO0003767	2025-07-20	SKU0011	E-Store	3
SO0003768	2025-07-20	SKU0013	Lazada	3
SO0003769	2025-07-20	SKU0017	TikTok	6
SO0003770	2025-07-21	SKU0012	Lazada	3
SO0003771	2025-07-21	SKU0003	Shopee	4
SO0003772	2025-07-21	SKU0024	TikTok	1
SO0003773	2025-07-21	SKU0009	Project	2
SO0003774	2025-07-21	SKU0023	Lazada	2
SO0003775	2025-07-21	SKU0008	Shopee	2
SO0003776	2025-07-22	SKU0021	TikTok	1
SO0003777	2025-07-22	SKU0020	Lazada	2
SO0003778	2025-07-22	SKU0005	TikTok	2
SO0003779	2025-07-22	SKU0015	Lazada	2
SO0003780	2025-07-22	SKU0009	Lazada	1
SO0003781	2025-07-22	SKU0012	Shopee	3
SO0003782	2025-07-22	SKU0028	TikTok	2
SO0003783	2025-07-22	SKU0022	Shopee	2
SO0003784	2025-07-22	SKU0018	Lazada	1
SO0003785	2025-07-22	SKU0025	E-Store	3
SO0003786	2025-07-23	SKU0024	Project	2
SO0003787	2025-07-23	SKU0008	Shopee	1
SO0003788	2025-07-23	SKU0014	E-Store	2
SO0003789	2025-07-23	SKU0026	Lazada	3
SO0003790	2025-07-23	SKU0016	TikTok	2
SO0003791	2025-07-23	SKU0018	E-Store	1
SO0003792	2025-07-23	SKU0001	Shopee	1
SO0003793	2025-07-23	SKU0013	Lazada	1
SO0003794	2025-07-24	SKU0018	Shopee	1
SO0003795	2025-07-24	SKU0006	Shopee	3
SO0003796	2025-07-24	SKU0030	Shopee	1
SO0003797	2025-07-24	SKU0027	E-Store	1
SO0003798	2025-07-24	SKU0023	E-Store	2
SO0003799	2025-07-25	SKU0001	E-Store	1
SO0003800	2025-07-25	SKU0023	E-Store	1
SO0003801	2025-07-25	SKU0017	E-Store	7
SO0003802	2025-07-25	SKU0002	E-Store	4
SO0003803	2025-07-26	SKU0022	E-Store	3
SO0003804	2025-07-26	SKU0018	Lazada	2
SO0003805	2025-07-26	SKU0025	Shopee	5
SO0003806	2025-07-26	SKU0014	TikTok	1
SO0003807	2025-07-26	SKU0024	TikTok	1
SO0003808	2025-07-26	SKU0008	TikTok	2
SO0003809	2025-07-26	SKU0012	Lazada	1
SO0003810	2025-07-26	SKU0005	TikTok	4
SO0003811	2025-07-26	SKU0010	TikTok	4
SO0003812	2025-07-27	SKU0002	TikTok	2
SO0003813	2025-07-27	SKU0030	Lazada	1
SO0003814	2025-07-27	SKU0003	E-Store	2
SO0003815	2025-07-27	SKU0017	Lazada	3
SO0003816	2025-07-27	SKU0026	Project	1
SO0003817	2025-07-28	SKU0022	Project	1
SO0003818	2025-07-28	SKU0017	E-Store	1
SO0003819	2025-07-28	SKU0024	E-Store	4
SO0003820	2025-07-28	SKU0005	TikTok	7
SO0003821	2025-07-28	SKU0002	Shopee	2
SO0003822	2025-07-28	SKU0014	Lazada	1
SO0003823	2025-07-29	SKU0023	Lazada	1
SO0003824	2025-07-29	SKU0015	Shopee	1
SO0003825	2025-07-29	SKU0002	E-Store	2
SO0003826	2025-07-29	SKU0019	Lazada	1
SO0003827	2025-07-29	SKU0001	Project	5
SO0003828	2025-07-29	SKU0020	TikTok	1
SO0003829	2025-07-29	SKU0029	Project	1
SO0003830	2025-07-30	SKU0029	TikTok	1
SO0003831	2025-07-30	SKU0028	Lazada	3
SO0003832	2025-07-30	SKU0002	Lazada	2
SO0003833	2025-07-30	SKU0011	TikTok	4
SO0003834	2025-07-30	SKU0013	Shopee	2
SO0003835	2025-07-30	SKU0022	E-Store	3
SO0003836	2025-07-30	SKU0004	E-Store	1
SO0003837	2025-07-30	SKU0015	Shopee	2
SO0003838	2025-07-30	SKU0001	Lazada	3
SO0003839	2025-07-31	SKU0003	TikTok	2
SO0003840	2025-07-31	SKU0005	E-Store	2
SO0003841	2025-07-31	SKU0013	Project	2
SO0003842	2025-07-31	SKU0002	Lazada	2
SO0003843	2025-07-31	SKU0006	Shopee	3
SO0003844	2025-07-31	SKU0028	TikTok	4
SO0003845	2025-07-31	SKU0029	Shopee	1
SO0003846	2025-08-01	SKU0015	Project	2
SO0003847	2025-08-01	SKU0012	TikTok	2
SO0003848	2025-08-01	SKU0023	Project	6
SO0003849	2025-08-01	SKU0006	Lazada	2
SO0003850	2025-08-01	SKU0027	Shopee	1
SO0003851	2025-08-01	SKU0014	TikTok	3
SO0003852	2025-08-01	SKU0026	E-Store	1
SO0003853	2025-08-01	SKU0024	TikTok	2
SO0003854	2025-08-01	SKU0025	TikTok	1
SO0003855	2025-08-02	SKU0023	Lazada	1
SO0003856	2025-08-02	SKU0001	Shopee	1
SO0003857	2025-08-02	SKU0022	Shopee	2
SO0003858	2025-08-02	SKU0024	Shopee	2
SO0003859	2025-08-02	SKU0021	Shopee	1
SO0003860	2025-08-02	SKU0002	Shopee	5
SO0003861	2025-08-03	SKU0023	Project	5
SO0003862	2025-08-03	SKU0010	Shopee	1
SO0003863	2025-08-03	SKU0028	TikTok	1
SO0003864	2025-08-03	SKU0029	Shopee	1
SO0003865	2025-08-03	SKU0008	Lazada	2
SO0003866	2025-08-04	SKU0017	TikTok	2
SO0003867	2025-08-04	SKU0023	Project	4
SO0003868	2025-08-04	SKU0001	E-Store	2
SO0003869	2025-08-04	SKU0025	Shopee	3
SO0003870	2025-08-04	SKU0011	TikTok	4
SO0003871	2025-08-04	SKU0006	Shopee	2
SO0003872	2025-08-04	SKU0020	Lazada	1
SO0003873	2025-08-04	SKU0024	Shopee	1
SO0003874	2025-08-04	SKU0027	Lazada	1
SO0003875	2025-08-04	SKU0029	Project	4
SO0003876	2025-08-04	SKU0012	Project	1
SO0003877	2025-08-05	SKU0011	E-Store	2
SO0003878	2025-08-05	SKU0015	Shopee	2
SO0003879	2025-08-05	SKU0013	TikTok	2
SO0003880	2025-08-05	SKU0018	Shopee	1
SO0003881	2025-08-05	SKU0025	Shopee	4
SO0003882	2025-08-05	SKU0009	Project	1
SO0003883	2025-08-06	SKU0024	TikTok	3
SO0003884	2025-08-06	SKU0011	Lazada	3
SO0003885	2025-08-06	SKU0021	E-Store	2
SO0003886	2025-08-06	SKU0025	Lazada	4
SO0003887	2025-08-06	SKU0012	Shopee	2
SO0003888	2025-08-07	SKU0003	Lazada	2
SO0003889	2025-08-07	SKU0001	Lazada	1
SO0003890	2025-08-07	SKU0005	TikTok	5
SO0003891	2025-08-07	SKU0010	Shopee	1
SO0003892	2025-08-07	SKU0008	Shopee	1
SO0003893	2025-08-07	SKU0015	Lazada	1
SO0003894	2025-08-07	SKU0012	Lazada	1
SO0003895	2025-08-08	SKU0011	Project	2
SO0003896	2025-08-08	SKU0009	Shopee	2
SO0003897	2025-08-08	SKU0003	TikTok	4
SO0003898	2025-08-08	SKU0024	Shopee	2
SO0003899	2025-08-09	SKU0023	Shopee	3
SO0003900	2025-08-09	SKU0012	TikTok	1
SO0003901	2025-08-09	SKU0002	TikTok	2
SO0003902	2025-08-09	SKU0008	Shopee	1
SO0003903	2025-08-10	SKU0017	Lazada	1
SO0003904	2025-08-10	SKU0024	Shopee	4
SO0003905	2025-08-10	SKU0025	TikTok	6
SO0003906	2025-08-10	SKU0003	Project	4
SO0003907	2025-08-10	SKU0028	Lazada	1
SO0003908	2025-08-10	SKU0013	Lazada	5
SO0003909	2025-08-11	SKU0023	E-Store	3
SO0003910	2025-08-11	SKU0003	Shopee	2
SO0003911	2025-08-11	SKU0005	Shopee	2
SO0003912	2025-08-11	SKU0024	E-Store	5
SO0003913	2025-08-11	SKU0025	Project	4
SO0003914	2025-08-11	SKU0030	Shopee	1
SO0003915	2025-08-11	SKU0027	Lazada	1
SO0003916	2025-08-11	SKU0006	Lazada	1
SO0003917	2025-08-11	SKU0021	Shopee	1
SO0003918	2025-08-12	SKU0005	Shopee	5
SO0003919	2025-08-12	SKU0001	Shopee	3
SO0003920	2025-08-12	SKU0003	E-Store	2
SO0003921	2025-08-12	SKU0016	Shopee	1
SO0003922	2025-08-12	SKU0023	Shopee	4
SO0003923	2025-08-12	SKU0012	Shopee	3
SO0003924	2025-08-12	SKU0010	Lazada	1
SO0003925	2025-08-12	SKU0030	Shopee	1
SO0003926	2025-08-13	SKU0015	E-Store	1
SO0003927	2025-08-13	SKU0019	E-Store	1
SO0003928	2025-08-13	SKU0013	Lazada	4
SO0003929	2025-08-13	SKU0006	Shopee	1
SO0003930	2025-08-13	SKU0009	Shopee	1
SO0003931	2025-08-13	SKU0025	Shopee	3
SO0003932	2025-08-14	SKU0030	Project	1
SO0003933	2025-08-14	SKU0019	E-Store	1
SO0003934	2025-08-14	SKU0008	E-Store	2
SO0003935	2025-08-15	SKU0014	Lazada	2
SO0003936	2025-08-15	SKU0027	Lazada	2
SO0003937	2025-08-15	SKU0004	Shopee	1
SO0003938	2025-08-15	SKU0001	Shopee	2
SO0003939	2025-08-15	SKU0013	Lazada	3
SO0003940	2025-08-15	SKU0010	Project	1
SO0003941	2025-08-15	SKU0002	Lazada	1
SO0003942	2025-08-16	SKU0022	Shopee	3
SO0003943	2025-08-16	SKU0018	Lazada	1
SO0003944	2025-08-16	SKU0017	Lazada	1
SO0003945	2025-08-16	SKU0010	TikTok	1
SO0003946	2025-08-17	SKU0002	Lazada	1
SO0003947	2025-08-17	SKU0024	E-Store	1
SO0003948	2025-08-17	SKU0029	Project	2
SO0003949	2025-08-17	SKU0010	Shopee	4
SO0003950	2025-08-17	SKU0030	Shopee	1
SO0003951	2025-08-17	SKU0017	TikTok	2
SO0003952	2025-08-17	SKU0016	TikTok	2
SO0003953	2025-08-17	SKU0015	Shopee	1
SO0003954	2025-08-18	SKU0022	Lazada	4
SO0003955	2025-08-18	SKU0028	Lazada	1
SO0003956	2025-08-18	SKU0003	Shopee	1
SO0003957	2025-08-18	SKU0002	TikTok	5
SO0003958	2025-08-18	SKU0023	Project	3
SO0003959	2025-08-19	SKU0011	TikTok	2
SO0003960	2025-08-19	SKU0027	Lazada	3
SO0003961	2025-08-19	SKU0018	Lazada	1
SO0003962	2025-08-19	SKU0012	Lazada	1
SO0003963	2025-08-19	SKU0008	Shopee	1
SO0003964	2025-08-19	SKU0022	TikTok	5
SO0003965	2025-08-20	SKU0001	Shopee	1
SO0003966	2025-08-20	SKU0022	Shopee	4
SO0003967	2025-08-20	SKU0013	Lazada	4
SO0003968	2025-08-20	SKU0014	TikTok	1
SO0003969	2025-08-20	SKU0010	E-Store	3
SO0003970	2025-08-20	SKU0029	Shopee	2
SO0003971	2025-08-20	SKU0008	TikTok	2
SO0003972	2025-08-20	SKU0009	Project	1
SO0003973	2025-08-20	SKU0030	Lazada	3
SO0003974	2025-08-20	SKU0024	Shopee	2
SO0003975	2025-08-21	SKU0011	Project	4
SO0003976	2025-08-21	SKU0005	Lazada	1
SO0003977	2025-08-21	SKU0017	Shopee	3
SO0003978	2025-08-21	SKU0008	Shopee	2
SO0003979	2025-08-21	SKU0002	Project	3
SO0003980	2025-08-21	SKU0025	Shopee	1
SO0003981	2025-08-22	SKU0005	E-Store	1
SO0003982	2025-08-22	SKU0009	Shopee	1
SO0003983	2025-08-22	SKU0008	Shopee	1
SO0003984	2025-08-22	SKU0026	E-Store	3
SO0003985	2025-08-22	SKU0022	Shopee	2
SO0003986	2025-08-22	SKU0017	Project	2
SO0003987	2025-08-23	SKU0003	E-Store	2
SO0003988	2025-08-23	SKU0029	Shopee	1
SO0003989	2025-08-23	SKU0021	TikTok	2
SO0003990	2025-08-24	SKU0016	TikTok	1
SO0003991	2025-08-24	SKU0024	Lazada	3
SO0003992	2025-08-24	SKU0021	TikTok	1
SO0003993	2025-08-24	SKU0025	E-Store	1
SO0003994	2025-08-24	SKU0010	TikTok	2
SO0003995	2025-08-24	SKU0006	TikTok	3
SO0003996	2025-08-25	SKU0002	Shopee	4
SO0003997	2025-08-25	SKU0010	Lazada	4
SO0003998	2025-08-25	SKU0030	Shopee	1
SO0003999	2025-08-25	SKU0022	Lazada	3
SO0004000	2025-08-25	SKU0005	Shopee	1
SO0004001	2025-08-25	SKU0028	Lazada	1
SO0004002	2025-08-25	SKU0003	Project	1
SO0004003	2025-08-26	SKU0029	Shopee	5
SO0004004	2025-08-26	SKU0028	TikTok	1
SO0004005	2025-08-26	SKU0020	Project	1
SO0004006	2025-08-26	SKU0006	Shopee	2
SO0004007	2025-08-26	SKU0024	E-Store	4
SO0004008	2025-08-26	SKU0023	Lazada	1
SO0004009	2025-08-26	SKU0027	Shopee	1
SO0004010	2025-08-26	SKU0010	Shopee	1
SO0004011	2025-08-27	SKU0009	E-Store	3
SO0004012	2025-08-27	SKU0001	E-Store	1
SO0004013	2025-08-27	SKU0022	E-Store	6
SO0004014	2025-08-27	SKU0020	Lazada	2
SO0004015	2025-08-27	SKU0030	Shopee	4
SO0004016	2025-08-27	SKU0003	Shopee	3
SO0004017	2025-08-27	SKU0011	Shopee	3
SO0004018	2025-08-27	SKU0010	Shopee	2
SO0004019	2025-08-27	SKU0023	TikTok	3
SO0004020	2025-08-28	SKU0019	Shopee	1
SO0004021	2025-08-28	SKU0003	TikTok	3
SO0004022	2025-08-28	SKU0024	Shopee	3
SO0004023	2025-08-28	SKU0002	TikTok	2
SO0004024	2025-08-29	SKU0015	Shopee	1
SO0004025	2025-08-29	SKU0004	Shopee	2
SO0004026	2025-08-29	SKU0017	TikTok	3
SO0004027	2025-08-29	SKU0020	TikTok	1
SO0004028	2025-08-29	SKU0026	TikTok	2
SO0004029	2025-08-30	SKU0017	Shopee	1
SO0004030	2025-08-30	SKU0027	Shopee	1
SO0004031	2025-08-30	SKU0001	TikTok	4
SO0004032	2025-08-30	SKU0028	E-Store	2
SO0004033	2025-08-30	SKU0002	Project	3
SO0004034	2025-08-31	SKU0027	Lazada	4
SO0004035	2025-08-31	SKU0007	TikTok	1
SO0004036	2025-08-31	SKU0014	Shopee	1
SO0004037	2025-08-31	SKU0029	Project	1
SO0004038	2025-09-01	SKU0008	Project	3
SO0004039	2025-09-01	SKU0026	E-Store	3
SO0004040	2025-09-01	SKU0022	TikTok	3
SO0004041	2025-09-01	SKU0018	E-Store	1
SO0004042	2025-09-01	SKU0028	Project	1
SO0004043	2025-09-01	SKU0024	Lazada	3
SO0004044	2025-09-02	SKU0017	Project	4
SO0004045	2025-09-02	SKU0024	Shopee	1
SO0004046	2025-09-02	SKU0025	E-Store	2
SO0004047	2025-09-02	SKU0003	Shopee	4
SO0004048	2025-09-02	SKU0014	Shopee	2
SO0004049	2025-09-02	SKU0011	E-Store	2
SO0004050	2025-09-02	SKU0022	Shopee	3
SO0004051	2025-09-03	SKU0022	E-Store	2
SO0004052	2025-09-03	SKU0021	TikTok	1
SO0004053	2025-09-03	SKU0029	E-Store	3
SO0004054	2025-09-03	SKU0001	TikTok	1
SO0004055	2025-09-03	SKU0013	E-Store	2
SO0004056	2025-09-03	SKU0011	Shopee	2
SO0004057	2025-09-03	SKU0028	Lazada	3
SO0004058	2025-09-04	SKU0013	Lazada	2
SO0004059	2025-09-04	SKU0029	TikTok	2
SO0004060	2025-09-04	SKU0024	TikTok	3
SO0004061	2025-09-04	SKU0019	E-Store	1
SO0004062	2025-09-04	SKU0022	Shopee	2
SO0004063	2025-09-05	SKU0017	E-Store	1
SO0004064	2025-09-05	SKU0023	E-Store	1
SO0004065	2025-09-05	SKU0003	Shopee	1
SO0004066	2025-09-05	SKU0008	Shopee	2
SO0004067	2025-09-05	SKU0025	Shopee	3
SO0004068	2025-09-05	SKU0029	E-Store	1
SO0004069	2025-09-06	SKU0005	E-Store	2
SO0004070	2025-09-06	SKU0018	Shopee	1
SO0004071	2025-09-06	SKU0024	Lazada	1
SO0004072	2025-09-06	SKU0021	E-Store	2
SO0004073	2025-09-07	SKU0008	TikTok	2
SO0004074	2025-09-07	SKU0014	Shopee	3
SO0004075	2025-09-07	SKU0030	TikTok	3
SO0004076	2025-09-07	SKU0002	Lazada	2
SO0004077	2025-09-07	SKU0024	Shopee	2
SO0004078	2025-09-07	SKU0028	Shopee	3
SO0004079	2025-09-07	SKU0029	Lazada	1
SO0004080	2025-09-08	SKU0017	TikTok	1
SO0004081	2025-09-08	SKU0002	E-Store	2
SO0004082	2025-09-08	SKU0003	Shopee	6
SO0004083	2025-09-08	SKU0023	Lazada	1
SO0004084	2025-09-08	SKU0001	Lazada	2
SO0004085	2025-09-09	SKU0008	Shopee	1
SO0004086	2025-09-09	SKU0003	E-Store	2
SO0004087	2025-09-09	SKU0020	Shopee	1
SO0004088	2025-09-09	SKU0019	Lazada	1
SO0004089	2025-09-09	SKU0024	Project	3
SO0004090	2025-09-09	SKU0027	Shopee	1
SO0004091	2025-09-09	SKU0029	TikTok	5
SO0004092	2025-09-09	SKU0010	TikTok	3
SO0004093	2025-09-10	SKU0030	TikTok	3
SO0004094	2025-09-10	SKU0008	TikTok	1
SO0004095	2025-09-10	SKU0025	Lazada	2
SO0004096	2025-09-10	SKU0017	E-Store	6
SO0004097	2025-09-10	SKU0005	E-Store	2
SO0004098	2025-09-10	SKU0016	TikTok	1
SO0004099	2025-09-10	SKU0023	TikTok	3
SO0004100	2025-09-10	SKU0013	Shopee	1
SO0004101	2025-09-10	SKU0027	E-Store	1
SO0004102	2025-09-11	SKU0009	TikTok	1
SO0004103	2025-09-11	SKU0022	TikTok	2
SO0004104	2025-09-11	SKU0008	E-Store	1
SO0004105	2025-09-11	SKU0011	Lazada	1
SO0004106	2025-09-11	SKU0017	Shopee	2
SO0004107	2025-09-11	SKU0029	E-Store	1
SO0004108	2025-09-12	SKU0016	Project	1
SO0004109	2025-09-12	SKU0017	Shopee	4
SO0004110	2025-09-12	SKU0001	Lazada	1
SO0004111	2025-09-12	SKU0013	Project	5
SO0004112	2025-09-12	SKU0012	Shopee	1
SO0004113	2025-09-13	SKU0025	Shopee	5
SO0004114	2025-09-13	SKU0008	E-Store	2
SO0004115	2025-09-13	SKU0024	Project	4
SO0004116	2025-09-13	SKU0018	Lazada	2
SO0004117	2025-09-13	SKU0010	Lazada	3
SO0004118	2025-09-13	SKU0023	TikTok	3
SO0004119	2025-09-13	SKU0006	Project	1
SO0004120	2025-09-14	SKU0004	E-Store	1
SO0004121	2025-09-14	SKU0002	Lazada	3
SO0004122	2025-09-14	SKU0030	Shopee	1
SO0004123	2025-09-14	SKU0028	Lazada	1
SO0004124	2025-09-15	SKU0002	TikTok	2
SO0004125	2025-09-15	SKU0026	E-Store	3
SO0004126	2025-09-15	SKU0028	E-Store	1
SO0004127	2025-09-15	SKU0001	Lazada	3
SO0004128	2025-09-15	SKU0013	E-Store	3
SO0004129	2025-09-16	SKU0029	Shopee	1
SO0004130	2025-09-16	SKU0022	Project	3
SO0004131	2025-09-16	SKU0009	E-Store	1
SO0004132	2025-09-16	SKU0001	Project	3
SO0004133	2025-09-16	SKU0027	Shopee	1
SO0004134	2025-09-16	SKU0010	Lazada	3
SO0004135	2025-09-17	SKU0019	E-Store	1
SO0004136	2025-09-17	SKU0025	TikTok	2
SO0004137	2025-09-17	SKU0029	TikTok	2
SO0004138	2025-09-17	SKU0020	Project	1
SO0004139	2025-09-18	SKU0029	TikTok	7
SO0004140	2025-09-18	SKU0017	E-Store	4
SO0004141	2025-09-18	SKU0026	Project	3
SO0004142	2025-09-18	SKU0023	TikTok	1
SO0004143	2025-09-18	SKU0013	Shopee	1
SO0004144	2025-09-18	SKU0020	TikTok	1
SO0004145	2025-09-19	SKU0016	Project	1
SO0004146	2025-09-19	SKU0028	E-Store	2
SO0004147	2025-09-19	SKU0021	Shopee	1
SO0004148	2025-09-19	SKU0008	E-Store	2
SO0004149	2025-09-19	SKU0025	E-Store	3
SO0004150	2025-09-19	SKU0002	TikTok	3
SO0004151	2025-09-20	SKU0002	Shopee	3
SO0004152	2025-09-20	SKU0013	Shopee	3
SO0004153	2025-09-20	SKU0006	E-Store	3
SO0004154	2025-09-20	SKU0011	TikTok	1
SO0004155	2025-09-20	SKU0005	Shopee	1
SO0004156	2025-09-20	SKU0029	E-Store	3
SO0004157	2025-09-20	SKU0017	TikTok	1
SO0004158	2025-09-20	SKU0016	Shopee	1
SO0004159	2025-09-20	SKU0015	TikTok	4
SO0004160	2025-09-20	SKU0027	Shopee	1
SO0004161	2025-09-21	SKU0026	E-Store	7
SO0004162	2025-09-21	SKU0009	Shopee	2
SO0004163	2025-09-21	SKU0001	Lazada	3
SO0004164	2025-09-21	SKU0015	TikTok	1
SO0004165	2025-09-21	SKU0028	Lazada	2
SO0004166	2025-09-21	SKU0011	Lazada	3
SO0004167	2025-09-22	SKU0002	Shopee	2
SO0004168	2025-09-22	SKU0014	TikTok	1
SO0004169	2025-09-22	SKU0003	Shopee	2
SO0004170	2025-09-22	SKU0016	Project	1
SO0004171	2025-09-22	SKU0001	Lazada	1
SO0004172	2025-09-23	SKU0003	TikTok	2
SO0004173	2025-09-23	SKU0024	TikTok	2
SO0004174	2025-09-23	SKU0017	Lazada	2
SO0004175	2025-09-23	SKU0027	E-Store	2
SO0004176	2025-09-24	SKU0001	Shopee	4
SO0004177	2025-09-24	SKU0030	Shopee	3
SO0004178	2025-09-24	SKU0026	Lazada	2
SO0004179	2025-09-24	SKU0003	TikTok	3
SO0004180	2025-09-24	SKU0009	TikTok	2
SO0004181	2025-09-24	SKU0025	Lazada	3
SO0004182	2025-09-25	SKU0002	Lazada	2
SO0004183	2025-09-25	SKU0024	Shopee	1
SO0004184	2025-09-25	SKU0004	Shopee	1
SO0004185	2025-09-25	SKU0025	Lazada	2
SO0004186	2025-09-25	SKU0012	TikTok	2
SO0004187	2025-09-26	SKU0009	TikTok	1
SO0004188	2025-09-26	SKU0003	Project	2
SO0004189	2025-09-26	SKU0016	Shopee	4
SO0004190	2025-09-26	SKU0011	E-Store	2
SO0004191	2025-09-26	SKU0002	Shopee	2
SO0004192	2025-09-26	SKU0008	TikTok	1
SO0004193	2025-09-27	SKU0019	Project	2
SO0004194	2025-09-27	SKU0015	E-Store	2
SO0004195	2025-09-27	SKU0014	E-Store	1
SO0004196	2025-09-27	SKU0017	Project	2
SO0004197	2025-09-27	SKU0020	Shopee	1
SO0004198	2025-09-27	SKU0022	Shopee	1
SO0004199	2025-09-27	SKU0024	E-Store	2
SO0004200	2025-09-27	SKU0007	Shopee	1
SO0004201	2025-09-27	SKU0001	Shopee	1
SO0004202	2025-09-28	SKU0024	Shopee	3
SO0004203	2025-09-28	SKU0004	Shopee	1
SO0004204	2025-09-28	SKU0029	Project	2
SO0004205	2025-09-28	SKU0006	Project	3
SO0004206	2025-09-28	SKU0011	E-Store	3
SO0004207	2025-09-28	SKU0015	Shopee	1
SO0004208	2025-09-28	SKU0019	Shopee	1
SO0004209	2025-09-28	SKU0012	TikTok	1
SO0004210	2025-09-28	SKU0001	Lazada	2
SO0004211	2025-09-29	SKU0029	E-Store	1
SO0004212	2025-09-29	SKU0024	Project	4
SO0004213	2025-09-29	SKU0022	E-Store	1
SO0004214	2025-09-29	SKU0025	Lazada	3
SO0004215	2025-09-29	SKU0012	Lazada	2
SO0004216	2025-09-29	SKU0011	Project	1
SO0004217	2025-09-30	SKU0029	TikTok	3
SO0004218	2025-09-30	SKU0018	Project	2
SO0004219	2025-09-30	SKU0023	TikTok	1
SO0004220	2025-09-30	SKU0024	Shopee	5
SO0004221	2025-09-30	SKU0010	E-Store	2
SO0004222	2025-10-01	SKU0023	Project	3
SO0004223	2025-10-01	SKU0030	TikTok	1
SO0004224	2025-10-01	SKU0025	TikTok	6
SO0004225	2025-10-01	SKU0027	Project	4
SO0004226	2025-10-01	SKU0014	TikTok	3
SO0004227	2025-10-01	SKU0022	E-Store	5
SO0004228	2025-10-01	SKU0021	Lazada	3
SO0004229	2025-10-01	SKU0005	TikTok	4
SO0004230	2025-10-01	SKU0002	Shopee	3
SO0004231	2025-10-02	SKU0013	Shopee	6
SO0004232	2025-10-02	SKU0010	Shopee	2
SO0004233	2025-10-02	SKU0028	E-Store	4
SO0004234	2025-10-02	SKU0011	Lazada	4
SO0004235	2025-10-02	SKU0017	Shopee	3
SO0004236	2025-10-03	SKU0020	Shopee	1
SO0004237	2025-10-03	SKU0012	Lazada	1
SO0004238	2025-10-03	SKU0016	E-Store	2
SO0004239	2025-10-03	SKU0005	Project	2
SO0004240	2025-10-03	SKU0011	E-Store	1
SO0004241	2025-10-03	SKU0026	TikTok	1
SO0004242	2025-10-04	SKU0005	Shopee	2
SO0004243	2025-10-04	SKU0028	Shopee	1
SO0004244	2025-10-04	SKU0024	Lazada	2
SO0004245	2025-10-04	SKU0009	Shopee	3
SO0004246	2025-10-05	SKU0015	E-Store	1
SO0004247	2025-10-05	SKU0008	Shopee	1
SO0004248	2025-10-05	SKU0002	Shopee	1
SO0004249	2025-10-05	SKU0003	Shopee	1
SO0004250	2025-10-05	SKU0029	Shopee	2
SO0004251	2025-10-06	SKU0010	Shopee	1
SO0004252	2025-10-06	SKU0020	Project	1
SO0004253	2025-10-06	SKU0006	TikTok	3
SO0004254	2025-10-07	SKU0006	Lazada	1
SO0004255	2025-10-07	SKU0024	E-Store	1
SO0004256	2025-10-07	SKU0005	E-Store	7
SO0004257	2025-10-07	SKU0012	Lazada	2
SO0004258	2025-10-07	SKU0008	E-Store	2
SO0004259	2025-10-07	SKU0028	Project	1
SO0004260	2025-10-08	SKU0005	Shopee	6
SO0004261	2025-10-08	SKU0012	TikTok	1
SO0004262	2025-10-08	SKU0006	Shopee	1
SO0004263	2025-10-08	SKU0017	TikTok	2
SO0004264	2025-10-08	SKU0011	Lazada	3
SO0004265	2025-10-09	SKU0008	Lazada	1
SO0004266	2025-10-09	SKU0017	Shopee	2
SO0004267	2025-10-09	SKU0007	E-Store	1
SO0004268	2025-10-09	SKU0015	Lazada	1
SO0004269	2025-10-09	SKU0024	Lazada	2
SO0004270	2025-10-09	SKU0005	E-Store	3
SO0004271	2025-10-09	SKU0016	Shopee	1
SO0004272	2025-10-09	SKU0020	Lazada	1
SO0004273	2025-10-09	SKU0030	TikTok	1
SO0004274	2025-10-09	SKU0029	Lazada	2
SO0004275	2025-10-09	SKU0028	Lazada	2
SO0004276	2025-10-10	SKU0006	Shopee	1
SO0004277	2025-10-10	SKU0002	TikTok	2
SO0004278	2025-10-10	SKU0015	Lazada	1
SO0004279	2025-10-10	SKU0022	Lazada	3
SO0004280	2025-10-10	SKU0012	Project	1
SO0004281	2025-10-10	SKU0010	E-Store	2
SO0004282	2025-10-10	SKU0025	Shopee	2
SO0004283	2025-10-10	SKU0024	Shopee	1
SO0004284	2025-10-10	SKU0011	Lazada	4
SO0004285	2025-10-11	SKU0028	E-Store	1
SO0004286	2025-10-11	SKU0005	Lazada	1
SO0004287	2025-10-11	SKU0001	E-Store	3
SO0004288	2025-10-11	SKU0030	TikTok	1
SO0004289	2025-10-11	SKU0009	Project	5
SO0004290	2025-10-11	SKU0025	E-Store	5
SO0004291	2025-10-11	SKU0013	Project	4
SO0004292	2025-10-12	SKU0028	Lazada	4
SO0004293	2025-10-12	SKU0005	Shopee	2
SO0004294	2025-10-12	SKU0006	Project	1
SO0004295	2025-10-12	SKU0002	Shopee	1
SO0004296	2025-10-12	SKU0011	E-Store	2
SO0004297	2025-10-12	SKU0016	Shopee	3
SO0004298	2025-10-12	SKU0003	TikTok	3
SO0004299	2025-10-12	SKU0029	Shopee	2
SO0004300	2025-10-13	SKU0020	Lazada	3
SO0004301	2025-10-13	SKU0029	TikTok	2
SO0004302	2025-10-13	SKU0030	Lazada	1
SO0004303	2025-10-13	SKU0028	E-Store	3
SO0004304	2025-10-13	SKU0023	Lazada	3
SO0004305	2025-10-13	SKU0012	Shopee	4
SO0004306	2025-10-14	SKU0026	TikTok	2
SO0004307	2025-10-14	SKU0005	Shopee	3
SO0004308	2025-10-14	SKU0029	E-Store	1
SO0004309	2025-10-14	SKU0008	Lazada	2
SO0004310	2025-10-14	SKU0020	TikTok	1
SO0004311	2025-10-14	SKU0022	Shopee	2
SO0004312	2025-10-14	SKU0023	TikTok	3
SO0004313	2025-10-14	SKU0011	Shopee	1
SO0004314	2025-10-14	SKU0027	TikTok	2
SO0004315	2025-10-15	SKU0020	E-Store	3
SO0004316	2025-10-15	SKU0003	Shopee	3
SO0004317	2025-10-15	SKU0013	Lazada	6
SO0004318	2025-10-15	SKU0022	TikTok	1
SO0004319	2025-10-15	SKU0012	Project	2
SO0004320	2025-10-15	SKU0024	Shopee	3
SO0004321	2025-10-15	SKU0027	Shopee	1
SO0004322	2025-10-15	SKU0008	Shopee	1
SO0004323	2025-10-16	SKU0013	E-Store	4
SO0004324	2025-10-16	SKU0029	Project	9
SO0004325	2025-10-16	SKU0001	Shopee	6
SO0004326	2025-10-16	SKU0016	Shopee	2
SO0004327	2025-10-16	SKU0028	E-Store	3
SO0004328	2025-10-16	SKU0008	TikTok	3
SO0004329	2025-10-16	SKU0020	TikTok	1
SO0004330	2025-10-16	SKU0019	Lazada	1
SO0004331	2025-10-17	SKU0013	Shopee	6
SO0004332	2025-10-17	SKU0028	Lazada	1
SO0004333	2025-10-17	SKU0002	Lazada	2
SO0004334	2025-10-17	SKU0019	Shopee	1
SO0004335	2025-10-17	SKU0016	TikTok	3
SO0004336	2025-10-18	SKU0018	Shopee	2
SO0004337	2025-10-18	SKU0005	Lazada	3
SO0004338	2025-10-18	SKU0010	Project	2
SO0004339	2025-10-18	SKU0009	E-Store	3
SO0004340	2025-10-18	SKU0013	Project	2
SO0004341	2025-10-18	SKU0001	TikTok	2
SO0004342	2025-10-18	SKU0021	Project	1
SO0004343	2025-10-18	SKU0024	TikTok	8
SO0004344	2025-10-18	SKU0006	Shopee	3
SO0004345	2025-10-19	SKU0016	Lazada	3
SO0004346	2025-10-19	SKU0010	Project	2
SO0004347	2025-10-19	SKU0014	Project	1
SO0004348	2025-10-19	SKU0024	Shopee	5
SO0004349	2025-10-19	SKU0001	Project	2
SO0004350	2025-10-19	SKU0011	E-Store	3
SO0004351	2025-10-19	SKU0023	Shopee	1
SO0004352	2025-10-19	SKU0017	Lazada	6
SO0004353	2025-10-20	SKU0029	Lazada	1
SO0004354	2025-10-20	SKU0027	Project	2
SO0004355	2025-10-20	SKU0003	TikTok	3
SO0004356	2025-10-20	SKU0020	TikTok	2
SO0004357	2025-10-20	SKU0017	Shopee	4
SO0004358	2025-10-21	SKU0012	TikTok	1
SO0004359	2025-10-21	SKU0009	Project	1
SO0004360	2025-10-21	SKU0003	Project	2
SO0004361	2025-10-21	SKU0001	Shopee	1
SO0004362	2025-10-21	SKU0010	E-Store	4
SO0004363	2025-10-21	SKU0018	TikTok	2
SO0004364	2025-10-22	SKU0006	Shopee	2
SO0004365	2025-10-22	SKU0013	E-Store	2
SO0004366	2025-10-22	SKU0004	Project	1
SO0004367	2025-10-22	SKU0008	E-Store	1
SO0004368	2025-10-22	SKU0002	E-Store	2
SO0004369	2025-10-22	SKU0009	Lazada	4
SO0004370	2025-10-22	SKU0027	Shopee	1
SO0004371	2025-10-22	SKU0024	Shopee	2
SO0004372	2025-10-23	SKU0005	Shopee	3
SO0004373	2025-10-23	SKU0026	Lazada	3
SO0004374	2025-10-23	SKU0016	E-Store	2
SO0004375	2025-10-23	SKU0011	TikTok	3
SO0004376	2025-10-23	SKU0002	Shopee	4
SO0004377	2025-10-23	SKU0020	E-Store	2
SO0004378	2025-10-23	SKU0014	Lazada	2
SO0004379	2025-10-23	SKU0009	E-Store	1
SO0004380	2025-10-23	SKU0027	Shopee	2
SO0004381	2025-10-24	SKU0025	E-Store	5
SO0004382	2025-10-24	SKU0009	Shopee	2
SO0004383	2025-10-24	SKU0028	Project	2
SO0004384	2025-10-24	SKU0013	E-Store	1
SO0004385	2025-10-24	SKU0015	TikTok	2
SO0004386	2025-10-24	SKU0007	E-Store	1
SO0004387	2025-10-24	SKU0004	Shopee	1
SO0004388	2025-10-25	SKU0028	Lazada	2
SO0004389	2025-10-25	SKU0005	Project	3
SO0004390	2025-10-25	SKU0023	Shopee	1
SO0004391	2025-10-25	SKU0014	Lazada	2
SO0004392	2025-10-25	SKU0015	TikTok	1
SO0004393	2025-10-26	SKU0026	Shopee	2
SO0004394	2025-10-26	SKU0003	TikTok	2
SO0004395	2025-10-26	SKU0010	Lazada	1
SO0004396	2025-10-26	SKU0025	Shopee	2
SO0004397	2025-10-27	SKU0025	Lazada	1
SO0004398	2025-10-27	SKU0024	Shopee	2
SO0004399	2025-10-27	SKU0016	Lazada	2
SO0004400	2025-10-27	SKU0023	Lazada	2
SO0004401	2025-10-27	SKU0008	Lazada	1
SO0004402	2025-10-27	SKU0022	Lazada	2
SO0004403	2025-10-27	SKU0028	Shopee	5
SO0004404	2025-10-28	SKU0017	Project	4
SO0004405	2025-10-28	SKU0013	TikTok	2
SO0004406	2025-10-28	SKU0025	Project	3
SO0004407	2025-10-29	SKU0012	Project	2
SO0004408	2025-10-29	SKU0011	TikTok	3
SO0004409	2025-10-29	SKU0003	E-Store	2
SO0004410	2025-10-29	SKU0010	E-Store	2
SO0004411	2025-10-30	SKU0010	E-Store	1
SO0004412	2025-10-30	SKU0019	Project	1
SO0004413	2025-10-30	SKU0011	Project	2
SO0004414	2025-10-30	SKU0006	Shopee	1
SO0004415	2025-10-30	SKU0027	Lazada	1
SO0004416	2025-10-30	SKU0001	Project	1
SO0004417	2025-10-30	SKU0029	Shopee	3
SO0004418	2025-10-30	SKU0012	Project	1
SO0004419	2025-10-31	SKU0028	TikTok	1
SO0004420	2025-10-31	SKU0006	Project	1
SO0004421	2025-10-31	SKU0025	Shopee	5
SO0004422	2025-10-31	SKU0030	Lazada	1
SO0004423	2025-10-31	SKU0013	TikTok	3
SO0004424	2025-10-31	SKU0004	Shopee	1
SO0004425	2025-10-31	SKU0015	Shopee	1
SO0004426	2025-10-31	SKU0024	E-Store	5
SO0004427	2025-10-31	SKU0016	Lazada	1
SO0004428	2025-11-01	SKU0016	E-Store	4
SO0004429	2025-11-01	SKU0024	Project	7
SO0004430	2025-11-01	SKU0029	Project	4
SO0004431	2025-11-01	SKU0001	E-Store	2
SO0004432	2025-11-01	SKU0013	Project	4
SO0004433	2025-11-01	SKU0019	Shopee	1
SO0004434	2025-11-01	SKU0017	TikTok	4
SO0004435	2025-11-01	SKU0022	Project	7
SO0004436	2025-11-01	SKU0015	Lazada	2
SO0004437	2025-11-01	SKU0021	E-Store	4
SO0004438	2025-11-02	SKU0013	TikTok	3
SO0004439	2025-11-02	SKU0029	Shopee	4
SO0004440	2025-11-02	SKU0007	Shopee	1
SO0004441	2025-11-02	SKU0027	TikTok	2
SO0004442	2025-11-02	SKU0010	Shopee	3
SO0004443	2025-11-03	SKU0002	Project	4
SO0004444	2025-11-03	SKU0030	Shopee	2
SO0004445	2025-11-03	SKU0025	E-Store	3
SO0004446	2025-11-03	SKU0023	TikTok	4
SO0004447	2025-11-03	SKU0011	E-Store	1
SO0004448	2025-11-03	SKU0013	E-Store	2
SO0004449	2025-11-03	SKU0004	E-Store	1
SO0004450	2025-11-04	SKU0013	TikTok	2
SO0004451	2025-11-04	SKU0015	Shopee	2
SO0004452	2025-11-04	SKU0009	E-Store	1
SO0004453	2025-11-04	SKU0003	Project	1
SO0004454	2025-11-04	SKU0025	Shopee	1
SO0004455	2025-11-04	SKU0018	E-Store	2
SO0004456	2025-11-04	SKU0028	Lazada	3
SO0004457	2025-11-04	SKU0014	Lazada	2
SO0004458	2025-11-05	SKU0022	Lazada	3
SO0004459	2025-11-05	SKU0011	Project	4
SO0004460	2025-11-05	SKU0013	Shopee	3
SO0004461	2025-11-05	SKU0010	Lazada	2
SO0004462	2025-11-05	SKU0017	TikTok	2
SO0004463	2025-11-05	SKU0005	Shopee	4
SO0004464	2025-11-05	SKU0026	TikTok	2
SO0004465	2025-11-06	SKU0002	Shopee	1
SO0004466	2025-11-06	SKU0006	Project	3
SO0004467	2025-11-06	SKU0018	Project	1
SO0004468	2025-11-06	SKU0014	Shopee	2
SO0004469	2025-11-06	SKU0013	TikTok	3
SO0004470	2025-11-06	SKU0009	Lazada	1
SO0004471	2025-11-07	SKU0009	Lazada	2
SO0004472	2025-11-07	SKU0005	Lazada	2
SO0004473	2025-11-07	SKU0012	Shopee	1
SO0004474	2025-11-07	SKU0018	Shopee	1
SO0004475	2025-11-07	SKU0014	Shopee	2
SO0004476	2025-11-07	SKU0013	Shopee	2
SO0004477	2025-11-07	SKU0022	Lazada	1
SO0004478	2025-11-08	SKU0002	Shopee	5
SO0004479	2025-11-08	SKU0009	Shopee	2
SO0004480	2025-11-08	SKU0026	Shopee	4
SO0004481	2025-11-08	SKU0022	Shopee	2
SO0004482	2025-11-08	SKU0020	E-Store	4
SO0004483	2025-11-08	SKU0015	TikTok	2
SO0004484	2025-11-08	SKU0005	TikTok	5
SO0004485	2025-11-08	SKU0028	E-Store	5
SO0004486	2025-11-08	SKU0001	Shopee	4
SO0004487	2025-11-08	SKU0029	Shopee	2
SO0004488	2025-11-08	SKU0012	E-Store	3
SO0004489	2025-11-09	SKU0026	E-Store	2
SO0004490	2025-11-09	SKU0018	Shopee	1
SO0004491	2025-11-09	SKU0013	Project	2
SO0004492	2025-11-09	SKU0023	TikTok	3
SO0004493	2025-11-09	SKU0016	Lazada	1
SO0004494	2025-11-09	SKU0030	E-Store	2
SO0004495	2025-11-10	SKU0009	Shopee	2
SO0004496	2025-11-10	SKU0026	Project	3
SO0004497	2025-11-10	SKU0017	Shopee	3
SO0004498	2025-11-10	SKU0030	E-Store	1
SO0004499	2025-11-10	SKU0007	Lazada	1
SO0004500	2025-11-10	SKU0006	TikTok	3
SO0004501	2025-11-10	SKU0004	E-Store	2
SO0004502	2025-11-10	SKU0008	TikTok	2
SO0004503	2025-11-10	SKU0003	TikTok	3
SO0004504	2025-11-11	SKU0008	TikTok	2
SO0004505	2025-11-11	SKU0001	E-Store	1
SO0004506	2025-11-11	SKU0009	E-Store	2
SO0004507	2025-11-11	SKU0011	Shopee	3
SO0004508	2025-11-11	SKU0005	TikTok	4
SO0004509	2025-11-11	SKU0015	E-Store	2
SO0004510	2025-11-11	SKU0025	E-Store	5
SO0004511	2025-11-12	SKU0025	E-Store	4
SO0004512	2025-11-12	SKU0028	Project	1
SO0004513	2025-11-12	SKU0010	Shopee	2
SO0004514	2025-11-12	SKU0001	E-Store	1
SO0004515	2025-11-12	SKU0022	E-Store	2
SO0004516	2025-11-12	SKU0026	Shopee	1
SO0004517	2025-11-13	SKU0006	Lazada	1
SO0004518	2025-11-13	SKU0022	Shopee	3
SO0004519	2025-11-13	SKU0009	Shopee	2
SO0004520	2025-11-13	SKU0016	E-Store	1
SO0004521	2025-11-14	SKU0029	Shopee	3
SO0004522	2025-11-14	SKU0009	Shopee	1
SO0004523	2025-11-14	SKU0019	Shopee	2
SO0004524	2025-11-14	SKU0027	Project	3
SO0004525	2025-11-14	SKU0011	Lazada	2
SO0004526	2025-11-14	SKU0002	TikTok	1
SO0004527	2025-11-14	SKU0022	TikTok	2
SO0004528	2025-11-14	SKU0014	Project	1
SO0004529	2025-11-15	SKU0002	Lazada	3
SO0004530	2025-11-15	SKU0029	E-Store	2
SO0004531	2025-11-15	SKU0026	TikTok	2
SO0004532	2025-11-15	SKU0013	Shopee	8
SO0004533	2025-11-15	SKU0012	E-Store	2
SO0004534	2025-11-15	SKU0017	E-Store	5
SO0004535	2025-11-16	SKU0010	Lazada	4
SO0004536	2025-11-16	SKU0017	E-Store	4
SO0004537	2025-11-16	SKU0023	TikTok	2
SO0004538	2025-11-16	SKU0022	Project	3
SO0004539	2025-11-16	SKU0024	E-Store	4
SO0004540	2025-11-17	SKU0005	Lazada	5
SO0004541	2025-11-17	SKU0030	Project	2
SO0004542	2025-11-17	SKU0019	TikTok	1
SO0004543	2025-11-17	SKU0018	TikTok	2
SO0004544	2025-11-17	SKU0022	E-Store	4
SO0004545	2025-11-17	SKU0026	E-Store	3
SO0004546	2025-11-17	SKU0013	TikTok	6
SO0004547	2025-11-17	SKU0028	TikTok	4
SO0004548	2025-11-17	SKU0011	TikTok	3
SO0004549	2025-11-17	SKU0025	E-Store	4
SO0004550	2025-11-17	SKU0029	E-Store	1
SO0004551	2025-11-18	SKU0029	Lazada	3
SO0004552	2025-11-18	SKU0024	Shopee	3
SO0004553	2025-11-18	SKU0026	TikTok	2
SO0004554	2025-11-18	SKU0016	E-Store	1
SO0004555	2025-11-18	SKU0025	E-Store	3
SO0004556	2025-11-18	SKU0018	Shopee	1
SO0004557	2025-11-18	SKU0030	Shopee	1
SO0004558	2025-11-19	SKU0015	Shopee	1
SO0004559	2025-11-19	SKU0017	Shopee	2
SO0004560	2025-11-19	SKU0012	E-Store	1
SO0004561	2025-11-19	SKU0013	Lazada	4
SO0004562	2025-11-19	SKU0008	TikTok	5
SO0004563	2025-11-20	SKU0019	Lazada	1
SO0004564	2025-11-20	SKU0027	Shopee	2
SO0004565	2025-11-20	SKU0010	TikTok	2
SO0004566	2025-11-20	SKU0029	Lazada	3
SO0004567	2025-11-20	SKU0001	TikTok	4
SO0004568	2025-11-20	SKU0022	Lazada	4
SO0004569	2025-11-20	SKU0017	TikTok	5
SO0004570	2025-11-20	SKU0024	TikTok	3
SO0004571	2025-11-20	SKU0003	Project	3
SO0004572	2025-11-20	SKU0009	Shopee	3
SO0004573	2025-11-21	SKU0014	Project	3
SO0004574	2025-11-21	SKU0011	Shopee	1
SO0004575	2025-11-21	SKU0029	TikTok	5
SO0004576	2025-11-21	SKU0013	TikTok	3
SO0004577	2025-11-21	SKU0005	Project	1
SO0004578	2025-11-21	SKU0012	Shopee	1
SO0004579	2025-11-21	SKU0010	E-Store	1
SO0004580	2025-11-21	SKU0023	Lazada	1
SO0004581	2025-11-21	SKU0015	Shopee	2
SO0004582	2025-11-22	SKU0022	TikTok	3
SO0004583	2025-11-22	SKU0025	Lazada	1
SO0004584	2025-11-22	SKU0016	Project	2
SO0004585	2025-11-22	SKU0008	Shopee	2
SO0004586	2025-11-22	SKU0006	Shopee	1
SO0004587	2025-11-22	SKU0009	Project	4
SO0004588	2025-11-22	SKU0013	E-Store	4
SO0004589	2025-11-22	SKU0011	Lazada	2
SO0004590	2025-11-23	SKU0008	Shopee	2
SO0004591	2025-11-23	SKU0006	E-Store	1
SO0004592	2025-11-23	SKU0017	TikTok	2
SO0004593	2025-11-23	SKU0025	TikTok	3
SO0004594	2025-11-23	SKU0007	TikTok	1
SO0004595	2025-11-23	SKU0021	TikTok	2
SO0004596	2025-11-23	SKU0002	TikTok	2
SO0004597	2025-11-24	SKU0023	TikTok	3
SO0004598	2025-11-24	SKU0005	Shopee	3
SO0004599	2025-11-24	SKU0008	Shopee	1
SO0004600	2025-11-24	SKU0024	Lazada	1
SO0004601	2025-11-24	SKU0027	Shopee	3
SO0004602	2025-11-24	SKU0016	TikTok	3
SO0004603	2025-11-24	SKU0022	E-Store	3
SO0004604	2025-11-24	SKU0006	Shopee	1
SO0004605	2025-11-24	SKU0028	Shopee	4
SO0004606	2025-11-25	SKU0010	Lazada	4
SO0004607	2025-11-25	SKU0006	Shopee	1
SO0004608	2025-11-25	SKU0001	TikTok	2
SO0004609	2025-11-25	SKU0016	TikTok	1
SO0004610	2025-11-25	SKU0013	Shopee	5
SO0004611	2025-11-25	SKU0021	Lazada	1
SO0004612	2025-11-26	SKU0004	Lazada	1
SO0004613	2025-11-26	SKU0015	TikTok	1
SO0004614	2025-11-26	SKU0027	Lazada	2
SO0004615	2025-11-26	SKU0026	E-Store	2
SO0004616	2025-11-26	SKU0013	E-Store	1
SO0004617	2025-11-26	SKU0014	TikTok	2
SO0004618	2025-11-26	SKU0030	Shopee	3
SO0004619	2025-11-26	SKU0010	TikTok	1
SO0004620	2025-11-27	SKU0007	TikTok	1
SO0004621	2025-11-27	SKU0029	Shopee	3
SO0004622	2025-11-27	SKU0023	Lazada	5
SO0004623	2025-11-27	SKU0027	Lazada	1
SO0004624	2025-11-27	SKU0024	Shopee	4
SO0004625	2025-11-27	SKU0001	TikTok	6
SO0004626	2025-11-27	SKU0009	Shopee	1
SO0004627	2025-11-27	SKU0012	Lazada	2
SO0004628	2025-11-28	SKU0003	Shopee	3
SO0004629	2025-11-28	SKU0016	E-Store	1
SO0004630	2025-11-28	SKU0002	TikTok	6
SO0004631	2025-11-28	SKU0030	Project	2
SO0004632	2025-11-28	SKU0008	Lazada	1
SO0004633	2025-11-29	SKU0005	Shopee	3
SO0004634	2025-11-29	SKU0012	Project	3
SO0004635	2025-11-29	SKU0029	Lazada	7
SO0004636	2025-11-29	SKU0028	Shopee	2
SO0004637	2025-11-29	SKU0006	TikTok	3
SO0004638	2025-11-30	SKU0005	Shopee	1
SO0004639	2025-11-30	SKU0012	E-Store	3
SO0004640	2025-11-30	SKU0014	Lazada	1
SO0004641	2025-11-30	SKU0029	Shopee	2
SO0004642	2025-11-30	SKU0025	Lazada	3
SO0004643	2025-11-30	SKU0013	TikTok	7
SO0004644	2025-11-30	SKU0026	Project	4
SO0004645	2025-11-30	SKU0017	Lazada	5
SO0004646	2025-12-01	SKU0027	Lazada	1
SO0004647	2025-12-01	SKU0016	Shopee	2
SO0004648	2025-12-01	SKU0022	Project	5
SO0004649	2025-12-02	SKU0028	Shopee	4
SO0004650	2025-12-02	SKU0007	E-Store	1
SO0004651	2025-12-02	SKU0013	E-Store	5
SO0004652	2025-12-02	SKU0030	Lazada	2
SO0004653	2025-12-02	SKU0024	Project	7
SO0004654	2025-12-02	SKU0009	Shopee	1
SO0004655	2025-12-02	SKU0015	Project	1
SO0004656	2025-12-02	SKU0003	TikTok	3
SO0004657	2025-12-02	SKU0010	Shopee	2
SO0004658	2025-12-02	SKU0021	Lazada	2
SO0004659	2025-12-03	SKU0028	Project	6
SO0004660	2025-12-03	SKU0029	TikTok	3
SO0004661	2025-12-04	SKU0009	Shopee	1
SO0004662	2025-12-04	SKU0015	TikTok	1
SO0004663	2025-12-04	SKU0003	Shopee	3
SO0004664	2025-12-04	SKU0027	Project	1
SO0004665	2025-12-04	SKU0012	Project	1
SO0004666	2025-12-04	SKU0021	Lazada	1
SO0004667	2025-12-04	SKU0008	Shopee	1
SO0004668	2025-12-04	SKU0007	Lazada	1
SO0004669	2025-12-05	SKU0008	Shopee	1
SO0004670	2025-12-05	SKU0018	Shopee	2
SO0004671	2025-12-05	SKU0023	Shopee	2
SO0004672	2025-12-05	SKU0007	E-Store	1
SO0004673	2025-12-05	SKU0019	E-Store	1
SO0004674	2025-12-05	SKU0005	Shopee	1
SO0004675	2025-12-05	SKU0024	Shopee	2
SO0004676	2025-12-05	SKU0029	E-Store	1
SO0004677	2025-12-05	SKU0002	Lazada	4
SO0004678	2025-12-05	SKU0010	TikTok	2
SO0004679	2025-12-06	SKU0029	Project	3
SO0004680	2025-12-06	SKU0027	Shopee	1
SO0004681	2025-12-06	SKU0025	Shopee	5
SO0004682	2025-12-06	SKU0028	E-Store	3
SO0004683	2025-12-06	SKU0003	Lazada	1
SO0004684	2025-12-07	SKU0025	E-Store	4
SO0004685	2025-12-07	SKU0010	Lazada	3
SO0004686	2025-12-07	SKU0015	Lazada	1
SO0004687	2025-12-07	SKU0030	TikTok	1
SO0004688	2025-12-07	SKU0018	Lazada	2
SO0004689	2025-12-07	SKU0008	Shopee	2
SO0004690	2025-12-07	SKU0003	Lazada	2
SO0004691	2025-12-07	SKU0027	Lazada	2
SO0004692	2025-12-07	SKU0017	Shopee	3
SO0004693	2025-12-08	SKU0026	TikTok	4
SO0004694	2025-12-08	SKU0008	E-Store	1
SO0004695	2025-12-08	SKU0005	Shopee	2
SO0004696	2025-12-08	SKU0029	E-Store	2
SO0004697	2025-12-08	SKU0023	Project	2
SO0004698	2025-12-08	SKU0009	Shopee	5
SO0004699	2025-12-08	SKU0025	Shopee	3
SO0004700	2025-12-09	SKU0009	TikTok	2
SO0004701	2025-12-09	SKU0001	Lazada	2
SO0004702	2025-12-09	SKU0003	TikTok	3
SO0004703	2025-12-09	SKU0026	TikTok	4
SO0004704	2025-12-09	SKU0024	Lazada	3
SO0004705	2025-12-09	SKU0014	Lazada	2
SO0004706	2025-12-09	SKU0006	TikTok	1
SO0004707	2025-12-09	SKU0022	Shopee	4
SO0004708	2025-12-09	SKU0011	Shopee	3
SO0004709	2025-12-10	SKU0003	E-Store	2
SO0004710	2025-12-10	SKU0023	TikTok	1
SO0004711	2025-12-10	SKU0002	E-Store	1
SO0004712	2025-12-10	SKU0027	Lazada	2
SO0004713	2025-12-10	SKU0024	Shopee	6
SO0004714	2025-12-10	SKU0026	TikTok	4
SO0004715	2025-12-10	SKU0001	E-Store	3
SO0004716	2025-12-11	SKU0012	TikTok	1
SO0004717	2025-12-11	SKU0001	E-Store	2
SO0004718	2025-12-11	SKU0011	Shopee	4
SO0004719	2025-12-11	SKU0022	TikTok	4
SO0004720	2025-12-11	SKU0004	E-Store	1
SO0004721	2025-12-11	SKU0009	Lazada	1
SO0004722	2025-12-11	SKU0028	TikTok	1
SO0004723	2025-12-11	SKU0002	Project	3
SO0004724	2025-12-11	SKU0007	Lazada	1
SO0004725	2025-12-12	SKU0004	TikTok	2
SO0004726	2025-12-12	SKU0023	TikTok	3
SO0004727	2025-12-12	SKU0026	Lazada	3
SO0004728	2025-12-12	SKU0024	E-Store	5
SO0004729	2025-12-12	SKU0018	Lazada	1
SO0004730	2025-12-12	SKU0027	Project	1
SO0004731	2025-12-13	SKU0013	Shopee	4
SO0004732	2025-12-13	SKU0008	Lazada	2
SO0004733	2025-12-13	SKU0028	Shopee	3
SO0004734	2025-12-13	SKU0011	Shopee	1
SO0004735	2025-12-13	SKU0006	Shopee	1
SO0004736	2025-12-13	SKU0010	Shopee	1
SO0004737	2025-12-13	SKU0012	Lazada	1
SO0004738	2025-12-13	SKU0026	Shopee	4
SO0004739	2025-12-13	SKU0027	Project	1
SO0004740	2025-12-14	SKU0003	Lazada	3
SO0004741	2025-12-14	SKU0017	Lazada	2
SO0004742	2025-12-14	SKU0002	TikTok	3
SO0004743	2025-12-14	SKU0027	TikTok	4
SO0004744	2025-12-14	SKU0006	Shopee	1
SO0004745	2025-12-14	SKU0024	TikTok	1
SO0004746	2025-12-14	SKU0001	TikTok	2
SO0004747	2025-12-15	SKU0005	Shopee	1
SO0004748	2025-12-15	SKU0028	Shopee	5
SO0004749	2025-12-15	SKU0013	Lazada	5
SO0004750	2025-12-15	SKU0027	Lazada	2
SO0004751	2025-12-15	SKU0003	Project	4
SO0004752	2025-12-16	SKU0013	E-Store	6
SO0004753	2025-12-16	SKU0003	Project	6
SO0004754	2025-12-16	SKU0020	Shopee	2
SO0004755	2025-12-16	SKU0014	Lazada	1
SO0004756	2025-12-16	SKU0002	Shopee	4
SO0004757	2025-12-16	SKU0009	Lazada	2
SO0004758	2025-12-17	SKU0002	E-Store	1
SO0004759	2025-12-17	SKU0011	E-Store	3
SO0004760	2025-12-17	SKU0020	E-Store	1
SO0004761	2025-12-17	SKU0022	TikTok	2
SO0004762	2025-12-17	SKU0008	TikTok	4
SO0004763	2025-12-18	SKU0011	E-Store	2
SO0004764	2025-12-18	SKU0002	Project	1
SO0004765	2025-12-18	SKU0020	TikTok	2
SO0004766	2025-12-18	SKU0029	TikTok	3
SO0004767	2025-12-18	SKU0021	TikTok	3
SO0004768	2025-12-18	SKU0005	Lazada	2
SO0004769	2025-12-18	SKU0015	Project	1
SO0004770	2025-12-18	SKU0023	Shopee	4
SO0004771	2025-12-19	SKU0024	Lazada	4
SO0004772	2025-12-19	SKU0001	Shopee	3
SO0004773	2025-12-19	SKU0023	Lazada	3
SO0004774	2025-12-19	SKU0013	Shopee	6
SO0004775	2025-12-19	SKU0012	TikTok	1
SO0004776	2025-12-19	SKU0017	Lazada	4
SO0004777	2025-12-19	SKU0030	E-Store	2
SO0004778	2025-12-19	SKU0025	TikTok	6
SO0004779	2025-12-20	SKU0023	Project	1
SO0004780	2025-12-20	SKU0002	TikTok	3
SO0004781	2025-12-20	SKU0027	TikTok	1
SO0004782	2025-12-20	SKU0006	Shopee	4
SO0004783	2025-12-20	SKU0021	E-Store	2
SO0004784	2025-12-20	SKU0014	Project	1
SO0004785	2025-12-20	SKU0028	Project	4
SO0004786	2025-12-20	SKU0029	E-Store	2
SO0004787	2025-12-20	SKU0017	E-Store	4
SO0004788	2025-12-21	SKU0001	TikTok	2
SO0004789	2025-12-21	SKU0028	E-Store	3
SO0004790	2025-12-21	SKU0015	Project	1
SO0004791	2025-12-21	SKU0011	Lazada	1
SO0004792	2025-12-22	SKU0017	Project	2
SO0004793	2025-12-22	SKU0008	Project	2
SO0004794	2025-12-22	SKU0029	E-Store	6
SO0004795	2025-12-22	SKU0024	Lazada	2
SO0004796	2025-12-22	SKU0012	TikTok	1
SO0004797	2025-12-22	SKU0009	Shopee	1
SO0004798	2025-12-22	SKU0030	Lazada	3
SO0004799	2025-12-23	SKU0002	TikTok	2
SO0004800	2025-12-23	SKU0027	TikTok	1
SO0004801	2025-12-23	SKU0028	Shopee	2
SO0004802	2025-12-23	SKU0024	Lazada	2
SO0004803	2025-12-23	SKU0003	Project	2
SO0004804	2025-12-23	SKU0012	E-Store	2
SO0004805	2025-12-23	SKU0026	E-Store	2
SO0004806	2025-12-23	SKU0013	Lazada	4
SO0004807	2025-12-23	SKU0018	Project	1
SO0004808	2025-12-24	SKU0003	Lazada	3
SO0004809	2025-12-24	SKU0011	Lazada	3
SO0004810	2025-12-24	SKU0012	Project	4
SO0004811	2025-12-24	SKU0025	Shopee	3
SO0004812	2025-12-24	SKU0022	Shopee	2
SO0004813	2025-12-24	SKU0018	Shopee	1
SO0004814	2025-12-24	SKU0001	Shopee	1
SO0004815	2025-12-24	SKU0002	Lazada	5
SO0004816	2025-12-24	SKU0030	Lazada	2
SO0004817	2025-12-25	SKU0005	TikTok	4
SO0004818	2025-12-25	SKU0016	Shopee	5
SO0004819	2025-12-25	SKU0028	Project	1
SO0004820	2025-12-25	SKU0020	Shopee	1
SO0004821	2025-12-25	SKU0001	Lazada	4
SO0004822	2025-12-25	SKU0022	Project	4
SO0004823	2025-12-25	SKU0030	Shopee	3
SO0004824	2025-12-26	SKU0013	Shopee	6
SO0004825	2025-12-26	SKU0022	TikTok	4
SO0004826	2025-12-26	SKU0010	Shopee	3
SO0004827	2025-12-26	SKU0018	E-Store	1
SO0004828	2025-12-26	SKU0025	E-Store	2
SO0004829	2025-12-26	SKU0001	TikTok	2
SO0004830	2025-12-26	SKU0028	E-Store	7
SO0004831	2025-12-27	SKU0020	TikTok	1
SO0004832	2025-12-27	SKU0016	Shopee	1
SO0004833	2025-12-27	SKU0007	Shopee	1
SO0004834	2025-12-27	SKU0018	Shopee	1
SO0004835	2025-12-27	SKU0003	TikTok	3
SO0004836	2025-12-27	SKU0011	E-Store	3
SO0004837	2025-12-28	SKU0025	Shopee	4
SO0004838	2025-12-28	SKU0004	Project	1
SO0004839	2025-12-28	SKU0005	Lazada	1
SO0004840	2025-12-28	SKU0010	Project	2
SO0004841	2025-12-28	SKU0018	TikTok	3
SO0004842	2025-12-28	SKU0024	TikTok	2
SO0004843	2025-12-28	SKU0001	Shopee	4
SO0004844	2025-12-28	SKU0014	E-Store	2
SO0004845	2025-12-28	SKU0023	E-Store	2
SO0004846	2025-12-29	SKU0005	Shopee	5
SO0004847	2025-12-29	SKU0011	E-Store	2
SO0004848	2025-12-29	SKU0013	Project	7
SO0004849	2025-12-29	SKU0025	Shopee	2
SO0004850	2025-12-29	SKU0016	Lazada	1
SO0004851	2025-12-29	SKU0017	Lazada	2
SO0004852	2025-12-29	SKU0023	Lazada	4
SO0004853	2025-12-29	SKU0009	Lazada	1
SO0004854	2025-12-29	SKU0007	Lazada	1
SO0004855	2025-12-30	SKU0017	Shopee	2
SO0004856	2025-12-30	SKU0015	Shopee	1
SO0004857	2025-12-30	SKU0011	Project	3
SO0004858	2025-12-30	SKU0030	E-Store	2
SO0004859	2025-12-30	SKU0003	Shopee	5
SO0004860	2025-12-30	SKU0012	E-Store	4
SO0004861	2025-12-30	SKU0022	Project	7
SO0004862	2025-12-30	SKU0010	Lazada	1
SO0004863	2025-12-30	SKU0002	TikTok	2
SO0004864	2025-12-31	SKU0024	Shopee	4
SO0004865	2025-12-31	SKU0018	E-Store	1
SO0004866	2025-12-31	SKU0013	Shopee	6
SO0004867	2025-12-31	SKU0026	Shopee	1
SO0004868	2025-12-31	SKU0025	Shopee	4
SO0004869	2025-12-31	SKU0020	TikTok	1
SO0004870	2025-12-31	SKU0009	Shopee	2
SO0004871	2025-12-31	SKU0001	Lazada	2
SO0004872	2025-12-31	SKU0030	Lazada	1
SO0004873	2025-12-31	SKU0012	Shopee	2
SO0004874	2025-12-31	SKU0003	E-Store	4
SO9003101	2025-07-05	SKU0031	Shopee	22
SO9003102	2025-08-06	SKU0031	Lazada	24
SO9003103	2025-09-08	SKU0031	TikTok	28
SO9003104	2025-10-04	SKU0031	E-Store	30
SO9003105	2025-11-07	SKU0031	Shopee	36
SO9003106	2025-12-12	SKU0031	Project	42
SO9003201	2025-03-11	SKU0032	Lazada	3
SO9003202	2025-04-15	SKU0032	Shopee	2
SO9003203	2025-05-09	SKU0032	E-Store	1
SO9003301	2025-07-03	SKU0033	Project	10
SO9003302	2025-08-05	SKU0033	Lazada	12
SO9003303	2025-09-07	SKU0033	Shopee	14
SO9003304	2025-10-06	SKU0033	TikTok	15
SO9003305	2025-11-09	SKU0033	Project	18
SO9003306	2025-12-14	SKU0033	E-Store	15
SO9003401	2025-07-08	SKU0034	Shopee	8
SO9003402	2025-08-10	SKU0034	Lazada	9
SO9003403	2025-09-12	SKU0034	TikTok	10
SO9003404	2025-10-15	SKU0034	Project	12
SO9003405	2025-11-18	SKU0034	Shopee	14
SO9003406	2025-12-20	SKU0034	E-Store	16
SO9003501	2025-07-04	SKU0035	Shopee	11
SO9003502	2025-08-04	SKU0035	Lazada	11
SO9003503	2025-09-04	SKU0035	TikTok	12
SO9003504	2025-10-04	SKU0035	Project	12
SO9003505	2025-11-04	SKU0035	Shopee	13
SO9003506	2025-12-04	SKU0035	E-Store	13
\.


--
-- TOC entry 4168 (class 0 OID 25221)
-- Dependencies: 223
-- Data for Name: service_tickets; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.service_tickets (ticket_id, sku_id, issue_type, severity, date_opened, date_closed) FROM stdin;
T0000001	SKU0001	No Power	Minor	2025-01-26	2025-01-30
T0000002	SKU0002	Overheating	Minor	2025-04-20	2025-05-02
T0000003	SKU0002	Leakage	Minor	2025-01-08	2025-01-23
T0000004	SKU0002	Leakage	Minor	2025-12-10	2025-12-23
T0000005	SKU0002	Sensor Error	Minor	2025-11-13	2025-11-27
T0000006	SKU0002	Leakage	Critical	2025-05-26	2025-06-05
T0000007	SKU0002	No Power	Major	2025-07-23	2025-08-10
T0000008	SKU0002	No Power	Minor	2025-07-17	2025-07-28
T0000009	SKU0002	Leakage	Minor	2025-05-06	2025-05-11
T0000010	SKU0002	Noise	Minor	2025-05-21	2025-05-24
T0000011	SKU0003	Cosmetic Damage	Minor	2025-03-15	2025-04-02
T0000012	SKU0003	Leakage	Minor	2025-12-25	2025-12-26
T0000013	SKU0003	Noise	Minor	2025-09-04	2025-09-11
T0000014	SKU0003	Sensor Error	Major	2025-07-01	2025-07-16
T0000015	SKU0003	No Power	Major	2025-12-06	2025-12-25
T0000016	SKU0003	Cosmetic Damage	Minor	2025-04-10	2025-04-19
T0000017	SKU0003	Leakage	Minor	2025-05-23	2025-06-02
T0000018	SKU0003	Sensor Error	Minor	2025-07-06	2025-07-12
T0000019	SKU0003	Cosmetic Damage	Minor	2025-05-17	2025-06-06
T0000020	SKU0003	Cosmetic Damage	Minor	2025-08-09	2025-08-10
T0000021	SKU0003	Leakage	Major	2025-09-19	2025-10-09
T0000022	SKU0003	Sensor Error	Major	2025-12-04	2025-12-22
T0000023	SKU0003	Cosmetic Damage	Major	2025-01-06	2025-01-25
T0000024	SKU0004	Noise	Minor	2025-02-06	2025-02-22
T0000025	SKU0005	Overheating	Minor	2025-03-10	2025-03-25
T0000026	SKU0005	Cosmetic Damage	Major	2025-11-12	2025-11-27
T0000027	SKU0006	No Power	Major	2025-11-17	2025-11-28
T0000028	SKU0006	No Power	Minor	2025-11-18	2025-11-28
T0000029	SKU0006	Overheating	Minor	2025-12-05	2025-12-12
T0000030	SKU0006	No Power	Minor	2025-04-22	2025-05-12
T0000031	SKU0008	Sensor Error	Critical	2025-04-11	2025-04-21
T0000032	SKU0008	Overheating	Minor	2025-12-16	2025-12-19
T0000033	SKU0008	Leakage	Critical	2025-07-26	2025-07-29
T0000034	SKU0009	Cosmetic Damage	Minor	2025-12-09	2025-12-10
T0000035	SKU0009	Leakage	Critical	2025-01-11	2025-01-27
T0000036	SKU0009	Cosmetic Damage	Minor	2025-08-05	2025-08-15
T0000037	SKU0009	Sensor Error	Critical	2025-11-11	2025-11-22
T0000038	SKU0009	Overheating	Major	2025-10-12	2025-10-15
T0000039	SKU0009	Leakage	Critical	2025-10-01	2025-10-20
T0000040	SKU0010	Sensor Error	Minor	2025-06-22	2025-07-02
T0000041	SKU0011	Noise	Minor	2025-11-15	2025-11-18
T0000042	SKU0012	Sensor Error	Major	2025-09-17	2025-09-20
T0000043	SKU0013	Sensor Error	Minor	2025-03-07	2025-03-18
T0000044	SKU0013	No Power	Minor	2025-08-10	2025-08-21
T0000045	SKU0013	Noise	Major	2025-11-19	2025-11-30
T0000046	SKU0013	Cosmetic Damage	Minor	2025-01-02	2025-01-03
T0000047	SKU0013	Overheating	Minor	2025-09-04	2025-09-15
T0000048	SKU0013	Overheating	Minor	2025-01-01	2025-01-07
T0000049	SKU0013	Overheating	Critical	2025-11-20	2025-11-29
T0000050	SKU0013	Sensor Error	Minor	2025-07-06	2025-07-17
T0000051	SKU0013	Sensor Error	Critical	2025-07-22	2025-07-26
T0000052	SKU0013	Cosmetic Damage	Minor	2025-10-20	2025-11-01
T0000053	SKU0014	Overheating	Minor	2025-06-25	2025-07-11
T0000054	SKU0014	Leakage	Major	2025-02-04	2025-02-11
T0000055	SKU0015	Noise	Minor	2025-01-01	2025-01-20
T0000056	SKU0015	Sensor Error	Major	2025-03-09	2025-03-28
T0000057	SKU0016	Leakage	Minor	2025-10-02	2025-10-04
T0000058	SKU0016	Cosmetic Damage	Minor	2025-12-08	2025-12-23
T0000059	SKU0017	No Power	Minor	2025-07-09	2025-07-11
T0000060	SKU0017	No Power	Critical	2025-03-21	2025-03-31
T0000061	SKU0017	Cosmetic Damage	Major	2025-02-24	2025-03-12
T0000062	SKU0017	Leakage	Minor	2025-06-16	2025-07-05
T0000063	SKU0017	Sensor Error	Major	2025-03-11	2025-03-15
T0000064	SKU0017	No Power	Critical	2025-05-11	2025-05-27
T0000065	SKU0017	Cosmetic Damage	Minor	2025-04-11	2025-04-18
T0000066	SKU0017	Cosmetic Damage	Minor	2025-12-13	2025-12-27
T0000067	SKU0018	Noise	Minor	2025-02-08	2025-02-09
T0000068	SKU0018	No Power	Minor	2025-10-22	2025-10-28
T0000069	SKU0018	Cosmetic Damage	Major	2025-12-12	2025-12-26
T0000070	SKU0018	Leakage	Major	2025-03-12	2025-03-24
T0000071	SKU0019	Sensor Error	Minor	2025-10-19	2025-10-21
T0000072	SKU0020	No Power	Critical	2025-11-09	2025-11-23
T0000073	SKU0020	No Power	Minor	2025-11-02	2025-11-20
T0000074	SKU0021	No Power	Critical	2025-06-21	2025-07-10
T0000075	SKU0021	Noise	Minor	2025-01-25	2025-02-05
T0000076	SKU0021	Noise	Major	2025-12-03	2025-12-08
T0000077	SKU0022	No Power	Minor	2025-09-07	2025-09-09
T0000078	SKU0022	Leakage	Minor	2025-05-02	2025-05-06
T0000079	SKU0022	Overheating	Minor	2025-12-08	2025-12-25
T0000080	SKU0022	Cosmetic Damage	Minor	2025-05-20	2025-06-04
T0000081	SKU0022	Leakage	Major	2025-04-02	2025-04-19
T0000082	SKU0022	Overheating	Minor	2025-06-05	2025-06-19
T0000083	SKU0023	No Power	Minor	2025-11-21	2025-11-29
T0000084	SKU0024	Noise	Major	2025-04-07	2025-04-17
T0000085	SKU0024	Sensor Error	Minor	2025-05-21	2025-05-25
T0000086	SKU0024	Overheating	Minor	2025-08-07	2025-08-25
T0000087	SKU0024	Overheating	Minor	2025-10-22	2025-10-30
T0000088	SKU0024	No Power	Minor	2025-02-17	2025-03-02
T0000089	SKU0024	Cosmetic Damage	Critical	2025-03-07	2025-03-16
T0000090	SKU0024	Cosmetic Damage	Critical	2025-06-08	2025-06-23
T0000091	SKU0024	Overheating	Minor	2025-03-16	2025-03-26
T0000092	SKU0024	Sensor Error	Critical	2025-04-21	2025-05-10
T0000093	SKU0024	Leakage	Minor	2025-02-06	2025-02-25
T0000094	SKU0024	Overheating	Minor	2025-01-17	2025-01-22
T0000095	SKU0024	No Power	Critical	2025-04-17	2025-04-27
T0000096	SKU0024	No Power	Minor	2025-10-08	2025-10-26
T0000097	SKU0024	Cosmetic Damage	Major	2025-06-04	2025-06-09
T0000098	SKU0024	Cosmetic Damage	Minor	2025-09-23	2025-09-24
T0000099	SKU0025	Sensor Error	Minor	2025-12-18	2026-01-04
T0000100	SKU0026	No Power	Minor	2025-03-26	2025-04-06
T0000101	SKU0026	Cosmetic Damage	Minor	2025-05-22	2025-06-03
T0000102	SKU0026	No Power	Major	2025-08-01	2025-08-17
T0000103	SKU0026	Sensor Error	Minor	2025-01-08	2025-01-14
T0000104	SKU0026	Noise	Minor	2025-08-19	2025-08-25
T0000105	SKU0026	Sensor Error	Minor	2025-10-11	2025-10-31
T0000106	SKU0026	Leakage	Major	2025-06-11	2025-06-21
T0000107	SKU0026	Noise	Minor	2025-11-24	2025-12-14
T0000108	SKU0026	No Power	Major	2025-05-13	2025-05-20
T0000109	SKU0027	No Power	Major	2025-01-15	2025-01-20
T0000110	SKU0027	Sensor Error	Minor	2025-05-07	2025-05-14
T0000111	SKU0028	Leakage	Minor	2025-03-20	2025-04-03
T0000112	SKU0028	Overheating	Major	2025-06-11	2025-06-29
T0000113	SKU0028	Sensor Error	Major	2025-10-17	2025-10-31
T0000114	SKU0028	Cosmetic Damage	Minor	2025-08-20	2025-08-25
T0000115	SKU0028	Cosmetic Damage	Major	2025-02-05	2025-02-22
T0000116	SKU0028	Cosmetic Damage	Minor	2025-11-27	2025-11-30
T0000117	SKU0028	Cosmetic Damage	Major	2025-10-20	2025-11-07
T0000118	SKU0028	Cosmetic Damage	Critical	2025-05-06	2025-05-26
T0000119	SKU0028	No Power	Major	2025-05-27	2025-06-09
T0000120	SKU0028	Overheating	Minor	2025-06-03	2025-06-09
T0000121	SKU0029	Cosmetic Damage	Major	2025-10-18	2025-10-28
T0000122	SKU0029	Noise	Minor	2025-12-15	2025-12-25
T0000123	SKU0029	No Power	Major	2025-02-14	2025-02-27
T0000124	SKU0029	Leakage	Minor	2025-02-13	2025-02-22
T0000125	SKU0029	Noise	Major	2025-06-25	2025-07-04
T0000126	SKU0030	Cosmetic Damage	Minor	2025-01-13	2025-01-18
T0000127	SKU0030	No Power	Minor	2025-09-07	2025-09-22
T0000128	SKU0030	Sensor Error	Minor	2025-12-15	2025-12-25
T0000129	SKU0030	Noise	Major	2025-05-24	2025-06-12
T0000130	SKU0030	No Power	Major	2025-02-08	2025-02-27
T0000131	SKU0030	Leakage	Minor	2025-06-04	2025-06-11
T0000132	SKU0030	No Power	Minor	2025-09-20	2025-10-01
T0000133	SKU0030	Sensor Error	Major	2025-10-07	2025-10-17
T0000134	SKU0030	Cosmetic Damage	Minor	2025-08-14	2025-08-20
T0000135	SKU0030	Sensor Error	Minor	2025-03-27	2025-03-31
T0000136	SKU0030	Overheating	Major	2025-10-11	2025-10-16
T0000137	SKU0030	Overheating	Minor	2025-04-26	2025-05-04
T0000138	SKU0030	Sensor Error	Minor	2025-10-03	2025-10-16
T0000139	SKU0030	Overheating	Major	2025-12-14	2025-12-18
T0000140	SKU0030	Overheating	Major	2025-03-26	2025-03-28
T9003101	SKU0031	Noise	Minor	2025-12-18	2025-12-22
T9003301	SKU0033	Leakage	Major	2025-08-02	2025-08-11
T9003302	SKU0033	Sensor Error	Major	2025-09-16	2025-09-24
T9003303	SKU0033	No Power	Critical	2025-10-05	2025-10-17
T9003304	SKU0033	Leakage	Major	2025-11-08	2025-11-18
T9003305	SKU0033	Overheating	Major	2025-11-29	2025-12-07
T9003306	SKU0033	No Power	Major	2025-12-20	2025-12-29
T9003401	SKU0034	Cosmetic Damage	Minor	2025-10-21	2025-10-25
T9003402	SKU0034	Noise	Minor	2025-12-11	2025-12-15
T9003501	SKU0035	Sensor Error	Minor	2025-11-06	2025-11-12
\.


--
-- TOC entry 4162 (class 0 OID 25149)
-- Dependencies: 217
-- Data for Name: suppliers; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.suppliers (supplier_id, supplier_name, standard_lead_time_days, country) FROM stdin;
S001	Principal 1	30	JP
S002	Principal 2	60	CN
S003	Principal 3	45	CN
S004	Principal 4	45	JP
S005	Principal 5	45	MY
S006	Principal 6	60	JP
S007	Principal 7	30	MY
\.


--
-- TOC entry 4164 (class 0 OID 25168)
-- Dependencies: 219
-- Data for Name: warehouses; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.warehouses (warehouse_code, warehouse_type, location) FROM stdin;
WH-MAIN	SELLABLE	HQ
WH-EAST	SELLABLE	East
WH-NORTH	SELLABLE	North
WH-WEST	SELLABLE	West
WH-SOUTH	SELLABLE	South
BP-DMG	BAD_PACKAGING	HQ
PRJ-RES	PROJECT_RESERVED	HQ
\.


--
-- TOC entry 4179 (class 0 OID 0)
-- Dependencies: 225
-- Name: purchase_requests_pr_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.purchase_requests_pr_id_seq', 1, true);


--
-- TOC entry 3996 (class 2606 OID 25193)
-- Name: inventory_snapshot inventory_snapshot_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inventory_snapshot
    ADD CONSTRAINT inventory_snapshot_pkey PRIMARY KEY (snapshot_date, sku_id, warehouse_code, stock_status);


--
-- TOC entry 3988 (class 2606 OID 25162)
-- Name: products products_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_pkey PRIMARY KEY (sku_id);


--
-- TOC entry 3999 (class 2606 OID 25210)
-- Name: purchase_orders purchase_orders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders
    ADD CONSTRAINT purchase_orders_pkey PRIMARY KEY (po_no, po_part, sku_id);


--
-- TOC entry 4005 (class 2606 OID 25248)
-- Name: purchase_requests purchase_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_requests
    ADD CONSTRAINT purchase_requests_pkey PRIMARY KEY (pr_id);


--
-- TOC entry 3993 (class 2606 OID 25181)
-- Name: sales_transactions sales_transactions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_transactions
    ADD CONSTRAINT sales_transactions_pkey PRIMARY KEY (sales_order_id);


--
-- TOC entry 4002 (class 2606 OID 25227)
-- Name: service_tickets service_tickets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.service_tickets
    ADD CONSTRAINT service_tickets_pkey PRIMARY KEY (ticket_id);


--
-- TOC entry 3986 (class 2606 OID 25155)
-- Name: suppliers suppliers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.suppliers
    ADD CONSTRAINT suppliers_pkey PRIMARY KEY (supplier_id);


--
-- TOC entry 3990 (class 2606 OID 25174)
-- Name: warehouses warehouses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.warehouses
    ADD CONSTRAINT warehouses_pkey PRIMARY KEY (warehouse_code);


--
-- TOC entry 3994 (class 1259 OID 25255)
-- Name: idx_inv_sku_snap; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_inv_sku_snap ON public.inventory_snapshot USING btree (sku_id, snapshot_date);


--
-- TOC entry 3997 (class 1259 OID 25256)
-- Name: idx_po_sku_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_po_sku_status ON public.purchase_orders USING btree (sku_id, status);


--
-- TOC entry 4003 (class 1259 OID 25264)
-- Name: idx_pr_status_created; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_pr_status_created ON public.purchase_requests USING btree (status, created_at DESC);


--
-- TOC entry 3991 (class 1259 OID 25254)
-- Name: idx_sales_sku_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_sales_sku_date ON public.sales_transactions USING btree (sku_id, date);


--
-- TOC entry 4000 (class 1259 OID 25257)
-- Name: idx_tickets_sku_opened; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_tickets_sku_opened ON public.service_tickets USING btree (sku_id, date_opened);


--
-- TOC entry 4006 (class 1259 OID 25309)
-- Name: ux_pending_pr_per_sku; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_pending_pr_per_sku ON public.purchase_requests USING btree (sku_id) WHERE (status = 'PENDING'::text);


--
-- TOC entry 4009 (class 2606 OID 25194)
-- Name: inventory_snapshot inventory_snapshot_sku_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inventory_snapshot
    ADD CONSTRAINT inventory_snapshot_sku_id_fkey FOREIGN KEY (sku_id) REFERENCES public.products(sku_id);


--
-- TOC entry 4010 (class 2606 OID 25199)
-- Name: inventory_snapshot inventory_snapshot_warehouse_code_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inventory_snapshot
    ADD CONSTRAINT inventory_snapshot_warehouse_code_fkey FOREIGN KEY (warehouse_code) REFERENCES public.warehouses(warehouse_code);


--
-- TOC entry 4007 (class 2606 OID 25163)
-- Name: products products_supplier_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES public.suppliers(supplier_id);


--
-- TOC entry 4011 (class 2606 OID 25216)
-- Name: purchase_orders purchase_orders_sku_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders
    ADD CONSTRAINT purchase_orders_sku_id_fkey FOREIGN KEY (sku_id) REFERENCES public.products(sku_id);


--
-- TOC entry 4012 (class 2606 OID 25211)
-- Name: purchase_orders purchase_orders_supplier_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_orders
    ADD CONSTRAINT purchase_orders_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES public.suppliers(supplier_id);


--
-- TOC entry 4014 (class 2606 OID 25249)
-- Name: purchase_requests purchase_requests_sku_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.purchase_requests
    ADD CONSTRAINT purchase_requests_sku_id_fkey FOREIGN KEY (sku_id) REFERENCES public.products(sku_id);


--
-- TOC entry 4008 (class 2606 OID 25182)
-- Name: sales_transactions sales_transactions_sku_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sales_transactions
    ADD CONSTRAINT sales_transactions_sku_id_fkey FOREIGN KEY (sku_id) REFERENCES public.products(sku_id);


--
-- TOC entry 4013 (class 2606 OID 25228)
-- Name: service_tickets service_tickets_sku_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.service_tickets
    ADD CONSTRAINT service_tickets_sku_id_fkey FOREIGN KEY (sku_id) REFERENCES public.products(sku_id);


-- Completed on 2026-03-08 20:13:57

--
-- PostgreSQL database dump complete
--

