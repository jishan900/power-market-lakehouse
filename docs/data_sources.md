# ADR-001: Ingestion with AWS Lambda, S3 and a Unity Catalog external location

Status: accepted (2026-12-14)

## Context
Energy-Charts publishes market data through a public REST API with a low rate limit.
We need full history since 2019 plus hourly updates, and a raw copy that does not depend on Databricks.

## Decision
- A local backfill script loads yearly files once. An hourly AWS Lambda (EventBridge schedule) loads yesterday + today.
- Files land in a private S3 bucket. Databricks reads them through a Unity Catalog external location and an external volume.
- The Lambda role can only write to `raw/*` (least privilege).

## Alternatives considered
- Databricks job calling the API directly: simpler, but the raw archive would depend on the workspace (trial ends).
- Lakeflow Connect: no connector exists for Energy-Charts.

## Consequences
- Raw history is kept cheaply in S3 and can be reprocessed at any time.
- Two platforms to operate (AWS and Databricks).
- Known issue: the serverless pipeline gets HTTP 403 when Auto Loader checks the raw folders. Bronze is loaded from the SQL warehouse for now (`src/sql/bronze_manual_load.sql`) until this is fixed.

