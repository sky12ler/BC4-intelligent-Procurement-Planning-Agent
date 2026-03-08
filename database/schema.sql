-- DROP SCHEMA public;

-- CREATE SCHEMA public AUTHORIZATION pgadmin;

-- DROP SEQUENCE purchase_requests_pr_id_seq;

CREATE SEQUENCE purchase_requests_pr_id_seq
	INCREMENT BY 1
	MINVALUE 1
	MAXVALUE 9223372036854775807
	START 1
	CACHE 1
	NO CYCLE;-- public.promotions definition

-- Drop table

-- DROP TABLE promotions;

CREATE TABLE promotions (
	event_name text NULL,
	start_date date NULL,
	end_date date NULL,
	category_scope text NULL,
	uplift_multiplier numeric(6, 2) NULL
);


-- public.suppliers definition

-- Drop table

-- DROP TABLE suppliers;

CREATE TABLE suppliers (
	supplier_id text NOT NULL,
	supplier_name text NULL,
	standard_lead_time_days int4 NULL,
	country text NULL,
	CONSTRAINT suppliers_pkey PRIMARY KEY (supplier_id)
);


-- public.warehouses definition

-- Drop table

-- DROP TABLE warehouses;

CREATE TABLE warehouses (
	warehouse_code text NOT NULL,
	warehouse_type text NULL,
	"location" text NULL,
	CONSTRAINT warehouses_pkey PRIMARY KEY (warehouse_code)
);


-- public.products definition

-- Drop table

-- DROP TABLE products;

CREATE TABLE products (
	sku_id text NOT NULL,
	model text NULL,
	category text NULL,
	description text NULL,
	supplier_id text NULL,
	lifecycle_status text NULL,
	carton_length_cm int4 NULL,
	carton_width_cm int4 NULL,
	carton_height_cm int4 NULL,
	carton_weight_kg numeric(8, 2) NULL,
	CONSTRAINT products_pkey PRIMARY KEY (sku_id),
	CONSTRAINT products_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id)
);


-- public.purchase_orders definition

-- Drop table

-- DROP TABLE purchase_orders;

CREATE TABLE purchase_orders (
	po_no text NOT NULL,
	po_part int4 NOT NULL,
	issue_date date NULL,
	eta_date date NULL,
	supplier_id text NULL,
	sku_id text NOT NULL,
	qty_ordered int4 NULL,
	qty_received int4 NULL,
	qty_in_transit int4 NULL,
	status text NULL,
	CONSTRAINT purchase_orders_pkey PRIMARY KEY (po_no, po_part, sku_id),
	CONSTRAINT purchase_orders_sku_id_fkey FOREIGN KEY (sku_id) REFERENCES products(sku_id),
	CONSTRAINT purchase_orders_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id)
);
CREATE INDEX idx_po_sku_status ON public.purchase_orders USING btree (sku_id, status);


-- public.purchase_requests definition

-- Drop table

-- DROP TABLE purchase_requests;

CREATE TABLE purchase_requests (
	pr_id bigserial NOT NULL,
	created_at timestamptz DEFAULT now() NULL,
	sku_id text NULL,
	recommended_qty int4 NULL,
	reason text NULL,
	status text DEFAULT 'PENDING'::text NULL,
	approver text NULL,
	decided_at timestamptz NULL,
	"comment" text NULL,
	CONSTRAINT purchase_requests_pkey PRIMARY KEY (pr_id),
	CONSTRAINT purchase_requests_sku_id_fkey FOREIGN KEY (sku_id) REFERENCES products(sku_id)
);
CREATE INDEX idx_pr_status_created ON public.purchase_requests USING btree (status, created_at DESC);
CREATE UNIQUE INDEX ux_pending_pr_per_sku ON public.purchase_requests USING btree (sku_id) WHERE (status = 'PENDING'::text);


-- public.sales_transactions definition

-- Drop table

-- DROP TABLE sales_transactions;

CREATE TABLE sales_transactions (
	sales_order_id text NOT NULL,
	"date" date NULL,
	sku_id text NULL,
	channel text NULL,
	qty int4 NULL,
	CONSTRAINT sales_transactions_pkey PRIMARY KEY (sales_order_id),
	CONSTRAINT sales_transactions_sku_id_fkey FOREIGN KEY (sku_id) REFERENCES products(sku_id)
);
CREATE INDEX idx_sales_sku_date ON public.sales_transactions USING btree (sku_id, date);


-- public.service_tickets definition

-- Drop table

-- DROP TABLE service_tickets;

CREATE TABLE service_tickets (
	ticket_id text NOT NULL,
	sku_id text NULL,
	issue_type text NULL,
	severity text NULL,
	date_opened date NULL,
	date_closed date NULL,
	CONSTRAINT service_tickets_pkey PRIMARY KEY (ticket_id),
	CONSTRAINT service_tickets_sku_id_fkey FOREIGN KEY (sku_id) REFERENCES products(sku_id)
);
CREATE INDEX idx_tickets_sku_opened ON public.service_tickets USING btree (sku_id, date_opened);


-- public.inventory_snapshot definition

-- Drop table

-- DROP TABLE inventory_snapshot;

CREATE TABLE inventory_snapshot (
	snapshot_date date NOT NULL,
	sku_id text NOT NULL,
	warehouse_code text NOT NULL,
	qty_on_hand int4 NULL,
	stock_status text NOT NULL,
	CONSTRAINT inventory_snapshot_pkey PRIMARY KEY (snapshot_date, sku_id, warehouse_code, stock_status),
	CONSTRAINT inventory_snapshot_sku_id_fkey FOREIGN KEY (sku_id) REFERENCES products(sku_id),
	CONSTRAINT inventory_snapshot_warehouse_code_fkey FOREIGN KEY (warehouse_code) REFERENCES warehouses(warehouse_code)
);
CREATE INDEX idx_inv_sku_snap ON public.inventory_snapshot USING btree (sku_id, snapshot_date);


-- public.vw_sku_metrics source

CREATE OR REPLACE VIEW vw_sku_metrics
AS WITH latest_snap AS (
         SELECT max(inventory_snapshot.snapshot_date) AS snapshot_date
           FROM inventory_snapshot
        ), stock AS (
         SELECT i_1.sku_id,
            sum(
                CASE
                    WHEN w.warehouse_type = 'SELLABLE'::text THEN i_1.qty_on_hand
                    ELSE 0
                END) AS sellable_on_hand,
            sum(
                CASE
                    WHEN w.warehouse_type <> 'SELLABLE'::text THEN i_1.qty_on_hand
                    ELSE 0
                END) AS excluded_on_hand
           FROM inventory_snapshot i_1
             JOIN warehouses w ON w.warehouse_code = i_1.warehouse_code
             JOIN latest_snap ls ON ls.snapshot_date = i_1.snapshot_date
          GROUP BY i_1.sku_id
        ), incoming AS (
         SELECT purchase_orders.sku_id,
            COALESCE(sum(purchase_orders.qty_in_transit), 0::bigint) AS incoming_in_transit
           FROM purchase_orders
          WHERE purchase_orders.status = 'IN_TRANSIT'::text
          GROUP BY purchase_orders.sku_id
        ), monthly_sales AS (
         SELECT sales_transactions.sku_id,
            date_trunc('month'::text, sales_transactions.date::timestamp with time zone)::date AS month,
            sum(sales_transactions.qty) AS qty
           FROM sales_transactions
          GROUP BY sales_transactions.sku_id, (date_trunc('month'::text, sales_transactions.date::timestamp with time zone)::date)
        ), max_month AS (
         SELECT monthly_sales.sku_id,
            max(monthly_sales.month) AS max_month
           FROM monthly_sales
          GROUP BY monthly_sales.sku_id
        ), ams AS (
         SELECT m.sku_id,
            avg(
                CASE
                    WHEN ms.month >= (m.max_month - '2 mons'::interval) THEN ms.qty
                    ELSE NULL::bigint
                END) AS ams_3m,
            avg(
                CASE
                    WHEN ms.month >= (m.max_month - '5 mons'::interval) THEN ms.qty
                    ELSE NULL::bigint
                END) AS ams_6m
           FROM max_month m
             JOIN monthly_sales ms ON ms.sku_id = m.sku_id
          GROUP BY m.sku_id
        ), sold_12m AS (
         SELECT sales_transactions.sku_id,
            sum(sales_transactions.qty) AS sold_qty_12m
           FROM sales_transactions
          WHERE sales_transactions.date >= (( SELECT max(sales_transactions_1.date) - '365 days'::interval
                   FROM sales_transactions sales_transactions_1))
          GROUP BY sales_transactions.sku_id
        ), tickets_12m AS (
         SELECT service_tickets.sku_id,
            count(*) AS tickets_12m
           FROM service_tickets
          WHERE service_tickets.date_opened >= (( SELECT max(sales_transactions.date) - '365 days'::interval
                   FROM sales_transactions))
          GROUP BY service_tickets.sku_id
        )
 SELECT p.sku_id,
    p.category,
    p.supplier_id,
    COALESCE(s.sellable_on_hand, 0::bigint) AS sellable_on_hand,
    COALESCE(s.excluded_on_hand, 0::bigint) AS excluded_on_hand,
    COALESCE(i.incoming_in_transit, 0::bigint) AS incoming_in_transit,
    COALESCE(s.sellable_on_hand, 0::bigint) + COALESCE(i.incoming_in_transit, 0::bigint) AS total_stock,
    COALESCE(a.ams_3m, 0::numeric) AS ams_3m,
    COALESCE(a.ams_6m, 0::numeric) AS ams_6m,
    (COALESCE(s.sellable_on_hand, 0::bigint) + COALESCE(i.incoming_in_transit, 0::bigint))::numeric / NULLIF(a.ams_3m, 0::numeric) AS stock_lasting_3m,
    (COALESCE(s.sellable_on_hand, 0::bigint) + COALESCE(i.incoming_in_transit, 0::bigint))::numeric / NULLIF(a.ams_6m, 0::numeric) AS stock_lasting_6m,
    COALESCE(t.tickets_12m, 0::bigint)::numeric / NULLIF(COALESCE(sd.sold_qty_12m, 0::bigint), 0)::numeric AS failure_rate_12m
   FROM products p
     LEFT JOIN stock s ON s.sku_id = p.sku_id
     LEFT JOIN incoming i ON i.sku_id = p.sku_id
     LEFT JOIN ams a ON a.sku_id = p.sku_id
     LEFT JOIN sold_12m sd ON sd.sku_id = p.sku_id
     LEFT JOIN tickets_12m t ON t.sku_id = p.sku_id;


-- public.vw_supplier_reliability source

CREATE OR REPLACE VIEW vw_supplier_reliability
AS WITH base AS (
         SELECT purchase_orders.supplier_id,
            purchase_orders.issue_date,
            purchase_orders.eta_date,
            purchase_orders.qty_ordered,
            COALESCE(purchase_orders.qty_received, 0) AS qty_received,
            COALESCE(purchase_orders.qty_in_transit, 0) AS qty_in_transit,
            purchase_orders.qty_ordered - COALESCE(purchase_orders.qty_received, 0) AS backlog_units,
                CASE
                    WHEN purchase_orders.eta_date IS NOT NULL AND purchase_orders.eta_date < (CURRENT_DATE - '21 days'::interval) AND COALESCE(purchase_orders.qty_received, 0) < purchase_orders.qty_ordered THEN 1
                    ELSE 0
                END AS is_overdue,
            purchase_orders.eta_date - purchase_orders.issue_date AS eta_lead_days
           FROM purchase_orders
        )
 SELECT supplier_id,
    count(*) AS po_count,
    sum(
        CASE
            WHEN backlog_units > 0 THEN 1
            ELSE 0
        END) AS open_po_count,
    sum(is_overdue) AS overdue_po_count,
    round(avg(is_overdue), 4) AS overdue_rate,
    sum(qty_ordered) AS total_ordered_units,
    sum(qty_received) AS total_received_units,
    sum(qty_in_transit) AS total_in_transit_units,
    round(LEAST(1::numeric, sum(qty_received + qty_in_transit)::numeric / NULLIF(sum(qty_ordered), 0)::numeric), 4) AS progress_rate,
    round(
        CASE
            WHEN sum(qty_ordered) = 0 THEN 0::numeric
            ELSE sum(qty_received)::numeric / sum(qty_ordered)::numeric
        END, 4) AS fill_rate,
    sum(backlog_units) AS backlog_units,
    round(avg(eta_lead_days), 2) AS avg_eta_lead_days,
    round(100::numeric * (0.60 * LEAST(1::numeric, sum(qty_received + qty_in_transit)::numeric / NULLIF(sum(qty_ordered), 0)::numeric) + 0.20 *
        CASE
            WHEN sum(qty_ordered) = 0 THEN 0::numeric
            ELSE sum(qty_received)::numeric / sum(qty_ordered)::numeric
        END + 0.20 * (1::numeric - avg(is_overdue))), 2) AS reliability_score
   FROM base
  GROUP BY supplier_id
  ORDER BY (round(100::numeric * (0.60 * LEAST(1::numeric, sum(qty_received + qty_in_transit)::numeric / NULLIF(sum(qty_ordered), 0)::numeric) + 0.20 *
        CASE
            WHEN sum(qty_ordered) = 0 THEN 0::numeric
            ELSE sum(qty_received)::numeric / sum(qty_ordered)::numeric
        END + 0.20 * (1::numeric - avg(is_overdue))), 2)) DESC;