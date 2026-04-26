{{
    config(
        unique_key='ticker_date_key',
        incremental_strategy='merge'
    )
}}

/*
Price-based distress signals:
  - 52-week drawdown from high
  - 50/200-day moving average crossover (death cross)
  - Consecutive down days
  - Volatility (30-day rolling std dev of returns)
*/

WITH prices AS (
    SELECT * FROM {{ ref('stg_prices') }}
),

with_returns AS (
    SELECT
        ticker,
        price_date,
        close,
        volume,
        close / NULLIF(LAG(close) OVER (PARTITION BY ticker ORDER BY price_date), 0) - 1 AS daily_return
    FROM prices
),

with_signals AS (
    SELECT
        ticker,
        price_date,
        close,
        volume,
        daily_return,
        -- Moving averages
        AVG(close) OVER (PARTITION BY ticker ORDER BY price_date ROWS BETWEEN 49 PRECEDING AND CURRENT ROW)  AS ma_50d,
        AVG(close) OVER (PARTITION BY ticker ORDER BY price_date ROWS BETWEEN 199 PRECEDING AND CURRENT ROW) AS ma_200d,
        -- 52-week high
        MAX(close) OVER (PARTITION BY ticker ORDER BY price_date ROWS BETWEEN 251 PRECEDING AND CURRENT ROW) AS high_52w,
        -- 30-day volatility
        STDDEV(daily_return) OVER (PARTITION BY ticker ORDER BY price_date ROWS BETWEEN 29 PRECEDING AND CURRENT ROW) AS volatility_30d
    FROM with_returns
)

SELECT
    {{ dbt_utils.generate_surrogate_key(['ticker', 'price_date']) }} AS ticker_date_key,
    ticker,
    price_date,
    close,
    volume,
    daily_return,
    ma_50d,
    ma_200d,
    high_52w,
    volatility_30d,
    -- Drawdown from 52-week high
    (close - high_52w) / NULLIF(high_52w, 0)                        AS drawdown_52w,
    -- Death cross flag: 50d MA crosses below 200d MA
    CASE WHEN ma_50d < ma_200d THEN TRUE ELSE FALSE END              AS is_death_cross,
    -- Price below both MAs (bearish)
    CASE WHEN close < ma_50d AND close < ma_200d THEN TRUE ELSE FALSE END AS is_below_both_mas,
    CURRENT_TIMESTAMP()                                              AS _loaded_at
FROM with_signals

{% if is_incremental() %}
WHERE price_date > (SELECT MAX(price_date) FROM {{ this }})
{% endif %}
