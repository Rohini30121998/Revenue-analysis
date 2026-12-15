
-- PROJECT: Retail Revenue Contribution Analysis
-- DATABASE: retail_revenue_analytics
-- TABLES: fact_sales, dim_product, dim_customer, dim_date,
--         dim_store, dim_payment

-- ==========================================================
-- SECTION A: BASIC REVENUE QUESTIONS
-- ==========================================================

-- Q1: What is the total revenue of the company?
SELECT SUM(revenue) AS total_revenue
FROM fact_sales;

-- Q2: How much revenue does each product generate?
SELECT p.product_name, SUM(f.revenue) AS product_revenue
FROM fact_sales f
JOIN dim_product p ON f.product_id = p.product_id
GROUP BY p.product_name
ORDER BY product_revenue DESC;

-- Q3: How much revenue does each category generate?
SELECT p.category, SUM(f.revenue) AS category_revenue
FROM fact_sales f
JOIN dim_product p ON f.product_id = p.product_id
GROUP BY p.category
ORDER BY category_revenue DESC;

-- Q4: How many products are there in each category?
SELECT category, COUNT(*) AS product_count
FROM dim_product
GROUP BY category
ORDER BY product_count DESC;


-- ==========================================================
-- SECTION B: PERCENTAGE CONTRIBUTION
-- ==========================================================

-- Q5: What percentage of total revenue does each product contribute?
SELECT p.product_name,
       SUM(f.revenue) AS product_revenue,
       ROUND(SUM(f.revenue) * 100.0 / (SELECT SUM(revenue) FROM fact_sales), 2) AS contribution_pct
FROM fact_sales f
JOIN dim_product p ON f.product_id = p.product_id
GROUP BY p.product_name
ORDER BY contribution_pct DESC;

-- Q6: What percentage of total revenue does each category contribute?
SELECT p.category,
       SUM(f.revenue) AS category_revenue,
       ROUND(SUM(f.revenue) * 100.0 / (SELECT SUM(revenue) FROM fact_sales), 2) AS contribution_pct
FROM fact_sales f
JOIN dim_product p ON f.product_id = p.product_id
GROUP BY p.category
ORDER BY contribution_pct DESC;

-- Q7: Within each category, what share does each product contribute?
WITH product_rev AS (
    SELECT p.category, p.product_name, SUM(f.revenue) AS revenue
    FROM fact_sales f
    JOIN dim_product p ON f.product_id = p.product_id
    GROUP BY p.category, p.product_name
)
SELECT category, product_name, revenue,
       ROUND(revenue * 100.0 / SUM(revenue) OVER (PARTITION BY category), 2) AS category_share_pct
FROM product_rev
ORDER BY category, revenue DESC;


-- ==========================================================
-- SECTION C: RANKING
-- ==========================================================

-- Q8: Which are the top 10 products by revenue?
SELECT p.product_name, SUM(f.revenue) AS product_revenue
FROM fact_sales f
JOIN dim_product p ON f.product_id = p.product_id
GROUP BY p.product_name
ORDER BY product_revenue DESC
LIMIT 10;

-- Q9: What is the overall revenue rank of each product?
WITH product_rev AS (
    SELECT p.product_name, p.category, SUM(f.revenue) AS revenue
    FROM fact_sales f
    JOIN dim_product p ON f.product_id = p.product_id
    GROUP BY p.product_name, p.category
)
SELECT product_name, category, revenue,
       RANK() OVER (ORDER BY revenue DESC) AS overall_rank
FROM product_rev
ORDER BY overall_rank;

-- Q10: What is the rank of each product within its category?
WITH product_rev AS (
    SELECT p.product_name, p.category, SUM(f.revenue) AS revenue
    FROM fact_sales f
    JOIN dim_product p ON f.product_id = p.product_id
    GROUP BY p.product_name, p.category
)
SELECT category, product_name, revenue,
       RANK() OVER (PARTITION BY category ORDER BY revenue DESC) AS category_rank
FROM product_rev
ORDER BY category, category_rank;

-- Q11: RANK() vs DENSE_RANK()
WITH product_rev AS (
    SELECT p.product_name, SUM(f.revenue) AS revenue
    FROM fact_sales f
    JOIN dim_product p ON f.product_id = p.product_id
    GROUP BY p.product_name
)
SELECT product_name, revenue,
       RANK() OVER (ORDER BY revenue DESC) AS rank_no,
       DENSE_RANK() OVER (ORDER BY revenue DESC) AS dense_rank_no
FROM product_rev
ORDER BY revenue DESC;

-- Q12: Top-selling and lowest-selling product in each category
WITH product_rev AS (
    SELECT p.product_name, p.category, SUM(f.revenue) AS revenue
    FROM fact_sales f
    JOIN dim_product p ON f.product_id = p.product_id
    GROUP BY p.product_name, p.category
),
ranked AS (
    SELECT category, product_name, revenue,
           RANK() OVER (PARTITION BY category ORDER BY revenue DESC) AS top_rank,
           RANK() OVER (PARTITION BY category ORDER BY revenue ASC) AS bottom_rank
    FROM product_rev
)
SELECT category, product_name, revenue,
       CASE WHEN top_rank = 1 THEN 'Top' ELSE 'Lowest' END AS position
FROM ranked
WHERE top_rank = 1 OR bottom_rank = 1
ORDER BY category, revenue DESC;


-- ==========================================================
-- SECTION D: CUMULATIVE (PARETO) ANALYSIS
-- ==========================================================

-- Q13: Cumulative revenue contribution (highest to lowest)
WITH product_rev AS (
    SELECT p.product_id, p.product_name, SUM(f.revenue) AS revenue
    FROM fact_sales f
    JOIN dim_product p ON f.product_id = p.product_id
    GROUP BY p.product_id, p.product_name
),
pct AS (
    SELECT product_id, product_name, revenue,
           revenue * 100.0 / SUM(revenue) OVER () AS contribution_pct
    FROM product_rev
)
SELECT product_name,
       revenue,
       ROUND(contribution_pct, 2) AS contribution_pct,
       ROUND(SUM(contribution_pct) OVER (
             ORDER BY revenue DESC, product_id
             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 2) AS cumulative_pct
FROM pct
ORDER BY revenue DESC, product_id;

-- Q14: How many products contribute 80% of total revenue?
WITH product_rev AS (
    SELECT p.product_id, SUM(f.revenue) AS revenue
    FROM fact_sales f
    JOIN dim_product p ON f.product_id = p.product_id
    GROUP BY p.product_id
),
pct AS (
    SELECT product_id, revenue,
           revenue * 100.0 / SUM(revenue) OVER () AS contribution_pct
    FROM product_rev
),
cum AS (
    SELECT product_id, contribution_pct,
           SUM(contribution_pct) OVER (
               ORDER BY revenue DESC, product_id
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cumulative_pct
    FROM pct
)
SELECT COUNT(*) AS products_for_80pct
FROM cum
WHERE cumulative_pct - contribution_pct < 80;

-- Q15: What percentage of products generate 80% of revenue?
WITH product_rev AS (
    SELECT p.product_id, SUM(f.revenue) AS revenue
    FROM fact_sales f
    JOIN dim_product p ON f.product_id = p.product_id
    GROUP BY p.product_id
),
pct AS (
    SELECT product_id, revenue,
           revenue * 100.0 / SUM(revenue) OVER () AS contribution_pct
    FROM product_rev
),
cum AS (
    SELECT product_id, contribution_pct,
           SUM(contribution_pct) OVER (
               ORDER BY revenue DESC, product_id
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cumulative_pct
    FROM pct
)
SELECT COUNT(*) FILTER (WHERE cumulative_pct - contribution_pct < 80) AS top_products,
       COUNT(*) AS total_products,
       ROUND(COUNT(*) FILTER (WHERE cumulative_pct - contribution_pct < 80) * 100.0 / COUNT(*), 2) AS pct_of_products
FROM cum;


-- ==========================================================
-- SECTION E: TIER CLASSIFICATION
-- ==========================================================

-- VIEW: product_tier_view (run this FIRST, before Q16 to Q21)
-- Tier rule: Top = up to 80% cumulative, Mid = 80% to 95%, Bottom = above 95%
CREATE OR REPLACE VIEW product_tier_view AS
WITH product_rev AS (
    SELECT p.product_id, p.product_name, p.category,
           SUM(f.revenue) AS revenue
    FROM fact_sales f
    JOIN dim_product p ON f.product_id = p.product_id
    GROUP BY p.product_id, p.product_name, p.category
),
pct AS (
    SELECT *, revenue * 100.0 / SUM(revenue) OVER () AS contribution_pct
    FROM product_rev
),
cum AS (
    SELECT *,
           SUM(contribution_pct) OVER (
               ORDER BY revenue DESC, product_id
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
           ) AS cumulative_pct,
           RANK() OVER (ORDER BY revenue DESC) AS overall_rank,
           RANK() OVER (PARTITION BY category ORDER BY revenue DESC) AS category_rank
    FROM pct
)
SELECT *,
       CASE
           WHEN cumulative_pct - contribution_pct < 80 THEN 'Top Tier'
           WHEN cumulative_pct - contribution_pct < 95 THEN 'Mid Tier'
           ELSE 'Bottom Tier'
       END AS tier
FROM cum;

-- Q16: Which products are Top tier (need investment)?
SELECT overall_rank, product_name, category,
       ROUND(revenue, 2) AS revenue,
       ROUND(contribution_pct, 2) AS contribution_pct,
       ROUND(cumulative_pct, 2) AS cumulative_pct
FROM product_tier_view
WHERE tier = 'Top Tier'
ORDER BY overall_rank;

-- Q17: Which products are Mid tier (growth potential)?
SELECT overall_rank, product_name, category,
       ROUND(revenue, 2) AS revenue,
       ROUND(contribution_pct, 2) AS contribution_pct,
       ROUND(cumulative_pct, 2) AS cumulative_pct
FROM product_tier_view
WHERE tier = 'Mid Tier'
ORDER BY overall_rank;

-- Q18: Which products are Bottom tier (discontinuation candidates)?
SELECT overall_rank, product_name, category,
       ROUND(revenue, 2) AS revenue,
       ROUND(contribution_pct, 2) AS contribution_pct,
       ROUND(cumulative_pct, 2) AS cumulative_pct
FROM product_tier_view
WHERE tier = 'Bottom Tier'
ORDER BY overall_rank;

-- Q19: How much revenue does each tier contribute?
SELECT tier,
       ROUND(SUM(revenue), 2) AS tier_revenue,
       ROUND(SUM(contribution_pct), 2) AS tier_revenue_pct
FROM product_tier_view
GROUP BY tier
ORDER BY MIN(overall_rank);

-- Q20: How many products fall in each tier?
SELECT tier, COUNT(*) AS product_count
FROM product_tier_view
GROUP BY tier
ORDER BY MIN(overall_rank);

-- Q21: Which categories have the most Top-tier and Bottom-tier products?
SELECT category,
       COUNT(*) FILTER (WHERE tier = 'Top Tier') AS top_tier_products,
       COUNT(*) FILTER (WHERE tier = 'Mid Tier') AS mid_tier_products,
       COUNT(*) FILTER (WHERE tier = 'Bottom Tier') AS bottom_tier_products
FROM product_tier_view
GROUP BY category
ORDER BY top_tier_products DESC;


-- ==========================================================
-- SECTION F: EXTRA INSIGHTS (USING DIMENSION TABLES)
-- ==========================================================

-- Q22: How does revenue change month-wise?
SELECT d.month,
       ROUND(SUM(f.revenue), 2) AS monthly_revenue
FROM fact_sales f
JOIN dim_date d ON f.date_id = d.date_id
GROUP BY d.month
ORDER BY d.month;

-- Q23a: Which store generates the most revenue?
SELECT s.store_name, s.city,
       ROUND(SUM(f.revenue), 2) AS store_revenue
FROM fact_sales f
JOIN dim_store s ON f.store_id = s.store_id
GROUP BY s.store_name, s.city
ORDER BY store_revenue DESC;

-- Q23b: Which city generates the most revenue?
SELECT s.city,
       ROUND(SUM(f.revenue), 2) AS city_revenue
FROM fact_sales f
JOIN dim_store s ON f.store_id = s.store_id
GROUP BY s.city
ORDER BY city_revenue DESC;

-- Q24: Which payment mode is used most?
SELECT pay.payment_mode,
       COUNT(*) AS no_of_sales,
       ROUND(SUM(f.revenue), 2) AS payment_revenue,
       ROUND(SUM(f.revenue) * 100.0 / SUM(SUM(f.revenue)) OVER (), 2) AS revenue_pct
FROM fact_sales f
JOIN dim_payment pay ON f.payment_id = pay.payment_id
GROUP BY pay.payment_mode
ORDER BY payment_revenue DESC;

-- Q25: Which customer age group buys the most?
SELECT c.age_group,
       COUNT(*) AS no_of_sales,
       ROUND(SUM(f.revenue), 2) AS age_group_revenue
FROM fact_sales f
JOIN dim_customer c ON f.customer_id = c.customer_id
GROUP BY c.age_group
ORDER BY age_group_revenue DESC;

-- Q26: Which brand generates the most revenue?
SELECT p.brand,
       ROUND(SUM(f.revenue), 2) AS brand_revenue,
       ROUND(SUM(f.revenue) * 100.0 / SUM(SUM(f.revenue)) OVER (), 2) AS revenue_pct
FROM fact_sales f
JOIN dim_product p ON f.product_id = p.product_id
GROUP BY p.brand
ORDER BY brand_revenue DESC;

-- ==========================================================
-- SECTION G: KPI QUERIES
-- ==========================================================

-- KPIs: Total Revenue, Total Quantity, Avg Sale Value
SELECT ROUND(SUM(revenue), 2) AS total_revenue,
       SUM(quantity) AS total_quantity,
       ROUND(SUM(revenue) / COUNT(*), 2) AS avg_sale_value
FROM fact_sales;

-- KPI: Top Category
SELECT p.category,
       ROUND(SUM(f.revenue), 2) AS category_revenue,
       ROUND(SUM(f.revenue) * 100.0 / (SELECT SUM(revenue) FROM fact_sales), 2) AS contribution_pct
FROM fact_sales f
JOIN dim_product p ON f.product_id = p.product_id
GROUP BY p.category
ORDER BY category_revenue DESC
LIMIT 1;

-- KPI: Top Product (with share %)
SELECT product_name, category,
       ROUND(revenue, 2) AS revenue,
       ROUND(contribution_pct, 2) AS contribution_pct
FROM product_tier_view
ORDER BY overall_rank
LIMIT 1;

-- KPI: Top 10 Share %
WITH product_rev AS (
    SELECT product_id, SUM(revenue) AS revenue
    FROM fact_sales
    GROUP BY product_id
),
top10 AS (
    SELECT revenue FROM product_rev
    ORDER BY revenue DESC
    LIMIT 10
)
SELECT ROUND(SUM(revenue) * 100.0 / (SELECT SUM(revenue) FROM fact_sales), 2) AS top10_share_pct
FROM top10;


-- KPIs: Top Tier Products, Bottom Tier Products,
--       Top Tier Revenue %, Bottom Tier Revenue %
SELECT COUNT(*) FILTER (WHERE tier = 'Top Tier') AS top_tier_products,
       COUNT(*) FILTER (WHERE tier = 'Bottom Tier') AS bottom_tier_products,
       ROUND(SUM(revenue) FILTER (WHERE tier = 'Top Tier') * 100.0 / SUM(revenue), 2) AS top_tier_revenue_pct,
       ROUND(SUM(revenue) FILTER (WHERE tier = 'Bottom Tier') * 100.0 / SUM(revenue), 2) AS bottom_tier_revenue_pct
FROM product_tier_view;