# Financial Distress Signals

A data pipeline that tracks financial stress across public companies and sectors using Yahoo Finance data, dbt on Snowflake, and Power BI.

## What it does

Ingests daily prices and quarterly financials from Yahoo Finance, computes the **Altman Z-Score** and supplementary distress indicators per company, and surfaces sector-level stress heatmaps in Power BI.

## Distress signals modeled

| Signal | Source | Description |
| --- | --- | --- |
| Altman Z-Score | 10-K financials (via yfinance) | Classic bankruptcy prediction score |
| 52-week drawdown | Daily prices | % decline from 52-week high |
| Death cross | Daily prices | 50-day MA crosses below 200-day MA |
| Interest coverage ratio | Income statement | EBIT / Interest expense |
| Debt / EBITDA | Balance sheet + income | Leverage indicator |
| Current ratio | Balance sheet | Short-term liquidity |
| FCF margin | Cash flow | Free cash flow as % of revenue |
| 30-day volatility | Daily returns | Annualised price volatility |

## Architecture

```text
Yahoo Finance (yfinance)
        │
        ▼
ingestion/load_yahoo.py  →  Snowflake RAW schema
        │
        ▼
dbt staging  →  dbt facts (Altman Z, price signals)  →  dbt marts
        │
        ▼
Power BI (Snowflake connector)
```

## Project structure

```text
distress-signals/
├── ingestion/
│   ├── load_yahoo.py       # Pulls from yfinance, loads to Snowflake RAW
│   └── requirements.txt
├── dbt_distress/
│   ├── models/
│   │   ├── staging/        # Typed views over RAW tables
│   │   ├── facts/          # fct_altman_zscore, fct_price_signals
│   │   └── marts/          # mart_company_distress, mart_sector_stress, mart_zscore_history
│   ├── dbt_project.yml
│   ├── profiles.yml
│   └── packages.yml
└── dashboards/             # Power BI .pbix file
```

## Setup

### 1. Snowflake

Create the database and roles:

```sql
CREATE DATABASE DISTRESS;
CREATE ROLE TRANSFORM;
GRANT ALL ON DATABASE DISTRESS TO ROLE TRANSFORM;
GRANT ROLE TRANSFORM TO USER <your-user>;
```

### 2. Environment variables

Copy `.env.example` to `.env` and fill in your credentials:

```bash
SNOWFLAKE_ACCOUNT=your-account
SNOWFLAKE_USER=your-user
SNOWFLAKE_PASSWORD=your-password
SNOWFLAKE_ROLE=TRANSFORM
SNOWFLAKE_WAREHOUSE=COMPUTE_WH
SNOWFLAKE_DATABASE=DISTRESS
```

### 3. Run ingestion

```bash
cd ingestion
pip install -r requirements.txt
python load_yahoo.py
```

### 4. Run dbt

```bash
cd dbt_distress
dbt deps
dbt build
```

### 5. Connect Power BI

Open Power BI Desktop → Get Data → Snowflake → connect to `DISTRESS` database, `marts` schema.

## Key marts for Power BI

| Mart | Use |
| --- | --- |
| `mart_company_distress` | Company scorecard, scatter plot (Z-score vs drawdown) |
| `mart_sector_stress` | Sector heatmap by avg distress score |
| `mart_zscore_history` | Z-score trend lines over time |
