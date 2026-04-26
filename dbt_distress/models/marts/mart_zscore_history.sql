/*
Z-Score trend over time per company — for Power BI time series charts.
One row per company per quarter.
*/

SELECT
    z.ticker,
    i.company_name,
    i.sector,
    z.period,
    z.altman_z_score,
    z.distress_zone,
    z.interest_coverage_ratio,
    z.debt_to_ebitda,
    z.current_ratio,
    z.fcf_margin,
    z.total_revenue,
    z.ebitda,
    z.net_income,
    z.total_debt
FROM {{ ref('fct_altman_zscore') }} z
LEFT JOIN {{ ref('stg_company_info') }} i ON z.ticker = i.ticker
ORDER BY z.ticker, z.period
