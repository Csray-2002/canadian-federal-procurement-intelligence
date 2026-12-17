
use ProcurementDB
/* ---------- 00. VALIDATION ---------- */
SELECT COUNT(*) AS contract_rows FROM dbo.contracts;

SELECT COUNT(*) AS record_rows   FROM dbo.records;

SELECT CAST(SUM(total_contract_value) AS BIGINT) AS total_value
FROM dbo.contracts;

-- Column types check: dates must be date/datetime, amounts float/decimal, flags bit
SELECT TABLE_NAME, COLUMN_NAME, DATA_TYPE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME IN ('contracts','records')
  AND COLUMN_NAME IN ('first_award_date','award_date','amendment_date','total_contract_value',
                      'record_amount','n_amendments','is_legacy_format','is_multi_dept')
ORDER BY TABLE_NAME, COLUMN_NAME;
GO

/* ---------- SETUP: views used by the queries ---------- */
CREATE OR ALTER VIEW dbo.v_contracts AS
SELECT *, YEAR(DATEADD(MONTH, 9, first_award_date)) AS fiscal_year
FROM dbo.contracts;
GO

CREATE OR ALTER VIEW dbo.v_contracts_pbi AS
SELECT c.*,
    CASE WHEN c.first_award_date IS NULL THEN N'(No award date)'
         ELSE N'FY' + CAST(YEAR(DATEADD(MONTH, -3, c.first_award_date)) AS NVARCHAR(4)) + N'-'
              + RIGHT(CAST(YEAR(DATEADD(MONTH, -3, c.first_award_date)) + 1 AS NVARCHAR(4)), 2)
              + CASE WHEN YEAR(DATEADD(MONTH, -3, c.first_award_date)) IN (2023, 2026) THEN N'*' ELSE N'' END
    END AS fiscal_year_label,
    CASE c.end_user_dept
        WHEN N'Department of National Defence' THEN N'National Defence'
        WHEN N'Canadian Coast Guard' THEN N'Coast Guard'
        WHEN N'Department of Public Works and Government Services' THEN N'PSPC'
        WHEN N'Canadian Space Agency' THEN N'Space Agency'
        WHEN N'Department of Fisheries and Oceans' THEN N'Fisheries & Oceans'
        ELSE N'Other departments'
    END AS dept_group,
    CASE c.procurement_category
        WHEN N'GD' THEN N'Goods' WHEN N'SRV' THEN N'Services'
        WHEN N'CNST' THEN N'Construction' WHEN N'SRVTGD' THEN N'Services related to goods'
        ELSE c.procurement_category
    END AS category_name,
    CASE WHEN c.procurement_method IS NULL THEN N'Not recorded'
         WHEN c.procurement_method LIKE N'Competitive%' THEN N'Competitive'
         WHEN c.procurement_method = N'Non-competitive' THEN N'Non-competitive'
         ELSE N'Advance award notice'
    END AS method_group,
    CASE WHEN c.total_contract_value = 0 THEN N'Zero value ($0)'
         WHEN c.total_contract_value >= 1000000000 THEN N'Mega (>= $1B)'
         ELSE N'Under $1B'
    END AS size_band,
    CASE WHEN c.n_amendments = 0 THEN N'0 amendments'
         WHEN c.n_amendments <= 2 THEN N'1-2 amendments'
         WHEN c.n_amendments <= 5 THEN N'3-5 amendments'
         ELSE N'6+ amendments'
    END AS amendment_band
FROM dbo.contracts c;
GO


-- Contracts where original -> latest value can be compared reliably:
-- standard format, an Original record with amount > 0, and no blank amounts in any record
CREATE OR ALTER VIEW dbo.v_value_change AS
WITH orig AS (
    SELECT reference_number, MAX(record_amount) AS original_value
    FROM dbo.records
    WHERE amendment_type = 'Original' AND is_legacy_format = 0 AND record_amount > 0
    GROUP BY reference_number
),
bad AS (
    SELECT DISTINCT reference_number FROM dbo.records WHERE record_amount IS NULL
)
SELECT c.reference_number, c.supplier_name, c.end_user_dept, c.procurement_category,
       c.procurement_method, c.n_amendments,
       o.original_value,
       c.total_contract_value                                            AS latest_value,
       c.total_contract_value - o.original_value                         AS value_change,
       100.0 * (c.total_contract_value - o.original_value) / o.original_value AS pct_change
FROM dbo.contracts c
JOIN orig o ON o.reference_number = c.reference_number
WHERE c.is_legacy_format = 0
  AND NOT EXISTS (SELECT 1 FROM bad b WHERE b.reference_number = c.reference_number);
GO

/* =====================================================================
   Q1. Portfolio size: contracts, suppliers, total, average, median
   ===================================================================== */
SELECT COUNT(*)                                   AS contracts,           -- 14842
       COUNT(DISTINCT supplier_name)              AS suppliers,           -- 6850
       CAST(SUM(total_contract_value) AS BIGINT)  AS total_value,         -- 66908592319
       CAST(AVG(total_contract_value) AS BIGINT)  AS avg_value            -- about 4508058
FROM dbo.contracts;

-- Median is far lower than the average (a few huge contracts). Zero-value contracts excluded.
SELECT DISTINCT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY total_contract_value) OVER () AS median_value
FROM dbo.contracts
WHERE total_contract_value > 0;                                           -- about 241482

/* =====================================================================
   Q2. Value by fiscal year, top departments per year, month-over-month
   ===================================================================== */
-- 2a. By fiscal year (expect FY2024 17.6B, FY2025 15.4B, FY2026 8.7B, FY2027 20.9B - partial years)
SELECT fiscal_year, COUNT(*) AS contracts,
       ROUND(SUM(total_contract_value) / 1e9, 2) AS value_billion
FROM dbo.v_contracts
GROUP BY fiscal_year
ORDER BY fiscal_year;

-- 2b. Top 5 departments in each fiscal year
WITH d AS (
    SELECT fiscal_year, end_user_dept, SUM(total_contract_value) AS v
    FROM dbo.v_contracts
    WHERE end_user_dept IS NOT NULL
    GROUP BY fiscal_year, end_user_dept
),
r AS (
    SELECT *, 
    DENSE_RANK() OVER (PARTITION BY fiscal_year ORDER BY v DESC) AS rnk 
    FROM d
)
SELECT fiscal_year, rnk, end_user_dept, ROUND(v / 1e9, 2) AS value_billion
FROM r WHERE rnk <= 5
ORDER BY fiscal_year, rnk;

-- 2c. Month-over-month change using LAG()
WITH m AS (
    SELECT DATEFROMPARTS(YEAR(first_award_date), MONTH(first_award_date), 1) AS month_start,
           SUM(total_contract_value) AS v
    FROM dbo.contracts
    WHERE first_award_date IS NOT NULL
    GROUP BY DATEFROMPARTS(YEAR(first_award_date), MONTH(first_award_date), 1)
)
SELECT month_start,
       ROUND(v / 1e6, 1) AS value_million,
       ROUND(100.0 * (v - LAG(v) OVER (ORDER BY month_start))
             / NULLIF(LAG(v) OVER (ORDER BY month_start), 0), 1) AS mom_pct
FROM m
ORDER BY month_start;

/* =====================================================================
   Q3. Value share by procurement category
   ===================================================================== */
-- expect GD 52.6%, SRV 42.0%, CNST 5.2%, SRVTGD 0.2%
SELECT procurement_category,
       COUNT(*) AS contracts,
       ROUND(SUM(total_contract_value) / 1e9, 2) AS value_billion,
       ROUND(100.0 * SUM(total_contract_value) / SUM(SUM(total_contract_value)) OVER (), 1) AS pct_of_value
FROM dbo.contracts
GROUP BY procurement_category
ORDER BY value_billion DESC;

/* =====================================================================
   Q4. Supplier dependency: Top 1 / Top 5 / Top 10 share
   ===================================================================== */
-- expect Top1 25.2%, Top5 39.1%, Top10 50.3%
WITH s AS (
    SELECT supplier_name, SUM(total_contract_value) AS v
    FROM dbo.contracts
    WHERE supplier_name IS NOT NULL
    GROUP BY supplier_name
),
r AS (
    SELECT v, ROW_NUMBER() OVER (ORDER BY v DESC) AS rnk, SUM(v) OVER () AS tot FROM s
)
SELECT ROUND(100.0 * SUM(CASE WHEN rnk <= 1  THEN v END) / MAX(tot), 1) AS top1_pct,
       ROUND(100.0 * SUM(CASE WHEN rnk <= 5  THEN v END) / MAX(tot), 1) AS top5_pct,
       ROUND(100.0 * SUM(CASE WHEN rnk <= 10 THEN v END) / MAX(tot), 1) AS top10_pct
FROM r;

/* =====================================================================
   Q5. Supplier Pareto (cumulative share)
   ===================================================================== */
WITH s AS (
    SELECT supplier_name, SUM(total_contract_value) AS v
    FROM dbo.contracts
    WHERE supplier_name IS NOT NULL
    GROUP BY supplier_name
),
r AS (
    SELECT supplier_name, v,
           ROW_NUMBER() OVER (ORDER BY v DESC) AS rnk,
           SUM(v) OVER (ORDER BY v DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cum_v,
           SUM(v) OVER () AS tot
    FROM s
)
SELECT TOP 50 rnk, supplier_name, ROUND(v / 1e6, 1) AS value_million,
       ROUND(100.0 * cum_v / tot, 1) AS cumulative_pct
FROM r
ORDER BY rnk;

-- How many suppliers make up 80% of value? (expect 89 of 6850)
WITH s AS (
    SELECT supplier_name, SUM(total_contract_value) AS v
    FROM dbo.contracts WHERE supplier_name IS NOT NULL GROUP BY supplier_name
),
r AS (
    SELECT ROW_NUMBER() OVER (ORDER BY v DESC) AS rnk,
           SUM(v) OVER (ORDER BY v DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cum_v,
           SUM(v) OVER () AS tot
    FROM s
)
SELECT MIN(rnk) AS suppliers_for_80pct FROM r WHERE cum_v >= 0.8 * tot;

/* =====================================================================
   Q6. HHI (0-10,000) by fiscal year and category. Goods (GD) and services (SRV) only.
   SRVTGD / CNST have too few contracts for a stable index. Partial years: FY2024, FY2027.
   ===================================================================== */
-- expect FY2025 GD 2845 / SRV 1403; FY2027 GD 6948 (one huge contract) / SRV 3028
WITH s AS (
    SELECT fiscal_year, procurement_category, supplier_name,
           SUM(total_contract_value) AS v
    FROM dbo.v_contracts
    WHERE procurement_category IN ('GD','SRV')
      AND total_contract_value > 0
      AND supplier_name IS NOT NULL
    GROUP BY fiscal_year, procurement_category, supplier_name
),
sh AS (
    SELECT *, 100.0 * v / SUM(v) OVER (PARTITION BY fiscal_year, procurement_category) AS share_pct
    FROM s
)
SELECT fiscal_year, procurement_category,
       COUNT(*) AS suppliers,
       ROUND(SUM(POWER(share_pct, 2)), 0) AS hhi
FROM sh
GROUP BY fiscal_year, procurement_category
ORDER BY fiscal_year, procurement_category;

/* =====================================================================
   Q7. Suppliers working across several categories (expect 512 suppliers in 2+)
   ===================================================================== */
SELECT TOP 20 supplier_name,
       COUNT(DISTINCT procurement_category) AS categories,
       COUNT(*) AS contracts,
       ROUND(SUM(total_contract_value) / 1e6, 1) AS value_million
FROM dbo.contracts
WHERE supplier_name IS NOT NULL
GROUP BY supplier_name
HAVING COUNT(DISTINCT procurement_category) >= 2
ORDER BY SUM(total_contract_value) DESC;

/* =====================================================================
   Q8. Amendment rate (standard-format contracts only; older-format rows are excluded)
   ===================================================================== */
-- 8a. By category (expect overall 32.7%; CNST 57.1%, GD 31.7%, SRV 32.8%)
SELECT procurement_category,
       COUNT(*) AS contracts,
       SUM(CASE WHEN n_amendments > 0 THEN 1 ELSE 0 END) AS amended,
       ROUND(100.0 * SUM(CASE WHEN n_amendments > 0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS amendment_rate_pct
FROM dbo.contracts
WHERE is_legacy_format = 0
GROUP BY procurement_category
ORDER BY amendment_rate_pct DESC;

-- 8b. By department (departments with at least 50 contracts)
SELECT end_user_dept,
       COUNT(*) AS contracts,
       ROUND(100.0 * SUM(CASE WHEN n_amendments > 0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS amendment_rate_pct,
       ROUND(AVG(CAST(n_amendments AS FLOAT)), 2) AS avg_amendments
FROM dbo.contracts
WHERE is_legacy_format = 0 AND end_user_dept IS NOT NULL
GROUP BY end_user_dept
HAVING COUNT(*) >= 50
ORDER BY amendment_rate_pct DESC;

/* =====================================================================
   Q9. Original value -> latest value (usable subset only)
   ===================================================================== */
-- 9a. Coverage: expect 7663 usable contracts, 1784 of them amended
SELECT COUNT(*) AS usable_contracts,
       SUM(CASE WHEN n_amendments > 0 THEN 1 ELSE 0 END) AS amended_contracts
FROM dbo.v_value_change;

-- 9b. Median % change for amended contracts (expect about 8.2). Use median, the mean is badly skewed.
SELECT DISTINCT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY pct_change) OVER () AS median_pct_change
FROM dbo.v_value_change
WHERE n_amendments > 0;

-- 9c. Largest increases in dollars
SELECT TOP 20 reference_number, supplier_name, end_user_dept, n_amendments,
       ROUND(original_value, 0) AS original_value, ROUND(latest_value, 0) AS latest_value,
       ROUND(value_change, 0) AS value_change, ROUND(pct_change, 1) AS pct_change
FROM dbo.v_value_change
WHERE n_amendments > 0
ORDER BY value_change DESC;

-- 9d. Amended contracts that grew 20% or more (expect 732)
SELECT COUNT(*) AS grew_20pct_or_more
FROM dbo.v_value_change
WHERE n_amendments > 0 AND pct_change >= 20;

/* =====================================================================
   Q10. Days from award to first amendment (96 contracts have an amendment dated
   BEFORE the award date; they are excluded and should be mentioned in your README)
   ===================================================================== */
WITH f AS (
    SELECT reference_number, MIN(award_date) AS award_date
    FROM dbo.records GROUP BY reference_number
),
a AS (
    SELECT reference_number, MIN(amendment_date) AS first_amendment
    FROM dbo.records
    WHERE amendment_type = 'Amendment' AND amendment_date IS NOT NULL
    GROUP BY reference_number
),
d AS (
    SELECT DATEDIFF(DAY, f.award_date, a.first_amendment) AS days_to_first_amendment
    FROM f JOIN a ON a.reference_number = f.reference_number
)
SELECT DISTINCT
       COUNT(*) OVER ()                                                          AS contracts,
       AVG(days_to_first_amendment * 1.0) OVER ()                                AS avg_days,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_to_first_amendment) OVER () AS median_days
FROM d
WHERE days_to_first_amendment >= 0;                                               -- median about 236 before the exclusion

/* =====================================================================
   Q11. Non-competitive share of value (contracts with a blank method are excluded here)
   ===================================================================== */
-- 11a. By category (expect overall 25.7%; GD 20.9%, SRV 33.8%, CNST 0.1%)
SELECT procurement_category,
       COUNT(*) AS classified_contracts,
       ROUND(100.0 * SUM(CASE WHEN procurement_method = 'Non-competitive' THEN total_contract_value END)
             / SUM(total_contract_value), 1) AS noncompetitive_value_pct
FROM dbo.contracts
WHERE procurement_method IS NOT NULL
GROUP BY procurement_category
ORDER BY noncompetitive_value_pct DESC;

-- 11b. By department (at least 50 classified contracts)
SELECT end_user_dept,
       COUNT(*) AS classified_contracts,
       ROUND(100.0 * SUM(CASE WHEN procurement_method = 'Non-competitive' THEN total_contract_value END)
             / NULLIF(SUM(total_contract_value), 0), 1) AS noncompetitive_value_pct
FROM dbo.contracts
WHERE procurement_method IS NOT NULL AND end_user_dept IS NOT NULL
GROUP BY end_user_dept
HAVING COUNT(*) >= 50
ORDER BY noncompetitive_value_pct DESC;

/* =====================================================================
   Q12. Non-competitive: top suppliers and stated reasons
   ===================================================================== */
-- 12a. Top suppliers by non-competitive value
SELECT TOP 15 supplier_name, COUNT(*) AS contracts,
       ROUND(SUM(total_contract_value) / 1e6, 1) AS noncompetitive_value_million
FROM dbo.contracts
WHERE procurement_method = 'Non-competitive' AND supplier_name IS NOT NULL
GROUP BY supplier_name
ORDER BY SUM(total_contract_value) DESC;

-- 12b. Reasons (expect Exclusive Rights 2630 of 3688; 914 blank)
SELECT ISNULL(limited_tender_reason, 'Not stated') AS reason,
       COUNT(*) AS contracts,
       ROUND(SUM(total_contract_value) / 1e9, 2) AS value_billion
FROM dbo.contracts
WHERE procurement_method = 'Non-competitive'
GROUP BY ISNULL(limited_tender_reason, 'Not stated')
ORDER BY contracts DESC;

/* =====================================================================
   Q13. Management review score (a prioritization aid, NOT fraud detection)
   Points: value in top 5% = 2 | 3+ amendments = 2 | grew 20%+ = 3 | non-competitive = 1
   Standard-format contracts only. Bands: 0-2 Routine, 3-5 Review, 6+ Priority.
   ===================================================================== */
WITH p AS (
    SELECT DISTINCT PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY total_contract_value) OVER () AS p95
    FROM dbo.contracts
),
f AS (
    SELECT c.reference_number, c.supplier_name, c.end_user_dept,
           c.total_contract_value, c.n_amendments, c.procurement_method, v.pct_change,
           CASE WHEN c.total_contract_value >= p.p95            THEN 2 ELSE 0 END AS s_value,
           CASE WHEN c.n_amendments >= 3                        THEN 2 ELSE 0 END AS s_amend,
           CASE WHEN v.pct_change >= 20                         THEN 3 ELSE 0 END AS s_increase,
           CASE WHEN c.procurement_method = 'Non-competitive'   THEN 1 ELSE 0 END AS s_noncomp
    FROM dbo.contracts c
    CROSS JOIN p
    LEFT JOIN dbo.v_value_change v ON v.reference_number = c.reference_number
    WHERE c.is_legacy_format = 0
)
SELECT TOP 25 reference_number, supplier_name, end_user_dept,
       ROUND(total_contract_value, 0) AS contract_value, n_amendments,
       ROUND(pct_change, 1) AS pct_change, procurement_method,
       s_value + s_amend + s_increase + s_noncomp AS review_score
FROM f
ORDER BY review_score DESC, total_contract_value DESC;

-- Band counts (expect Routine 13051, Review 924, Priority 66)
WITH p AS (
    SELECT DISTINCT PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY total_contract_value) OVER () AS p95
    FROM dbo.contracts
),
f AS (
    SELECT (CASE WHEN c.total_contract_value >= p.p95 THEN 2 ELSE 0 END
          + CASE WHEN c.n_amendments >= 3 THEN 2 ELSE 0 END
          + CASE WHEN v.pct_change >= 20 THEN 3 ELSE 0 END
          + CASE WHEN c.procurement_method = 'Non-competitive' THEN 1 ELSE 0 END) AS score
    FROM dbo.contracts c
    CROSS JOIN p
    LEFT JOIN dbo.v_value_change v ON v.reference_number = c.reference_number
    WHERE c.is_legacy_format = 0
)
SELECT CASE WHEN score <= 2 THEN '1 Routine (0-2)'
            WHEN score <= 5 THEN '2 Review (3-5)'
            ELSE '3 Priority (6+)' END AS band,
       COUNT(*) AS contracts
FROM f
GROUP BY CASE WHEN score <= 2 THEN '1 Routine (0-2)'
              WHEN score <= 5 THEN '2 Review (3-5)'
              ELSE '3 Priority (6+)' END
ORDER BY band;

/* =====================================================================
   Q14. Contracts with a blank procurement method (a data gap, show it as "Unknown")
   ===================================================================== */
-- expect Unknown = 1202 contracts, 15.6% of value; Non-competitive 21.7%
SELECT ISNULL(procurement_method, 'Unknown') AS procurement_method,
       COUNT(*) AS contracts,
       ROUND(SUM(total_contract_value) / 1e9, 2) AS value_billion,
       ROUND(100.0 * SUM(total_contract_value) / SUM(SUM(total_contract_value)) OVER (), 1) AS pct_of_value
FROM dbo.contracts
GROUP BY ISNULL(procurement_method, 'Unknown')
ORDER BY pct_of_value DESC;


/* Q15. Size band: mega contracts vs the rest */
SELECT size_band,
       COUNT(*) AS contracts,
       ROUND(SUM(total_contract_value) / 1e9, 2) AS value_billion,
       ROUND(100.0 * SUM(total_contract_value) / SUM(SUM(total_contract_value)) OVER (), 1) AS pct_of_value
FROM dbo.v_contracts_pbi
GROUP BY size_band
ORDER BY value_billion DESC;

/* Q16a. Value by department group (top 5 + others)*/
SELECT dept_group,
       COUNT(*) AS contracts,
       ROUND(SUM(total_contract_value) / 1e9, 2) AS value_billion
FROM dbo.v_contracts_pbi
GROUP BY dept_group
ORDER BY SUM(total_contract_value) DESC;

/* Contracts, value, average and median by fiscal year */
WITH med AS (
    SELECT DISTINCT fiscal_year_label,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY total_contract_value) OVER (PARTITION BY fiscal_year_label) AS median_value
    FROM dbo.v_contracts_pbi
    WHERE total_contract_value > 0
)
SELECT f.fiscal_year_label, f.contracts, f.value_billion, f.avg_value, m.median_value
FROM (
    SELECT fiscal_year_label,
           COUNT(*) AS contracts,
           ROUND(SUM(total_contract_value) / 1e9, 2) AS value_billion,
           ROUND(AVG(total_contract_value), 0) AS avg_value
    FROM dbo.v_contracts_pbi
    GROUP BY fiscal_year_label
) f
LEFT JOIN med m ON m.fiscal_year_label = f.fiscal_year_label
ORDER BY f.fiscal_year_label;

/* 18. Category share */
SELECT category_name,
       COUNT(*) AS contracts,
       ROUND(SUM(total_contract_value) / 1e9, 2) AS value_billion,
       ROUND(100.0 * SUM(total_contract_value) / SUM(SUM(total_contract_value)) OVER (), 1) AS pct_of_value
FROM dbo.v_contracts_pbi
GROUP BY category_name
ORDER BY value_billion DESC;


/* Q19. Overall supplier concentration index (HHI)*/
WITH s AS (
    SELECT supplier_name, SUM(total_contract_value) AS v
    FROM dbo.contracts
    WHERE supplier_name IS NOT NULL
    GROUP BY supplier_name
),
sh AS (
    SELECT 100.0 * v / SUM(v) OVER () AS share_pct FROM s
)
SELECT ROUND(SUM(POWER(share_pct, 2)), 0) AS hhi FROM sh;

/* 21. How value is awarded: method group by category, % of the category's value*/
SELECT category_name,
       ROUND(100.0 * ISNULL(SUM(CASE WHEN method_group = N'Competitive'          THEN total_contract_value END), 0) / SUM(total_contract_value), 1) AS competitive_pct,
       ROUND(100.0 * ISNULL(SUM(CASE WHEN method_group = N'Non-competitive'      THEN total_contract_value END), 0) / SUM(total_contract_value), 1) AS noncompetitive_pct,
       ROUND(100.0 * ISNULL(SUM(CASE WHEN method_group = N'Advance award notice' THEN total_contract_value END), 0) / SUM(total_contract_value), 1) AS advance_notice_pct,
       ROUND(100.0 * ISNULL(SUM(CASE WHEN method_group = N'Not recorded'         THEN total_contract_value END), 0) / SUM(total_contract_value), 1) AS not_recorded_pct
FROM dbo.v_contracts_pbi
GROUP BY category_name
ORDER BY CASE category_name WHEN N'Goods' THEN 1 WHEN N'Services' THEN 2 WHEN N'Construction' THEN 3 ELSE 4 END;


/* 22. a. Amendment band distribution */
SELECT amendment_band,
       COUNT(*) AS contracts,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_contracts
FROM dbo.v_contracts_pbi
WHERE is_legacy_format = 0
GROUP BY amendment_band
ORDER BY MIN(n_amendments);
 
/* 22 b. Amendment rate and average amendments */
SELECT COUNT(*) AS standard_contracts,
       SUM(CASE WHEN n_amendments > 0 THEN 1 ELSE 0 END) AS amended_contracts,
       ROUND(100.0 * SUM(CASE WHEN n_amendments > 0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS amendment_rate_pct,
       ROUND(AVG(CAST(n_amendments AS FLOAT)), 2) AS avg_amendments
FROM dbo.contracts
WHERE is_legacy_format = 0;
/* Data Quality */
SELECT COUNT(*) AS total_contracts,
       SUM(CASE WHEN is_legacy_format = 1 THEN 1 ELSE 0 END) AS older_format,
       SUM(CASE WHEN first_award_date IS NULL THEN 1 ELSE 0 END) AS no_award_date,
       ROUND(SUM(CASE WHEN first_award_date IS NULL THEN total_contract_value END) / 1e9, 2) AS no_award_date_billion,
       SUM(CASE WHEN total_contract_value = 0 THEN 1 ELSE 0 END) AS zero_value,
       SUM(CASE WHEN total_contract_value < 0 THEN 1 ELSE 0 END) AS negative_value,
       SUM(CASE WHEN end_user_dept IS NULL THEN 1 ELSE 0 END) AS no_department,
       SUM(CASE WHEN procurement_method IS NULL THEN 1 ELSE 0 END) AS no_method,
       SUM(CASE WHEN is_multi_dept = 1 THEN 1 ELSE 0 END) AS multi_department,
       SUM(CASE WHEN supplier_name IS NULL THEN 1 ELSE 0 END) AS no_supplier
FROM dbo.contracts;
