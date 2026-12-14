-- Silver layer: clean, typed, one row per area, series and delivery period.

-- ===== PRICES =====
CREATE TEMPORARY VIEW price_rows AS
SELECT
  regexp_extract(source_file, '/price/([^/]+)/', 1)        AS area,
  timestamp_seconds(r.ts_sec)                                AS delivery_start_utc,
  r.price_val                                                AS price,
  source_file,
  ingested_at,
  source_file RLIKE '[0-9]{4}-[0-9]{2}-[0-9]{2}[.]json$'    AS from_daily_file
FROM practice_cat_stag.dev_jishan900_pwr_mkt.bronze_price
LATERAL VIEW inline(arrays_zip(unix_seconds, price)) r AS ts_sec, price_val;

CREATE OR REFRESH MATERIALIZED VIEW silver_price (
  CONSTRAINT price_not_null EXPECT (price_eur_mwh IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT price_in_market_limits EXPECT (price_eur_mwh BETWEEN -500 AND 5000)
)
COMMENT "Day-ahead prices: one row per area and delivery period (UTC + local time)"
AS SELECT
  area,
  delivery_start_utc,
  from_utc_timestamp(delivery_start_utc, 'Europe/Berlin')           AS delivery_start_local,
  to_date(from_utc_timestamp(delivery_start_utc, 'Europe/Berlin'))  AS delivery_date_local,
  CASE WHEN delivery_start_utc >= TIMESTAMP '2025-09-30 22:00:00'
       THEN 15 ELSE 60 END                                           AS product_minutes,
  CAST(price AS DECIMAL(10, 2))                                      AS price_eur_mwh,
  source_file,
  ingested_at
FROM price_rows
QUALIFY row_number() OVER (
  PARTITION BY area, delivery_start_utc
  ORDER BY price IS NOT NULL DESC, from_daily_file DESC, ingested_at DESC
) = 1;

CREATE OR REFRESH MATERIALIZED VIEW quarantine_price
COMMENT "Price rows with a missing price, kept for investigation"
AS SELECT * FROM price_rows WHERE price IS NULL;

-- ===== GENERATION BY FUEL + LOAD =====
-- Each file has one time list and many series (one per fuel); pos links value to time
CREATE TEMPORARY VIEW generation_rows AS
SELECT
  upper(regexp_extract(b.source_file, '/public_power/([^/]+)/', 1))  AS area,
  s.series.name                                                       AS series_name,
  timestamp_seconds(b.unix_seconds[v.pos])                            AS interval_start_utc,
  v.val                                                               AS value,
  b.source_file,
  b.ingested_at,
  b.source_file RLIKE '[0-9]{4}-[0-9]{2}-[0-9]{2}[.]json$'           AS from_daily_file
FROM practice_cat_stag.dev_jishan900_pwr_mkt.bronze_public_power b
LATERAL VIEW explode(b.production_types) s AS series
LATERAL VIEW posexplode(s.series.data) v AS pos, val;

CREATE OR REFRESH MATERIALIZED VIEW silver_generation (
  CONSTRAINT value_not_null EXPECT (value IS NOT NULL) ON VIOLATION DROP ROW
)
COMMENT "Generation by fuel, load and shares: one row per area, series and interval"
AS SELECT
  area,
  series_name,
  CASE WHEN lower(series_name) LIKE '%share%' THEN '%' ELSE 'MW' END  AS unit,
  interval_start_utc,
  from_utc_timestamp(interval_start_utc, 'Europe/Berlin')             AS interval_start_local,
  CAST(value AS DECIMAL(12, 2))                                        AS value,
  source_file,
  ingested_at
FROM generation_rows
QUALIFY row_number() OVER (
  PARTITION BY area, series_name, interval_start_utc
  ORDER BY value IS NOT NULL DESC, from_daily_file DESC, ingested_at DESC
) = 1;

-- ===== CROSS-BORDER PHYSICAL FLOWS (DE) =====
CREATE TEMPORARY VIEW flow_rows AS
SELECT
  upper(regexp_extract(b.source_file, '/cbpf/([^/]+)/', 1))  AS area,
  c.neighbour.name                                           AS neighbour,
  timestamp_seconds(b.unix_seconds[v.pos])                   AS interval_start_utc,
  v.val                                                      AS flow,
  b.source_file,
  b.ingested_at,
  b.source_file RLIKE '[0-9]{4}-[0-9]{2}-[0-9]{2}[.]json$'  AS from_daily_file
FROM practice_cat_stag.dev_jishan900_pwr_mkt.bronze_cbpf b
LATERAL VIEW explode(b.countries) c AS neighbour
LATERAL VIEW posexplode(c.neighbour.data) v AS pos, val;

CREATE OR REFRESH MATERIALIZED VIEW silver_flow (
  CONSTRAINT flow_not_null EXPECT (flow_gw IS NOT NULL) ON VIOLATION DROP ROW
)
COMMENT "Cross-border physical flows of Germany per neighbour and interval (GW)"
AS SELECT
  area,
  neighbour,
  interval_start_utc,
  from_utc_timestamp(interval_start_utc, 'Europe/Berlin')  AS interval_start_local,
  CAST(flow AS DECIMAL(10, 3))                              AS flow_gw,
  source_file,
  ingested_at
FROM flow_rows
QUALIFY row_number() OVER (
  PARTITION BY area, neighbour, interval_start_utc
  ORDER BY flow IS NOT NULL DESC, from_daily_file DESC, ingested_at DESC
) = 1;