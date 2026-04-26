WITH raw AS (
    SELECT
        ticker::VARCHAR                          AS ticker,
        date::DATE                               AS price_date,
        open::FLOAT                              AS open,
        high::FLOAT                              AS high,
        low::FLOAT                               AS low,
        close::FLOAT                             AS close,
        volume::BIGINT                           AS volume,
        _loaded_at
    FROM DISTRESS.RAW.YAHOO_PRICES
)
SELECT * FROM raw
