{{
    config(
        unique_key='company_period_key',
        incremental_strategy='merge'
    )
}}

/*
Altman Z-Score (public company variant):
  Z = 1.2*X1 + 1.4*X2 + 3.3*X3 + 0.6*X4 + 1.0*X5

  X1 = Working Capital / Total Assets
  X2 = Retained Earnings / Total Assets
  X3 = EBIT / Total Assets
  X4 = Market Cap / Total Liabilities
  X5 = Revenue / Total Assets

Zones:
  Z > 2.99   → Safe
  1.81–2.99  → Grey zone
  Z < 1.81   → Distress
*/

WITH financials AS (
    SELECT * FROM {{ ref('stg_financials') }}
    WHERE total_assets > 0
),

prices AS (
    SELECT
        ticker,
        MAX(close) AS latest_price,
        MAX(price_date) AS price_date
    FROM {{ ref('stg_prices') }}
    GROUP BY ticker
),

info AS (
    SELECT ticker, market_cap FROM {{ ref('stg_company_info') }}
),

components AS (
    SELECT
        f.ticker,
        f.period,
        -- X1: Working Capital / Total Assets
        NULLIF(f.current_assets - f.current_liabilities, 0) / NULLIF(f.total_assets, 0) AS x1_working_capital_ratio,
        -- X2: Retained Earnings / Total Assets
        f.retained_earnings / NULLIF(f.total_assets, 0)                                   AS x2_retained_earnings_ratio,
        -- X3: EBIT / Total Assets
        f.ebit / NULLIF(f.total_assets, 0)                                                 AS x3_ebit_ratio,
        -- X4: Market Cap / Total Liabilities (use yfinance market_cap)
        i.market_cap / NULLIF(f.total_liabilities, 0)                                     AS x4_market_cap_ratio,
        -- X5: Revenue / Total Assets
        f.total_revenue / NULLIF(f.total_assets, 0)                                        AS x5_asset_turnover,
        -- Raw financials for mart use
        f.total_revenue,
        f.ebit,
        f.ebitda,
        f.net_income,
        f.interest_expense,
        f.total_assets,
        f.total_liabilities,
        f.total_debt,
        f.cash,
        f.current_assets,
        f.current_liabilities,
        f.stockholders_equity,
        f.operating_cash_flow,
        f.free_cash_flow,
        f._loaded_at
    FROM financials f
    LEFT JOIN info   i ON f.ticker = i.ticker
)

SELECT
    {{ dbt_utils.generate_surrogate_key(['ticker', 'period']) }} AS company_period_key,
    ticker,
    period,
    x1_working_capital_ratio,
    x2_retained_earnings_ratio,
    x3_ebit_ratio,
    x4_market_cap_ratio,
    x5_asset_turnover,
    -- Z-Score
    (
        1.2 * COALESCE(x1_working_capital_ratio, 0)
      + 1.4 * COALESCE(x2_retained_earnings_ratio, 0)
      + 3.3 * COALESCE(x3_ebit_ratio, 0)
      + 0.6 * COALESCE(x4_market_cap_ratio, 0)
      + 1.0 * COALESCE(x5_asset_turnover, 0)
    )                                                                AS altman_z_score,
    CASE
        WHEN (1.2 * COALESCE(x1_working_capital_ratio, 0)
            + 1.4 * COALESCE(x2_retained_earnings_ratio, 0)
            + 3.3 * COALESCE(x3_ebit_ratio, 0)
            + 0.6 * COALESCE(x4_market_cap_ratio, 0)
            + 1.0 * COALESCE(x5_asset_turnover, 0)) > 2.99          THEN 'safe'
        WHEN (1.2 * COALESCE(x1_working_capital_ratio, 0)
            + 1.4 * COALESCE(x2_retained_earnings_ratio, 0)
            + 3.3 * COALESCE(x3_ebit_ratio, 0)
            + 0.6 * COALESCE(x4_market_cap_ratio, 0)
            + 1.0 * COALESCE(x5_asset_turnover, 0)) >= 1.81         THEN 'grey_zone'
        ELSE 'distress'
    END                                                              AS distress_zone,
    -- Supplementary ratios
    NULLIF(f.ebit, 0) / NULLIF(f.interest_expense, 0)              AS interest_coverage_ratio,
    f.total_debt / NULLIF(f.ebitda, 0)                             AS debt_to_ebitda,
    f.current_assets / NULLIF(f.current_liabilities, 0)            AS current_ratio,
    f.free_cash_flow / NULLIF(f.total_revenue, 0)                  AS fcf_margin,
    total_revenue,
    ebit,
    ebitda,
    net_income,
    interest_expense,
    total_assets,
    total_liabilities,
    total_debt,
    cash,
    stockholders_equity,
    operating_cash_flow,
    free_cash_flow,
    _loaded_at
FROM components f

{% if is_incremental() %}
WHERE _loaded_at > (SELECT MAX(_loaded_at) FROM {{ this }})
{% endif %}
