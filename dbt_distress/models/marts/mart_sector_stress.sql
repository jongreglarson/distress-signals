/*
Sector-level aggregation of distress signals for Power BI heatmap.
One row per sector.
*/

WITH company AS (
    SELECT * FROM {{ ref('mart_company_distress') }}
    WHERE sector IS NOT NULL
)

SELECT
    sector,
    COUNT(*)                                        AS company_count,
    COUNT(CASE WHEN composite_distress_level = 'high'   THEN 1 END) AS high_distress_count,
    COUNT(CASE WHEN composite_distress_level = 'medium' THEN 1 END) AS medium_distress_count,
    COUNT(CASE WHEN composite_distress_level = 'low'    THEN 1 END) AS low_distress_count,
    ROUND(AVG(composite_distress_score), 1)         AS avg_distress_score,
    ROUND(AVG(altman_z_score), 2)                   AS avg_altman_z_score,
    ROUND(AVG(drawdown_52w) * 100, 1)               AS avg_drawdown_52w_pct,
    ROUND(AVG(debt_to_ebitda), 2)                   AS avg_debt_to_ebitda,
    ROUND(AVG(interest_coverage_ratio), 2)          AS avg_interest_coverage,
    ROUND(AVG(current_ratio), 2)                    AS avg_current_ratio,
    ROUND(AVG(volatility_30d) * 100, 2)             AS avg_volatility_30d_pct,
    COUNT(CASE WHEN is_death_cross THEN 1 END)      AS death_cross_count,
    COUNT(CASE WHEN distress_zone = 'distress' THEN 1 END) AS altman_distress_count,
    SUM(market_cap)                                 AS total_market_cap,
    SUM(total_debt)                                 AS total_debt
FROM company
GROUP BY sector
ORDER BY avg_distress_score DESC
