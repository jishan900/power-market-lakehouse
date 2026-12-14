-- Bronze layer: raw Energy-Charts JSON files loaded as they are.
-- Batch for now (materialized view): streaming (Auto Loader) is blocked in the
-- pipeline by a Databricks access issue; switch back to STREAMING TABLE later.

CREATE OR REFRESH MATERIALIZED VIEW bronze_price
COMMENT "Raw day-ahead price files (DE-LU, FR, NL)"
AS SELECT
  *,
  _metadata.file_path AS source_file,   -- area + year are in the path
  current_timestamp() AS ingested_at    -- load time, for auditing
FROM read_files('${raw_path}/price/*/*.json', format => 'json');

CREATE OR REFRESH MATERIALIZED VIEW bronze_public_power
COMMENT "Raw generation by fuel and load files (DE, FR, NL)"
AS SELECT
  *,
  _metadata.file_path AS source_file,
  current_timestamp() AS ingested_at
FROM read_files('${raw_path}/public_power/*/*.json', format => 'json');

CREATE OR REFRESH MATERIALIZED VIEW bronze_cbpf
COMMENT "Raw cross-border physical flow files (DE)"
AS SELECT
  *,
  _metadata.file_path AS source_file,
  current_timestamp() AS ingested_at
FROM read_files('${raw_path}/cbpf/*/*.json', format => 'json');