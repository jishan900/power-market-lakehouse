# Data sources

Source: [Energy-Charts API](https://api.energy-charts.info) (Fraunhofer ISE). No API key. Rate limit about 2 requests per minute per endpoint.

| Dataset | Endpoint | Areas | Since |
|---|---|---|---|
| Day-ahead prices (EUR/MWh) | `/price?bzn=` | DE-LU, FR, NL | 2019 |
| Generation by fuel and load (MW) | `/public_power?country=` | de, fr, nl | 2019 |
| Cross-border physical flows (GW) | `/cbpf?country=` | de | 2019 |

## Landing in S3
- Backfill (`src/ingestion/energy_charts.py`, run once locally): `raw/<endpoint>/<area>/<year>.json`
- Hourly Lambda (`src/lambda/handler.py`, EventBridge `rate(1 hour)`): `raw/<endpoint>/<area>/<YYYY-MM-DD>.json` (yesterday + today)
- The same timestamps can appear in a yearly and a daily file. Silver removes duplicates.

## Data facts to handle in silver
- Day-ahead product: 60-minute until 30 Sep 2025, 15-minute from 1 Oct 2025.
- DE-LU bidding zone exists since 1 Oct 2018 (before: DE-AT-LU), so history st- DE-LU bidding Da- DE-LU bidding zo: one 23-hour and- DE-LU bidd day per year. Leap years have 8784 hours.
- Timestamps are Unix seconds (UTC).

## Licence
Each response has a `license_info` field (DE-LU prices: CC BY 4.0, Bundesnetzagentur | SMARD.deEach response has Each response has a `license_info` field (DE-LU prices: CC BY 4.0, BcsEach response has a `license_info` field (DE-LU prices: CC BY 4.0, Bundesnetzagent CEach response has a `license_info` field (DE-LU prices: CC BY 4.ext
EEEEEEEEEEEEEEEEblEEEEEEEEEEEEEEEEblEEEEEEEEEEEEEEEEblEEEEEEEEEEEEEEEEblEEEEEEEEEEEEEEEEblEEEEEEEEEEEEEEEEblEEEEEEEEEplEEEEEEEEEEEEEEEEblEEEEEEEEEEEEEEEEblEEEEEEEEEEEEEEEEblEEEEEEEEEEEEEEEEblEEEEEEEEEEEEEEEEblEEEEEEEEEEEEEEEEblEEEEEEEEEplEEEEEEEEEEEEe. An hourly AWS Lambda (EventBridge schedule) loads yesterday + today.
- Files land in a pri- Files land in a pri- Files lan t- Files land in a pri- Files land in a pri- Files lan t- Files land in a pe L- Files land in a pri- Files land in a pri- Files lan t- Files land in a pri- Files land in a pri- Files lan t- Files land in a pe L- Files land in a pri- Files land in a pri- Files lae (trial ends).
- Lakeflow Connect: no c- Lakefloex- Lakeflow Connect: no c- Lakefloex- Lakeflow Connect: no c- Lakefloex- Lakeflow Connect: no c- Lakefloex- Lakeflow Connect: no c- Lakefloex- Lakeflow Connect: no c- Lakefloex- Lakeflow Connect: no c- Lakefloex- Lakeflow Connect: no c- Lakefloex- Lakeflow Connect: no c- Lakefloex- Lakeflow Connect: no c- Lakefloex- Lakeflow Connectsql`) until this is fixed.
