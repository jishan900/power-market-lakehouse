"""Load monthly fuel prices (FRED) into PostgreSQL as a reference table (OLTP side).
Gas: PNGASEUUSDM = EU natural gas, USD/MMBtu. Coal: PCOALAUUSDM = Australian coal, USD/t.
"""
import csv
import io
import os

import psycopg
import requests
from dotenv import load_dotenv

FRED_URL = "https://fred.stlouisfed.org/graph/fredgraph.csv?id={}"
SERIES = {
    "PNGASEUUSDM": ("gas_eu", "USD/MMBtu"),
    "PCOALAUUSDM": ("coal_au", "USD/t"),
}


def fetch_series(series_id):
    """Yield (month, value) from 2019 on; skip empty values."""
    text = requests.get(FRED_URL.format(series_id), timeout=60).text
    for row in csv.DictReader(io.StringIO(text)):
        month = row.get("observation_date") or row.get("DATE")
        value = row[series_id]
        if month >= "2019-01-01" and value not in ("", "."):
            yield month, float(value)


def main():
    load_dotenv(".env")                                  # reads PG_URL from .env in the repo root
    with psycopg.connect(os.environ["PG_URL"]) as conn:  # commits when the block ends
        conn.execute("""
            CREATE TABLE IF NOT EXISTS ref_fuel_prices (
                fuel       TEXT           NOT NULL,
                month      DATE           NOT NULL,
                price      NUMERIC(10, 3) NOT NULL,
                unit       TEXT           NOT NULL,
                source     TEXT           NOT NULL,
                updated_at TIMESTAMPTZ    NOT NULL DEFAULT now(),
                PRIMARY KEY (fuel, month)
            )""")
        for series_id, (fuel, unit) in SERIES.items():
            count = 0
            for month, value in fetch_series(series_id):
                conn.execute("""
                    INSERT INTO ref_fuel_prices (fuel, month, price, unit, source)
                    VALUES (%s, %s, %s, %s, %s)
                    ON CONFLICT (fuel, month)
                    DO UPDATE SET price = EXCLUDED.price, updated_at = now()""",
                    (fuel, month, value, unit, f"FRED {series_id}"))
                count += 1
            print(fuel, count, "months")


if __name__ == "__main__":
    main()
