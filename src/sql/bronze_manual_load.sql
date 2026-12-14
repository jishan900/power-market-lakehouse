-- Bronze (manual load via SQL warehouse; pipeline blocked by a 403 on serverless)
CREATE OR REPLACE TABLE practice_cat_stag.dev_jishan900_pwr_mkt.bronze_price
COMMENT 'Raw day-ahead price files (DE-LU, FR, NL)' AS
SELECT *, _metadata.file_path AS source_file, current_timestamp() AS ingested_at
FROM read_files('/Volumes/practice_cat_stag/dev_jishan900_pwr_mkt/raw_files/price/*/*.json', format => 'json');

CREATE OR REPLACE TABLE practice_cat_stag.dev_jishan900_pwr_mkt.bronze_public_power
COMMENT 'Raw generation by fuel and load files (DE, FR, NL)' AS
SELECT *, _metadata.file_path AS source_file, current_timestamp() AS ingested_at
FROM read_files('/Volumes/practice_cat_stag/dev_jishan900_pwr_mkt/raw_files/public_power/*/*.json', format => 'json');

CREATE OR REPLACE TABLE practice_cat_stag.dev_jishan900_pwr_mkt.bronze_cbpf
COMMENT 'Raw cross-border physical flow files (DE)' AS
SELECT *, _metadata.file_path AS source_file, current_timestamp() AS ingested_at
FROM read_files('/Volumes/practice_cat_stag/dev_jishan900_pwr_mkt/raw_files/cbpf/*/*.json', format => 'json');
