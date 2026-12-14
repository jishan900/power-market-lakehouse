# Data sources

## Overview

| Source | What | Areas | Resolution | Access |
|---|---|---|---|---|
| Energy-Charts API `/price` | Day-ahead prices (EUR/MWh) | DE-LU, FR, NL | 60 min until 30 Sep 2025, 15 min after | Public REST, no key |
| Energy-Charts API `/public_power` | Generation by type, load, residual load, renewable share | DE, FR, NL | 15 min | Public REST, no key |
| Energy-Charts API `/cbpf` | Cross-border physical flows of Germany (GW) | DE and neighbours | 15 min | Public REST, no key |
| FRED | Monthly fuel prices: EU gas (PNGASEUUSDM, USD/MMBtu), coal (PCOALAUUSDM, USD/t) | Global | Monthly | Public CSV, no key |

## Ingestion
- History: 2019 to today, loaded once by `src/ingestion/energy_charts.py` as yearly files.
- Updates: AWS Lambda `src/lambda/handler.py`, hourly, loads yesterday + today as daily files.
- Raw layout in S3: `raw/<endpoint>/<area>/<year or date>.json`.
- Rate limit: about 2 requests per minute per endpoint, so the scripts wait 31 s between calls.
- Fuel prices: `src/reference/load_fuel_prices.py` loads FRED into Neon PostgreSQL table `ref_fuel_prices` (upsert on fuel + month). Databricks reads it live through the foreign catalog `neon_ref` (Lakehouse Federation).

## License
Price data licenses differ per zone (some CC BY 4.0, some internal use only). Data files are never committed to this repository.

## Silver layer notes

| Topic | Rule |
|---|---|
| Time | All timestamps stored in UTC, plus a Europe/Berlin local column |
| Product length | 60 min before 2025-09-30 22:00 UTC, 15 min after (day-ahead switch on 1 Oct 2025) |
| Flow sign (cbpf) | Positive = import into Germany, negative = export. Row `sum` is the net total and is excluded in gold |
| Known gap | FR and NL miss 96 quarter-hours on 21 Nov 2026 in the source. The rows go to `quarantine_price`, never filled with 0 |
| Duplicates | Daily files win over yearly files for the same timestamp (dedup with `QUALIFY row_number()`) |
