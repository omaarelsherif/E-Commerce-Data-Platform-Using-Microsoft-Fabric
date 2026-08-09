-- ==========================================================
-- Fabric Warehouse: wh_gold_ecommerce
-- ONE stored procedure that builds the entire Gold star schema
-- Source: wh_silver_ecommerce (cross-warehouse T-SQL)
-- Run this script ONCE to create the proc.
-- Then call dbo.sp_build_gold_ecommerce from a single
-- Pipeline "Stored Procedure" activity.
-- ==========================================================

CREATE OR ALTER PROCEDURE dbo.sp_build_gold_ecommerce
AS
BEGIN

    -- ------------------------------------------------------
    -- 1) dim_date
    -- ------------------------------------------------------
    IF OBJECT_ID('dbo.dim_date') IS NOT NULL DROP TABLE dbo.dim_date;
 
    ;WITH date_bounds AS (
        SELECT
            MIN(CAST(order_purchase_timestamp AS date)) AS min_dt,
            MAX(CAST(order_purchase_timestamp AS date)) AS max_dt
        FROM wh_silver_ecommerce.dbo.silver_orders
    ),
    digits AS (
        SELECT d FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS t(d)
    ),
    seq AS (
        SELECT (d1.d + d2.d*10 + d3.d*100 + d4.d*1000) AS n
        FROM digits d1
        CROSS JOIN digits d2
        CROSS JOIN digits d3
        CROSS JOIN digits d4
    )
    SELECT
        DATEADD(day, s.n, db.min_dt)                          AS full_date,
        CAST(FORMAT(DATEADD(day, s.n, db.min_dt), 'yyyyMMdd') AS INT) AS date_key,
        YEAR(DATEADD(day, s.n, db.min_dt))                     AS [year],
        DATEPART(quarter, DATEADD(day, s.n, db.min_dt))        AS [quarter],
        MONTH(DATEADD(day, s.n, db.min_dt))                    AS [month],
        CAST(DATENAME(month, DATEADD(day, s.n, db.min_dt)) AS VARCHAR(30)) AS month_name,
        DAY(DATEADD(day, s.n, db.min_dt))                      AS [day],
        DATEPART(weekday, DATEADD(day, s.n, db.min_dt))        AS day_of_week,
        CAST(DATENAME(weekday, DATEADD(day, s.n, db.min_dt)) AS VARCHAR(30)) AS day_name,
        DATEPART(week, DATEADD(day, s.n, db.min_dt))           AS week_of_year,
        CASE WHEN DATEPART(weekday, DATEADD(day, s.n, db.min_dt)) IN (1,7)
             THEN 1 ELSE 0 END                                 AS is_weekend
    INTO dbo.dim_date
    FROM seq s
    CROSS JOIN date_bounds db
    WHERE DATEADD(day, s.n, db.min_dt) <= db.max_dt;


    -- ------------------------------------------------------
    -- 2) dim_customer
    -- ------------------------------------------------------
    IF OBJECT_ID('dbo.dim_customer') IS NOT NULL DROP TABLE dbo.dim_customer;

    SELECT
        CAST(ROW_NUMBER() OVER (ORDER BY customer_id) AS BIGINT) AS customer_key,
        customer_id,
        customer_unique_id,
        customer_city,
        customer_state,
        customer_zip_code_prefix AS zip_code_prefix
    INTO dbo.dim_customer
    FROM (
        SELECT DISTINCT
            customer_id, customer_unique_id, customer_city,
            customer_state, customer_zip_code_prefix
        FROM wh_silver_ecommerce.dbo.silver_customers
    ) x;


    -- ------------------------------------------------------
    -- 3) dim_seller
    -- ------------------------------------------------------
    IF OBJECT_ID('dbo.dim_seller') IS NOT NULL DROP TABLE dbo.dim_seller;

    SELECT
        CAST(ROW_NUMBER() OVER (ORDER BY seller_id) AS BIGINT) AS seller_key,
        seller_id,
        seller_city,
        seller_state,
        seller_zip_code_prefix AS zip_code_prefix
    INTO dbo.dim_seller
    FROM (
        SELECT DISTINCT seller_id, seller_city, seller_state, seller_zip_code_prefix
        FROM wh_silver_ecommerce.dbo.silver_sellers
    ) x;


    -- ------------------------------------------------------
    -- 4) dim_product
    -- ------------------------------------------------------
    IF OBJECT_ID('dbo.dim_product') IS NOT NULL DROP TABLE dbo.dim_product;

    SELECT
        CAST(ROW_NUMBER() OVER (ORDER BY product_id) AS BIGINT) AS product_key,
        product_id,
        product_category_name,
        product_weight_g,
        product_length_cm,
        product_height_cm,
        product_width_cm
    INTO dbo.dim_product
    FROM (
        SELECT DISTINCT
            product_id, product_category_name,
            product_weight_g, product_length_cm, product_height_cm, product_width_cm
        FROM wh_silver_ecommerce.dbo.silver_products
    ) x;


    -- ------------------------------------------------------
    -- 5) dim_geolocation
    -- ------------------------------------------------------
    IF OBJECT_ID('dbo.dim_geolocation') IS NOT NULL DROP TABLE dbo.dim_geolocation;

    SELECT
        CAST(ROW_NUMBER() OVER (ORDER BY geolocation_zip_code_prefix) AS BIGINT) AS geo_key,
        geolocation_zip_code_prefix AS zip_code_prefix,
        geolocation_lat,
        geolocation_lng,
        geolocation_city AS city,
        geolocation_state AS state
    INTO dbo.dim_geolocation
    FROM wh_silver_ecommerce.dbo.silver_geolocation;


    -- ------------------------------------------------------
    -- 6) fact_order_items  (depends on dims above)
    -- ------------------------------------------------------
    IF OBJECT_ID('dbo.fact_order_items') IS NOT NULL DROP TABLE dbo.fact_order_items;

    SELECT
        oi.order_id,
        oi.order_item_id,
        dp.product_key,
        ds.seller_key,
        dc.customer_key,
        CAST(FORMAT(o.order_purchase_timestamp, 'yyyyMMdd') AS INT) AS date_key,
        oi.price,
        oi.freight_value
    INTO dbo.fact_order_items
    FROM wh_silver_ecommerce.dbo.silver_order_items oi
    LEFT JOIN wh_silver_ecommerce.dbo.silver_orders o
           ON oi.order_id = o.order_id
    LEFT JOIN dbo.dim_product  dp ON oi.product_id = dp.product_id
    LEFT JOIN dbo.dim_seller   ds ON oi.seller_id  = ds.seller_id
    LEFT JOIN dbo.dim_customer dc ON o.customer_id = dc.customer_id;


    -- ------------------------------------------------------
    -- 7) fact_order_payments
    -- ------------------------------------------------------
    IF OBJECT_ID('dbo.fact_order_payments') IS NOT NULL DROP TABLE dbo.fact_order_payments;

    SELECT
        p.order_id,
        p.payment_sequential,
        p.payment_type,
        p.payment_installments,
        p.payment_value,
        CAST(FORMAT(o.order_purchase_timestamp, 'yyyyMMdd') AS INT) AS date_key
    INTO dbo.fact_order_payments
    FROM wh_silver_ecommerce.dbo.silver_order_payments p
    LEFT JOIN wh_silver_ecommerce.dbo.silver_orders o
           ON p.order_id = o.order_id;


    -- ------------------------------------------------------
    -- 8) fact_reviews
    -- ------------------------------------------------------
    IF OBJECT_ID('dbo.fact_reviews') IS NOT NULL DROP TABLE dbo.fact_reviews;

    SELECT
        r.review_id,
        r.order_id,
        r.review_score,
        CAST(FORMAT(o.order_purchase_timestamp, 'yyyyMMdd') AS INT) AS date_key
    INTO dbo.fact_reviews
    FROM wh_silver_ecommerce.dbo.silver_order_reviews r
    LEFT JOIN wh_silver_ecommerce.dbo.silver_orders o
           ON r.order_id = o.order_id;

END
GO

-- ==========================================================
-- Execute the stored procedure
-- ==========================================================
EXEC dbo.sp_build_gold_ecommerce;

-- ==========================================================
-- Optional: validation, call separately after the build
-- ==========================================================
SELECT 'dim_date' AS tbl, COUNT(*) AS cnt FROM dbo.dim_date
UNION ALL SELECT 'dim_customer', COUNT(*) FROM dbo.dim_customer
UNION ALL SELECT 'dim_seller', COUNT(*) FROM dbo.dim_seller
UNION ALL SELECT 'dim_product', COUNT(*) FROM dbo.dim_product
UNION ALL SELECT 'dim_geolocation', COUNT(*) FROM dbo.dim_geolocation
UNION ALL SELECT 'fact_order_items', COUNT(*) FROM dbo.fact_order_items
UNION ALL SELECT 'fact_order_payments', COUNT(*) FROM dbo.fact_order_payments
UNION ALL SELECT 'fact_reviews', COUNT(*) FROM dbo.fact_reviews;