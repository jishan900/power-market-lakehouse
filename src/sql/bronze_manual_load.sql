-- Bronze: raw API files -> Delta tables (runs on the SQL warehouse; the serverless pipeline gets a 403 on S3)
-- Parameters from the job: :catalog, :schema, :raw_path
USE CATALOG IDENTIFIER(:catalog);
USE SCHEMA IDENTIFIER(:schema);

CREATE OR REPLACE TABLE bronze_price
COMMENT 'Raw day-ahead price files (DE-LU, FR, NL)' AS
SELECT *, _metadata.file_path AS source_file, current_timestamp() AS ingested_at
FROM read_files(:raw_path || '/price/*/*.json', format => 'json');

CREATE OR REPLACE TABLE bronze_public_power
COMMENT 'Raw generation by fuel and load files (DE, FR, NL)' AS
SELECT *, _metadata.file_path AS source_file, current_timestamp() AS ingested_at
FROM read_files(:raw_path || '/public_power/*/*.json', format => 'json');

CREATE OR REPLACE TABLE bronze_cbpf
COMMENT 'Raw cross-border physical flow files (DE)' AS
SELECT *, _metadata.file_path AS source_file, current_timestamp() AS ingested_at
FROM read_files(:raw_path || '/cbpf/*/*.json', format => 'json');

-- Snapshot of the Postgres fuel table (read through Lakehouse Federation)
CREATE OR REPLACE TABLE ref_fuel_prices AS
SELECT fuel, month, CAST(price AS DECIMAL(10,3)) AS price, unit, source, updated_at
FROM neon_ref.public.ref_fuel_prices;