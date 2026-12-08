-- ============================================================================
-- PROJECT: Olist E-Commerce Customer Retention & Revenue Optimization
-- AUTHOR: Megha Diwakar
-- DATABASE: Google BigQuery (Standard SQL)
-- PURPOSE: Data validation, denormalized BI reporting view, and RFM customer 
--          segmentation to power a 2-page interactive Looker Studio dashboard.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- SECTION 1: DATA QUALITY & INTEGRITY VALIDATION
-- Objective: Audit primary keys, check for missing delivery timestamps, and 
--            confirm the active date range before building downstream views.
-- ----------------------------------------------------------------------------
SELECT 
    COUNT(*) AS total_orders,
    COUNT(DISTINCT order_id) AS unique_orders, -- Confirms order_id is a unique primary key
    COUNTIF(order_delivered_customer_date IS NULL) AS missing_delivery_dates,
    MIN(DATE(order_purchase_timestamp)) AS earliest_order,
    MAX(DATE(order_purchase_timestamp)) AS latest_order
FROM `ecommerce_dw.orders`;


-- ----------------------------------------------------------------------------
-- SECTION 2: MASTER SALES & DELIVERY SLA VIEW
-- Objective: Create an order-level analytical table for Looker Studio (Pages 1 & 2).
-- Why CTEs?: Aggregating order_items and reviews BEFORE joining to orders 
--            prevents fan-out (Cartesian duplication) and double-counting revenue.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW `ecommerce_dw.vw_sales_performance` AS

-- CTE 1: Roll up line-item prices and shipping fees to a single row per order
WITH order_financials AS (
    SELECT 
        order_id,
        COUNT(order_item_id) AS items_count,
        ROUND(SUM(price), 2) AS product_revenue,
        ROUND(SUM(freight_value), 2) AS shipping_cost,
        ROUND(SUM(price + freight_value), 2) AS total_order_value
    FROM `ecommerce_dw.orders_items`
    GROUP BY order_id
),

-- CTE 2: Deduplicate multiple review entries per order by averaging review scores
order_ratings AS (
    SELECT 
        order_id,
        ROUND(AVG(review_score), 1) AS avg_review_score
    FROM `ecommerce_dw.orders_review`
    GROUP BY order_id
)

-- Final SELECT: Combine order lifecycle, customer geography, financials, and SLA metrics
SELECT 
    o.order_id,
    c.customer_unique_id, -- Persistent ID across repeat purchases (unlike order-specific customer_id)
    c.customer_city,
    c.customer_state,
    DATE(o.order_purchase_timestamp) AS order_date,
    FORMAT_DATE('%Y-%m', DATE(o.order_purchase_timestamp)) AS order_year_month,
    f.items_count,
    f.product_revenue,
    f.shipping_cost,
    f.total_order_value,

    -- Fulfillment & SLA Metrics: Track actual transit time vs. promised delivery window
    DATE_DIFF(DATE(o.order_delivered_customer_date), DATE(o.order_purchase_timestamp), DAY) AS actual_delivery_days,
    DATE_DIFF(DATE(o.order_delivered_customer_date), DATE(o.order_estimated_delivery_date), DAY) AS delivery_delay_days,
    
    -- Classify orders into binary SLA buckets to measure impact on customer satisfaction
    CASE 
        WHEN DATE_DIFF(DATE(o.order_delivered_customer_date), DATE(o.order_estimated_delivery_date), DAY) > 0 THEN 'Late'
        ELSE 'On-Time'
    END AS delivery_status,
    r.avg_review_score

FROM `ecommerce_dw.orders` o
JOIN `ecommerce_dw.customers` c 
    ON o.customer_id = c.customer_id
JOIN order_financials f 
    ON o.order_id = f.order_id
LEFT JOIN order_ratings r -- LEFT JOIN preserves orders that did not receive a customer review
    ON o.order_id = r.order_id

-- Filter strictly for completed deliveries with valid timestamps to ensure accurate SLA calculations
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL;


-- ----------------------------------------------------------------------------
-- SECTION 3: RFM CUSTOMER RETENTION SEGMENTATION VIEW
-- Objective: Group unique buyers by Recency, Frequency, and Monetary value 
--            using quartile window functions (NTILE) to identify churn risks.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW `ecommerce_dw.vw_customer_rfm` AS

-- CTE 1: Calculate raw R, F, and M metrics per unique customer
-- Note: Reference date '2018-09-01' represents the dataset snapshot cutoff date
WITH customer_metrics AS (
    SELECT 
        customer_unique_id,
        MAX(customer_state) AS customer_state,
        DATE_DIFF(DATE '2018-09-01', MAX(order_date), DAY) AS recency_days,
        COUNT(DISTINCT order_id) AS frequency,
        ROUND(SUM(product_revenue), 2) AS monetary_value
    FROM `ecommerce_dw.vw_sales_performance`
    GROUP BY customer_unique_id
),

-- CTE 2: Score customers from 1 (lowest) to 4 (highest) across each RFM dimension
rfm_scores AS (
    SELECT 
        *,
        NTILE(4) OVER (ORDER BY recency_days DESC) AS r_score, -- Fewer days since last order = higher score (4)
        NTILE(4) OVER (ORDER BY frequency ASC) AS f_score,     -- More orders placed = higher score (4)
        NTILE(4) OVER (ORDER BY monetary_value ASC) AS m_score -- Higher lifetime spend = higher score (4)
    FROM customer_metrics
)

-- Final SELECT: Assign business-friendly retention tiers for marketing action
SELECT 
    customer_unique_id,
    customer_state,
    recency_days,
    frequency,
    monetary_value,
    CASE 
        WHEN frequency > 1 AND m_score >= 3 THEN 'Repeat High-Value'
        WHEN frequency > 1 THEN 'Repeat Standard'
        WHEN r_score >= 3 AND m_score >= 3 THEN 'Recent High-Spenders (1x)'
        WHEN r_score <= 2 AND m_score >= 3 THEN 'At-Risk High-Spenders (1x)'
        ELSE 'One-Time Low/Mid Value'
    END AS customer_segment
FROM rfm_scores;