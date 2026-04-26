SELECT
    ticker::VARCHAR         AS ticker,
    company_name::VARCHAR   AS company_name,
    sector::VARCHAR         AS sector,
    industry::VARCHAR       AS industry,
    market_cap::FLOAT       AS market_cap,
    enterprise_value::FLOAT AS enterprise_value,
    employees::INT          AS employees,
    country::VARCHAR        AS country,
    fetched_at::TIMESTAMP   AS fetched_at,
    _loaded_at
FROM DISTRESS.RAW.YAHOO_INFO
