"""
Fetches company financials and price data from Yahoo Finance
and loads them into Snowflake RAW schema tables.

Tables written:
  RAW.YAHOO_PRICES          - daily OHLCV per ticker
  RAW.YAHOO_FINANCIALS      - quarterly income statement metrics
  RAW.YAHOO_BALANCE_SHEET   - quarterly balance sheet metrics
  RAW.YAHOO_CASH_FLOW       - quarterly cash flow metrics
  RAW.YAHOO_INFO            - company metadata (sector, market cap, etc.)
"""

import os
import json
import tempfile
from datetime import datetime, timezone

import pandas as pd
import yfinance as yf
import snowflake.connector
from cryptography.hazmat.backends import default_backend
from cryptography.hazmat.primitives.serialization import (
    Encoding, NoEncryption, PrivateFormat, load_pem_private_key,
)
from dotenv import load_dotenv

load_dotenv()

# ---------------------------------------------------------------------------
# Tickers — S&P 500 sample across sectors; extend as needed
# ---------------------------------------------------------------------------
TICKERS = [
    # Energy
    "XOM", "CVX", "OXY", "HAL", "DVN",
    # Financials
    "JPM", "BAC", "WFC", "C", "GS",
    # Industrials
    "GE", "BA", "CAT", "MMM", "HON",
    # Consumer Discretionary
    "AMZN", "TSLA", "F", "GM", "MCD",
    # Health Care
    "JNJ", "PFE", "MRK", "ABBV", "HUM",
    # Real Estate
    "SPG", "VNO", "SLG", "ARE", "KIM",
    # Utilities
    "EXC", "AES", "PCG", "NRG", "PG",
    # Materials
    "FCX", "NEM", "AA", "CLF", "NUE",
    # Technology
    "AAPL", "MSFT", "INTC", "IBM", "HPE",
    # Communication
    "T", "VZ", "NFLX", "WBD", "CHTR",
]

PRICE_PERIOD = "2y"  # 2 years of daily prices


def _snowflake_conn():
    pem = os.environ["SNOWFLAKE_PRIVATE_KEY"].replace("\\n", "\n").encode()
    passphrase_str = os.environ.get("SNOWFLAKE_PRIVATE_KEY_PASSPHRASE", "")
    passphrase = passphrase_str.encode() if passphrase_str else None
    private_key = load_pem_private_key(pem, password=passphrase, backend=default_backend())
    private_key_der = private_key.private_bytes(
        encoding=Encoding.DER,
        format=PrivateFormat.PKCS8,
        encryption_algorithm=NoEncryption(),
    )
    return snowflake.connector.connect(
        account=os.environ["SNOWFLAKE_ACCOUNT"],
        user=os.environ["SNOWFLAKE_USER"],
        private_key=private_key_der,
        role=os.environ.get("SNOWFLAKE_ROLE", "TRANSFORM"),
        warehouse=os.environ.get("SNOWFLAKE_WAREHOUSE", "COMPUTE_WH"),
        database=os.environ.get("SNOWFLAKE_DATABASE", "DISTRESS"),
        schema="RAW",
    )


def _ensure_schema(conn):
    conn.cursor().execute("CREATE SCHEMA IF NOT EXISTS DISTRESS.RAW")


def _upsert_dataframe(conn, df: pd.DataFrame, table: str, merge_keys: list[str]):
    """Merge df rows into table using merge_keys as the unique constraint."""
    if df.empty:
        return

    cols = list(df.columns)
    stage = f"@%{table}"
    cur = conn.cursor()

    cur.execute(f"CREATE TABLE IF NOT EXISTS {table} ({', '.join(f'{c} VARIANT' for c in cols)}, _loaded_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP())")

    # Write to a temp stage and copy
    tmp = os.path.join(tempfile.gettempdir(), f"{table}_{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}.json")
    df.to_json(tmp, orient="records", date_format="iso", lines=True)

    cur.execute(f"PUT file://{tmp} {stage} OVERWRITE=TRUE AUTO_COMPRESS=FALSE")
    cur.execute(f"""
        COPY INTO {table} ({', '.join(cols)})
        FROM (
            SELECT {', '.join(f'$1:{c}' for c in cols)}
            FROM {stage}
        )
        FILE_FORMAT = (TYPE = JSON)
        PURGE = TRUE
    """)


def fetch_prices(ticker_obj, symbol: str) -> pd.DataFrame:
    hist = ticker_obj.history(period=PRICE_PERIOD, auto_adjust=True)
    if hist.empty:
        return pd.DataFrame()
    hist = hist.reset_index()
    hist["ticker"] = symbol
    hist["date"] = hist["Date"].dt.date.astype(str)
    return hist[["ticker", "date", "Open", "High", "Low", "Close", "Volume"]].rename(
        columns=str.lower
    )


def fetch_financials(ticker_obj, symbol: str) -> tuple[pd.DataFrame, pd.DataFrame, pd.DataFrame]:
    def _transpose(df: pd.DataFrame, label: str) -> pd.DataFrame:
        if df is None or df.empty:
            return pd.DataFrame()
        df = df.T.reset_index()
        df.columns = ["period"] + list(df.columns[1:])
        df.columns = [c.lower().replace(" ", "_") for c in df.columns]
        df.insert(0, "ticker", symbol)
        df.insert(1, "statement", label)
        df["period"] = df["period"].astype(str)
        return df

    income = _transpose(ticker_obj.quarterly_income_stmt, "income")
    balance = _transpose(ticker_obj.quarterly_balance_sheet, "balance")
    cashflow = _transpose(ticker_obj.quarterly_cashflow, "cashflow")
    return income, balance, cashflow


def fetch_info(ticker_obj, symbol: str) -> pd.DataFrame:
    info = ticker_obj.info or {}
    row = {
        "ticker": symbol,
        "company_name": info.get("longName"),
        "sector": info.get("sector"),
        "industry": info.get("industry"),
        "market_cap": info.get("marketCap"),
        "enterprise_value": info.get("enterpriseValue"),
        "employees": info.get("fullTimeEmployees"),
        "country": info.get("country"),
        "fetched_at": datetime.now(timezone.utc).isoformat(),
    }
    return pd.DataFrame([row])


def main():
    print(f"Starting Yahoo Finance ingestion for {len(TICKERS)} tickers...")
    conn = _snowflake_conn()
    _ensure_schema(conn)

    all_prices, all_income, all_balance, all_cashflow, all_info = [], [], [], [], []

    for symbol in TICKERS:
        print(f"  Fetching {symbol}...")
        try:
            t = yf.Ticker(symbol)
            all_prices.append(fetch_prices(t, symbol))
            income, balance, cashflow = fetch_financials(t, symbol)
            all_income.append(income)
            all_balance.append(balance)
            all_cashflow.append(cashflow)
            all_info.append(fetch_info(t, symbol))
        except Exception as e:
            print(f"  WARNING: {symbol} failed — {e}")

    datasets = {
        "YAHOO_PRICES": pd.concat(all_prices, ignore_index=True),
        "YAHOO_INCOME": pd.concat(all_income, ignore_index=True),
        "YAHOO_BALANCE_SHEET": pd.concat(all_balance, ignore_index=True),
        "YAHOO_CASH_FLOW": pd.concat(all_cashflow, ignore_index=True),
        "YAHOO_INFO": pd.concat(all_info, ignore_index=True),
    }

    for table, df in datasets.items():
        print(f"  Loading {len(df)} rows into RAW.{table}...")
        _upsert_dataframe(conn, df, table, merge_keys=["ticker"])

    conn.close()
    print("Done.")


if __name__ == "__main__":
    main()
