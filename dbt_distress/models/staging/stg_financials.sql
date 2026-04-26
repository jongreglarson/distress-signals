-- Pivots the long-format income/balance/cashflow rows into typed columns
-- Each row = one company + one quarterly period + one statement type

WITH income AS (
    SELECT
        ticker::VARCHAR                                         AS ticker,
        period::DATE                                            AS period,
        'income'                                                AS statement,
        total_revenue::FLOAT                                    AS total_revenue,
        ebit::FLOAT                                             AS ebit,
        ebitda::FLOAT                                           AS ebitda,
        net_income::FLOAT                                       AS net_income,
        interest_expense::FLOAT                                 AS interest_expense,
        _loaded_at
    FROM DISTRESS.RAW.YAHOO_INCOME
),

balance AS (
    SELECT
        ticker::VARCHAR                                         AS ticker,
        period::DATE                                            AS period,
        total_assets::FLOAT                                     AS total_assets,
        total_liabilities_net_minority_interest::FLOAT          AS total_liabilities,
        total_debt::FLOAT                                       AS total_debt,
        cash_and_cash_equivalents::FLOAT                        AS cash,
        current_assets::FLOAT                                   AS current_assets,
        current_liabilities::FLOAT                              AS current_liabilities,
        retained_earnings::FLOAT                                AS retained_earnings,
        stockholders_equity::FLOAT                              AS stockholders_equity,
        _loaded_at
    FROM DISTRESS.RAW.YAHOO_BALANCE_SHEET
),

cashflow AS (
    SELECT
        ticker::VARCHAR                                         AS ticker,
        period::DATE                                            AS period,
        operating_cash_flow::FLOAT                              AS operating_cash_flow,
        capital_expenditure::FLOAT                              AS capex,
        free_cash_flow::FLOAT                                   AS free_cash_flow,
        _loaded_at
    FROM DISTRESS.RAW.YAHOO_CASH_FLOW
)

SELECT
    i.ticker,
    i.period,
    i.total_revenue,
    i.ebit,
    i.ebitda,
    i.net_income,
    i.interest_expense,
    b.total_assets,
    b.total_liabilities,
    b.total_debt,
    b.cash,
    b.current_assets,
    b.current_liabilities,
    b.retained_earnings,
    b.stockholders_equity,
    cf.operating_cash_flow,
    cf.capex,
    cf.free_cash_flow,
    i._loaded_at
FROM income i
LEFT JOIN balance  b  ON i.ticker = b.ticker  AND i.period = b.period
LEFT JOIN cashflow cf ON i.ticker = cf.ticker AND i.period = cf.period
