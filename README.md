# Power Market Lakehouse

Ingestion, processing and analytics of European power market prices and fundamentals on Databricks (AWS).

![CI](https://github.com/jishan900/power-market-lakehouse/actions/workflows/ci.yml/badge.svg)
![Deploy](https://github.com/jishan900/power-market-lakehouse/actions/workflows/deploy.yml/badge.svg)

## What it does

- Loads day-ahead prices, generation by fuel, load and cross-border flows for **DE-LU, FR and NL** from 2019 to today, updated every hour.
- Cleans the data into a **star schema** (`fact_market_hourly`, `dim_area`, `dim_date`) with data quality rules and a quarantine table.
- Joins monthly gas and coal prices from **PostgreSQL** (Neon) through Lakehouse Federation.
- Serves the data through an **AI/BI dashboard**, a **Genie** space, a **metric view**, a **price forecast model** on Model Serving and a **Databricks App**.
- Is deployed to dev, staging and prod with **Declarative Automation Bundles** and **GitHub Actions**. Every pull request gets an **AI code review from Claude on Amazon Bedrock**.

## Architecture

```mermaid
flowchart LR
    API[Energy-Charts API] --> L[AWS Lambda<br/>hourly, EventBridge]
    L --> S3[(S3 raw bucket<br/>JSON files)]
    S3 --> EL[Unity Catalog<br/>external location + volume]
    EL --> B[Bronze tables<br/>SQL warehouse job]
    PG[(Neon PostgreSQL<br/>fuel prices)] --> F[Lakehouse Federation<br/>catalog neon_ref]
    B --> P[Lakeflow pipeline<br/>silver + gold]
    F --> P
    P --> G[Governance<br/>row filter view, tags]
    P --> MV[Metric view] --> D[Dashboard + Genie]
    P --> ML[MLflow model] --> MS[Model Serving] --> APP[Databricks App]
    P --> APP
```

| Layer | Tables | Notes |
|---|---|---|
| Bronze | `bronze_price`, `bronze_public_power`, `bronze_cbpf`, `ref_fuel_prices` | Raw JSON as Delta, plus source file and load time |
| Silver | `silver_price`, `silver_generation`, `silver_flow`, `quarantine_price` | UTC + Europe/Berlin time, 15/60-min products, expectations, dedup |
| Gold | `fact_market_hourly`, `dim_area`, `dim_date`, `gold_daily_market`, `gold_spread_de_fr_hourly` | Hourly star schema, daily KPIs, DE-FR spread |
| Serving | `v_market_hourly`, `pwr_market_metrics`, `price_model` | Secure view, metric view, forecast model |

## Screenshots

| Pipeline (bronze to gold) | Refresh job |
|---|---|
| ![Pipeline](docs/images/pipeline.png) | ![Job](docs/images/job_run.png) |

| Dashboard | Genie |
|---|---|
| ![Dashboard](docs/images/dashboard.png) | ![Genie](docs/images/genie.png) |

| App: market prices | App: price forecast |
|---|---|
| ![App prices](docs/images/app_1.png) | ![App forecast](docs/images/app_2.png) |

| Lineage | Model Serving |
|---|---|
| ![Lineage](docs/images/lineage.png) | ![Serving](docs/images/serving.png) |

| CI/CD runs | AI pull request review |
|---|---|
| ![CI/CD](docs/images/cicd.png) | ![AI review](docs/images/ai_review.png) |

## Repository layout

```text
databricks.yml            bundle settings, variables, targets dev / staging / prod
resources/                jobs, pipeline, schema, volume, serving, app, dashboard
src/ingestion/            backfill script (Energy-Charts -> local files -> S3)
src/lambda/               hourly AWS Lambda (Energy-Charts -> S3)
src/reference/            FRED fuel prices -> Neon PostgreSQL
src/sql/                  bronze load, governance, metric view
src/pipelines/            silver and gold (Lakeflow Declarative Pipelines, SQL)
src/ml/                   price forecast training notebook (MLflow)
src/app/                  Streamlit app (prices + forecast)
src/dashboards/           AI/BI dashboard definition
scripts/ai_pr_review.py   sends the PR diff to Claude on Amazon Bedrock
infra/iam/                IAM policies (account ID filled in at deploy time)
.github/workflows/        ci, bundle-validate, deploy, ai-review
docs/                     data sources, ADRs, screenshots
```

## Environments and CI/CD

| Target | Schema | Mode | Deployed by |
|---|---|---|---|
| dev | `dev_<user>_pwr_mkt` | development (name prefix, schedules paused) | developer, from the laptop |
| staging | `pwr_mkt_stg` | production, schedule paused | GitHub Actions on merge to master |
| prod | `pwr_mkt_prd` | production, hourly schedule | GitHub Actions after manual approval |

| Workflow | When | What |
|---|---|---|
| `ci.yml` | every PR and push | `ruff check` on Python code |
| `bundle-validate.yml` | every PR | `databricks bundle validate` for staging and prod |
| `ai-review.yml` | every PR | Claude on Amazon Bedrock reviews the diff and comments on the PR |
| `deploy.yml` | merge to master | deploy staging, run the refresh job as a smoke test, then deploy prod after approval |

Authentication:
- GitHub to Databricks: a service principal (`pwr-mkt-cicd`) with an OAuth secret stored as a GitHub secret.
- GitHub to AWS: OIDC with a short-lived role (`pwr-mkt-github-review`), no AWS keys in GitHub. The role may only call `bedrock:InvokeModel` on one model.

## Price forecast

- Model: gradient boosting (`HistGradientBoostingRegressor`) on hour, weekday, month, load, wind, solar, gas price and the price one week earlier.
- Result on the test period: MAE about 49 EUR/MWh vs about 84 EUR/MWh for the "same hour last week" baseline.
- Registered in Unity Catalog as `price_model` and served on a scale-to-zero endpoint.

## Governance

- Row-level rule `area_access()`: members of `pwr_mkt_full_access` see all areas, others only DE-LU, applied in `v_market_hourly`.
- Tags on schema, tables and price columns (`layer`, `source`, `data_classification`).
- Lineage from bronze to the dashboard and app in Unity Catalog.
- Data files are never committed. Secrets live in the Databricks CLI profile, `.env` (ignored by git), GitHub secrets or AWS.

## How to run it

Prerequisites: Databricks CLI, an AWS account, Python 3.12.

```bash
git clone https://github.com/jishan900/power-market-lakehouse.git
cd power-market-lakehouse
databricks auth login --profile pwr          # your own workspace
databricks bundle validate --profile pwr
databricks bundle deploy --profile pwr       # dev target
databricks bundle run bronze_load --profile pwr
```

Staging and prod are deployed only by GitHub Actions.

## Limitations

- The serverless pipeline gets a 403 when reading S3 in this trial workspace, so bronze is loaded by a SQL warehouse job instead of Auto Loader (see [ADR-001](docs/adr/001-ingestion.md)).
- The raw S3 volume lives in the dev schema; staging and prod read it through a grant. A shared raw schema would be cleaner.
- Metric view, dashboard, Genie, serving endpoint and app exist only in dev.
- The Genie space, SQL alert and app permissions were set up in the UI.
- Databricks deploys use an OAuth secret; workload identity federation (OIDC) is the next step.
- Fuel prices are monthly; there is no free intraday or futures data.

## Documentation

- [Data sources](docs/data_sources.md)
- [ADR-001: ingestion](docs/adr/001-ingestion.md)
- [Contributing](CONTRIBUTING.md)
- [Step-by-step guide (PDF)](docs/guide/power-market-lakehouse-guide.pdf)
- [Presentation (PowerPoint)](docs/slides/power-market-lakehouse-slides.pptx)


## Data sources and attribution

| Data | Provider | License |
|---|---|---|
| Day-ahead prices DE-LU, FR, NL | Bundesnetzagentur / SMARD.de, via the Energy-Charts API (Fraunhofer ISE) | CC BY 4.0 |
| Public net generation and load, DE, FR, NL | Energy-Charts, Fraunhofer ISE | CC BY 4.0 (Energy-Charts default terms) |
| Cross-border physical flows, Germany | Energy-Charts, Fraunhofer ISE | CC BY 4.0 (Energy-Charts default terms) |
| Natural gas EU and coal Australia, monthly | International Monetary Fund, via FRED | IMF terms of use |

The price license comes from the `license_info` field of the API response. The generation and flow responses have no such field, so the Energy-Charts default applies (CC BY 4.0, attribution to energy-charts.info).

Citations:

- Bundesnetzagentur | SMARD.de, day-ahead auction prices, retrieved via the Energy-Charts API (https://api.energy-charts.info). Licensed under CC BY 4.0.
- Fraunhofer ISE, Energy-Charts (https://www.energy-charts.info). Licensed under CC BY 4.0.
- International Monetary Fund, Global price of Natural gas, EU [PNGASEUUSDM], retrieved from FRED, Federal Reserve Bank of St. Louis; https://fred.stlouisfed.org/series/PNGASEUUSDM
- International Monetary Fund, Global price of Coal, Australia [PCOALAUUSDM], retrieved from FRED, Federal Reserve Bank of St. Louis; https://fred.stlouisfed.org/series/PCOALAUUSDM

The data is not stored in this repository. It is downloaded at runtime and changed by the pipeline (15-minute prices averaged to hours, tables joined).

## License

The code is licensed under the MIT License, see [LICENSE](LICENSE). The data keeps the licenses listed above.


## Citation

If you use this project, please cite it using the **Cite this repository** button on GitHub, based on [CITATION.cff](CITATION.cff).

