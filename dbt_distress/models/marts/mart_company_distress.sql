/*
One row per company — latest quarter financials + latest price signals
+ composite distress score for Power BI dashboard.

Composite score (0–100, higher = more distressed):
  40% Altman Z-Score (inverted and scaled)
  30% Price drawdown from 52-week high
  20% Interest coverage (inverted)
  10% Debt/EBITDA
*/

WITH latest_zscore AS (
    SELECT *
    FROM {{ ref('fct_altman_zscore') }}
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ticker ORDER BY period DESC) = 1
),

latest_price AS (
    SELECT *
    FROM {{ ref('fct_price_signals') }}
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ticker ORDER BY price_date DESC) = 1
),

info AS (
    SELECT * FROM {{ ref('stg_company_info') }}
),

combined AS (
    SELECT
        z.ticker,
        i.company_name,
        i.sector,
        i.industry,
        i.market_cap,
        i.employees,
        -- Latest quarter
        z.period                        AS latest_quarter,
        z.altman_z_score,
        z.distress_zone,
        z.interest_coverage_ratio,
        z.debt_to_ebitda,
        z.current_ratio,
        z.fcf_margin,
        z.total_revenue,
        z.ebitda,
        z.net_income,
        z.total_debt,
        z.cash,
        -- Latest price signals
        p.price_date                    AS latest_price_date,
        p.close                         AS latest_price,
        p.drawdown_52w,
        p.is_death_cross,
        p.is_below_both_mas,
        p.volatility_30d,
        p.ma_50d,
        p.ma_200d
    FROM latest_zscore z
    LEFT JOIN latest_price p ON z.ticker = p.ticker
    LEFT JOIN info        i ON z.ticker = i.ticker
),

scored AS (
    SELECT
        *,
        -- Normalise each component to 0–100 distress contribution
        -- Z-Score: safe > 2.99, distress < 1.81 → invert and clamp
        LEAST(100, GREATEST(0, (3.0 - COALESCE(altman_z_score, 3.0)) / 3.0 * 100)) * 0.40
        -- Drawdown: 0 = no drop, -1 = down 100%
      + LEAST(100, GREATEST(0, ABS(COALESCE(drawdown_52w, 0)) * 100))              * 0.30
        -- Interest coverage: < 1.5 is danger zone, > 5 is safe
      + LEAST(100, GREATEST(0, (5.0 - LEAST(COALESCE(interest_coverage_ratio, 5.0), 5.0)) / 5.0 * 100)) * 0.20
        -- Debt/EBITDA: > 5 is highly leveraged
      + LEAST(100, GREATEST(0, COALESCE(debt_to_ebitda, 0) / 5.0 * 100))           * 0.10
        AS composite_distress_score
    FROM combined
)

SELECT
    *,
    CASE
        WHEN composite_distress_score >= 70 THEN 'high'
        WHEN composite_distress_score >= 40 THEN 'medium'
        ELSE 'low'
    END AS composite_distress_level
FROM scored
