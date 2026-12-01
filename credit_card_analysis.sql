-- =====================================================================
-- Mitron Bank · Credit Card Launch Analysis (PostgreSQL 16)
-- Run from the repository folder:  psql -d mitron -f credit_card_analysis.sql
--
-- Sections
--   0. Setup: tables and data load
--   1. Data quality checks
--   2. Demographic classification
--   3. Key metric: average income utilization %
--   4. Spending insights
--   5. Key customer segments
--
-- Who wrote what (each query is tagged):
--   [Mine]               written by me
--   [Mine, edited by AI] my query, tidied or extended by AI (e.g. a % column added)
--   [AI-assisted]        written with AI
-- =====================================================================


-- =====================================================================
-- 0. SETUP   [AI-assisted]
-- =====================================================================

DROP VIEW  IF EXISTS customer_utilization;
DROP VIEW  IF EXISTS customer_profile;
DROP TABLE IF EXISTS fact_spends;
DROP TABLE IF EXISTS dim_customers;

CREATE TABLE dim_customers (
    customer_id    VARCHAR(12) PRIMARY KEY,
    age_group      VARCHAR(10),
    city           VARCHAR(30),
    occupation     VARCHAR(40),
    gender         VARCHAR(10),
    marital_status VARCHAR(10),   -- "marital status" in the CSV header
    avg_income     INT            -- monthly income, INR
);

CREATE TABLE fact_spends (
    customer_id  VARCHAR(12) REFERENCES dim_customers (customer_id),
    month        VARCHAR(12),
    category     VARCHAR(30),
    payment_type VARCHAR(20),
    spend        INT              -- INR, per customer × month × category × payment type
);

-- I imported the two CSVs with a database tool's import wizard. AI wrote this setup so anyone
-- can re-run the whole script with psql. In DBeaver or pgAdmin, use the import wizard instead.
\copy dim_customers FROM 'dim_customers.csv' CSV HEADER
\copy fact_spends   FROM 'fact_spends.csv'   CSV HEADER


-- =====================================================================
-- 1. DATA QUALITY CHECKS
-- =====================================================================

-- Row counts: 4,000 customers and 864,000 spend rows   [AI-assisted]
SELECT (SELECT COUNT(*) FROM dim_customers)                AS customers,
       (SELECT COUNT(*) FROM fact_spends)                  AS spend_rows,
       (SELECT COUNT(DISTINCT customer_id) FROM fact_spends) AS customers_with_spend;

-- Grain: every customer should have 6 months × 9 categories × 4 payment types = 216 rows   [AI-assisted]
SELECT customer_id, COUNT(*) AS rows_per_customer
FROM fact_spends
GROUP BY customer_id
HAVING COUNT(*) <> 216;            -- expected: no rows

-- Duplicates on the grain   [AI-assisted]
SELECT customer_id, month, category, payment_type, COUNT(*)
FROM fact_spends
GROUP BY 1, 2, 3, 4
HAVING COUNT(*) > 1;               -- expected: no rows

-- Value ranges   [AI-assisted]
SELECT MIN(spend) AS min_spend, MAX(spend) AS max_spend,
       SUM(CASE WHEN spend <= 0 THEN 1 ELSE 0 END) AS zero_or_negative
FROM fact_spends;

SELECT MIN(avg_income) AS min_income, MAX(avg_income) AS max_income,
       ROUND(AVG(avg_income)) AS mean_income
FROM dim_customers;

-- Discrepancy: customers who spent more than their monthly income in a single month   [AI-assisted]
SELECT f.customer_id, f.month, SUM(f.spend) AS month_spend, c.avg_income
FROM fact_spends f
JOIN dim_customers c ON c.customer_id = f.customer_id
GROUP BY f.customer_id, f.month, c.avg_income
HAVING SUM(f.spend) > c.avg_income
ORDER BY SUM(f.spend) - c.avg_income DESC;   -- 48 customers, all in September


-- =====================================================================
-- 2. DEMOGRAPHIC CLASSIFICATION
-- =====================================================================

-- Gender   [Mine]
SELECT gender,
       COUNT(*) AS count_gender
FROM dim_customers
GROUP BY gender
ORDER BY count_gender DESC;

-- Age group, with a label for each band   [Mine, edited by AI]
SELECT age_group,
       CASE
           WHEN age_group = '21-24' THEN 'Very Young'
           WHEN age_group = '25-34' THEN 'Young'
           WHEN age_group = '35-45' THEN 'Middle Age'
           WHEN age_group = '45+'   THEN 'High Age'
       END AS age_category,
       COUNT(*) AS count_age
FROM dim_customers
GROUP BY age_group, age_category
ORDER BY count_age DESC;

-- Marital status   [AI-assisted]
SELECT marital_status,
       COUNT(*) AS count_marital_status
FROM dim_customers
GROUP BY marital_status
ORDER BY count_marital_status DESC;

-- Occupation   [Mine]
SELECT occupation,
       COUNT(*) AS count_occupation
FROM dim_customers
GROUP BY occupation
ORDER BY count_occupation DESC;

-- City   [Mine]
SELECT city,
       COUNT(*) AS count_city
FROM dim_customers
GROUP BY city
ORDER BY count_city DESC;

SELECT COUNT(DISTINCT city) AS number_of_cities
FROM dim_customers;

-- Reusable customer profile: age category and income range on every customer   [Mine, edited by AI]
CREATE VIEW customer_profile AS
SELECT *,
       CASE
           WHEN age_group = '21-24' THEN 'Very Young'
           WHEN age_group = '25-34' THEN 'Young'
           WHEN age_group = '35-45' THEN 'Middle Age'
           WHEN age_group = '45+'   THEN 'High Age'
       END AS age_category,
       CASE
           WHEN avg_income < 30000 THEN 'Very Low'
           WHEN avg_income < 50000 THEN 'Low'
           WHEN avg_income < 70000 THEN 'Medium'
           WHEN avg_income < 80000 THEN 'High'
           ELSE 'Very High'
       END AS income_range
FROM dim_customers;

-- Customers by income range   [Mine, edited by AI]
SELECT income_range,
       COUNT(*) AS count_by_income_range
FROM customer_profile
GROUP BY income_range
ORDER BY count_by_income_range DESC;

-- Average income by occupation: income is driven mostly by occupation   [AI-assisted]
SELECT occupation,
       COUNT(*)               AS customers,
       ROUND(AVG(avg_income)) AS avg_monthly_income
FROM dim_customers
GROUP BY occupation
ORDER BY avg_monthly_income DESC;


-- =====================================================================
-- 3. KEY METRIC: AVERAGE INCOME UTILIZATION %   [AI-assisted]
--    = average monthly spend / average monthly income
-- =====================================================================
-- Each fact row is ONE customer × month × category × payment type,
-- so AVG(spend) would average 216 small slices per customer.
-- The correct monthly spend is SUM(spend) / 6 months.

CREATE VIEW customer_utilization AS
WITH spend_per_customer AS (
    SELECT customer_id,
           SUM(spend) AS total_spend
    FROM fact_spends
    GROUP BY customer_id
)
SELECT p.*,
       s.total_spend,
       ROUND(s.total_spend / 6.0)                         AS avg_monthly_spend,
       ROUND(s.total_spend / 6.0 / p.avg_income * 100, 2) AS income_utilization_pct
FROM customer_profile p
JOIN spend_per_customer s ON s.customer_id = p.customer_id;

-- Export the per-customer results for the Power BI report (psql command).
-- Power BI reads this file, so the key metric is calculated once, here in SQL.
\copy (SELECT * FROM customer_utilization ORDER BY customer_id) TO 'customer_utilization.csv' CSV HEADER

-- Overall: 42.95% on average (range 14.3% to 77.4%)   [AI-assisted]
SELECT ROUND(AVG(income_utilization_pct), 2) AS avg_utilization_pct,
       MIN(income_utilization_pct)           AS min_pct,
       MAX(income_utilization_pct)           AS max_pct
FROM customer_utilization;

-- By occupation   [AI-assisted]
SELECT occupation, COUNT(*) AS customers,
       ROUND(AVG(avg_income))                AS avg_income,
       ROUND(AVG(avg_monthly_spend))         AS avg_monthly_spend,
       ROUND(AVG(income_utilization_pct), 1) AS utilization_pct
FROM customer_utilization
GROUP BY occupation
ORDER BY utilization_pct DESC;

-- By city   [AI-assisted]
SELECT city, COUNT(*) AS customers,
       ROUND(AVG(avg_income))                AS avg_income,
       ROUND(AVG(avg_monthly_spend))         AS avg_monthly_spend,
       ROUND(AVG(income_utilization_pct), 1) AS utilization_pct
FROM customer_utilization
GROUP BY city
ORDER BY utilization_pct DESC;

-- By age group   [AI-assisted]
SELECT age_group, COUNT(*) AS customers,
       ROUND(AVG(avg_income))                AS avg_income,
       ROUND(AVG(avg_monthly_spend))         AS avg_monthly_spend,
       ROUND(AVG(income_utilization_pct), 1) AS utilization_pct
FROM customer_utilization
GROUP BY age_group
ORDER BY utilization_pct DESC;

-- By gender and marital status   [AI-assisted]
SELECT gender, marital_status, COUNT(*) AS customers,
       ROUND(AVG(income_utilization_pct), 1) AS utilization_pct
FROM customer_utilization
GROUP BY gender, marital_status
ORDER BY utilization_pct DESC;


-- =====================================================================
-- 4. SPENDING INSIGHTS
-- =====================================================================

-- Where the money goes: total and share by category   [Mine, edited by AI]
SELECT category,
       SUM(spend) AS total_spend,
       ROUND(100.0 * SUM(spend) / SUM(SUM(spend)) OVER (), 1) AS pct
FROM fact_spends
GROUP BY category
ORDER BY total_spend DESC;

-- How people pay   [Mine, edited by AI]
SELECT payment_type,
       SUM(spend) AS total_spend,
       ROUND(100.0 * SUM(spend) / SUM(SUM(spend)) OVER (), 1) AS pct
FROM fact_spends
GROUP BY payment_type
ORDER BY total_spend DESC;

-- Monthly trend, in calendar order   [Mine, edited by AI]
SELECT month,
       SUM(spend) AS total_spend,
       ROUND(100.0 * SUM(spend) / SUM(SUM(spend)) OVER (), 1) AS pct
FROM fact_spends
GROUP BY month
ORDER BY ARRAY_POSITION(ARRAY['May','June','July','August','September','October'], month::TEXT);

-- Total spend by gender   [Mine]
SELECT d.gender,
       SUM(f.spend) AS total_spend
FROM fact_spends f
JOIN dim_customers d ON d.customer_id = f.customer_id
GROUP BY d.gender
ORDER BY total_spend DESC;

-- Total spend by city   [Mine]
SELECT d.city,
       SUM(f.spend) AS total_spend
FROM fact_spends f
JOIN dim_customers d ON d.customer_id = f.customer_id
GROUP BY d.city
ORDER BY total_spend DESC;

-- Total spend by occupation   [Mine]
SELECT d.occupation,
       SUM(f.spend) AS total_spend
FROM fact_spends f
JOIN dim_customers d ON d.customer_id = f.customer_id
GROUP BY d.occupation
ORDER BY total_spend DESC;

-- Top 3 categories per age group and per gender   [AI-assisted]
WITH by_group AS (
    SELECT 'age_group' AS attribute, d.age_group AS value, f.category, SUM(f.spend) AS total_spend
    FROM fact_spends f
    JOIN dim_customers d ON d.customer_id = f.customer_id
    GROUP BY d.age_group, f.category
    UNION ALL
    SELECT 'gender', d.gender, f.category, SUM(f.spend)
    FROM fact_spends f
    JOIN dim_customers d ON d.customer_id = f.customer_id
    GROUP BY d.gender, f.category
), ranked AS (
    SELECT *,
           RANK() OVER (PARTITION BY attribute, value ORDER BY total_spend DESC) AS rk
    FROM by_group
)
SELECT attribute, value,
       STRING_AGG(category, ', ' ORDER BY rk) AS top_3_categories
FROM ranked
WHERE rk <= 3
GROUP BY attribute, value
ORDER BY attribute, value;

-- Credit card share of spend by category   [AI-assisted]
SELECT category,
       ROUND(100.0 * SUM(spend) FILTER (WHERE payment_type = 'Credit Card') / SUM(spend), 1) AS credit_card_pct
FROM fact_spends
GROUP BY category
ORDER BY credit_card_pct DESC;

-- Credit card share of spend by occupation   [AI-assisted]
SELECT d.occupation,
       ROUND(100.0 * SUM(f.spend) FILTER (WHERE f.payment_type = 'Credit Card') / SUM(f.spend), 1) AS credit_card_pct
FROM fact_spends f
JOIN dim_customers d ON d.customer_id = f.customer_id
GROUP BY d.occupation
ORDER BY credit_card_pct DESC;

-- Payment mix by age group   [AI-assisted]
SELECT d.age_group, f.payment_type,
       ROUND(100.0 * SUM(f.spend) / SUM(SUM(f.spend)) OVER (PARTITION BY d.age_group), 1) AS pct
FROM fact_spends f
JOIN dim_customers d ON d.customer_id = f.customer_id
GROUP BY d.age_group, f.payment_type
ORDER BY d.age_group, pct DESC;


-- =====================================================================
-- 5. KEY CUSTOMER SEGMENTS
-- =====================================================================

-- Age × occupation cells with at least 100 customers, ranked by utilization   [AI-assisted]
SELECT age_group, occupation,
       COUNT(*)                              AS customers,
       ROUND(AVG(income_utilization_pct), 1) AS utilization_pct,
       ROUND(AVG(avg_monthly_spend))         AS avg_monthly_spend,
       ROUND(100.0 * SUM(total_spend) / (SELECT SUM(total_spend) FROM customer_utilization), 1) AS pct_of_total_spend
FROM customer_utilization
GROUP BY age_group, occupation
HAVING COUNT(*) >= 100
ORDER BY utilization_pct DESC;

-- Core target segment: salaried IT employees aged 25–45   [AI-assisted]
SELECT CASE WHEN age_group IN ('25-34', '35-45') AND occupation = 'Salaried IT Employees'
            THEN 'Core: IT salaried, 25-45' ELSE 'Everyone else' END AS segment,
       COUNT(*)                                                            AS customers,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)                 AS pct_customers,
       ROUND(100.0 * SUM(total_spend) / SUM(SUM(total_spend)) OVER (), 1) AS pct_spend,
       ROUND(AVG(avg_income))                                              AS avg_income,
       ROUND(AVG(income_utilization_pct), 1)                               AS utilization_pct
FROM customer_utilization
GROUP BY 1;

-- Income classes across the whole base (NTILE splits customers into thirds)   [AI-assisted]
WITH income_position AS (
    SELECT customer_id, avg_income, income_utilization_pct,
           NTILE(3) OVER (ORDER BY avg_income DESC) AS income_tier
    FROM customer_utilization
)
SELECT CASE income_tier WHEN 1 THEN 'Upper Class'
                        WHEN 2 THEN 'Middle Class'
                        ELSE        'Low Class' END AS income_class,
       COUNT(*)                              AS customers,
       ROUND(AVG(avg_income))                AS avg_income,
       ROUND(AVG(income_utilization_pct), 1) AS utilization_pct
FROM income_position
GROUP BY income_tier
ORDER BY income_tier;

-- Highest, second-highest and lowest income per city   [AI-assisted]
SELECT DISTINCT city,
       FIRST_VALUE(avg_income)  OVER w AS highest_income,
       NTH_VALUE(avg_income, 2) OVER w AS second_highest_income,
       LAST_VALUE(avg_income)   OVER w AS lowest_income
FROM dim_customers
WINDOW w AS (PARTITION BY city ORDER BY avg_income DESC
             RANGE BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)
ORDER BY highest_income DESC;
