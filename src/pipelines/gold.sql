-- Gold layer: star schema for analytics (reads the silver tables of this pipeline)

-- Dimension: market areas
CREATE OR REFRESH MATERIALIZED VIEW dim_area
COMMENT 'Bidding zones and the country used for generation and flows' AS
SELECT * FROM VALUES
  ('DE-LU', 'DE', 'Germany-Luxembourg'),
  ('FR',    'FR', 'France'),
  ('NL',    'NL', 'Netherlands')
AS t(area, country_code, area_name);

-- Dimension: calendar of local (Berlin) dates
CREATE OR REFRESH MATERIALIZED VIEW dim_date
COMMENT 'One row per local date' AS
SELECT
  CAST(date_format(d, 'yyyyMMdd') AS INT) AS date_key,
  d AS date,
  year(d) AS year,
  quarter(d) AS quarter,
  month(d) AS month,
  trunc(d, 'MM') AS month_start,
  date_format(d, 'EEE') AS day_name,
  dayofweek(d) IN (1, 7) AS is_weekend
FROM (
  SELECT explode(sequence(min(delivery_date_local), max(delivery_date_local), INTERVAL 1 DAY)) AS d
  FROM silver_price
);

-- Helper: prices averaged to the hour (4 x 15 min or 1 x 60 min)
CREATE TEMPORARY VIEW price_hourly AS
SELECT
  area,
  date_trunc('HOUR', delivery_start_utc) AS hour_utc,
  avg(price_eur_mwh) AS price_eur_mwh,
  count(*) AS n_intervals,
  max(product_minutes) AS product_minutes
FROM silver_price
GROUP BY area, date_trunc('HOUR', delivery_start_utc);

-- Helper: main generation series per hour (MW)
CREATE TEMPORARY VIEW generation_hourly AS
SELECT
  area AS country_code,
  date_trunc('HOUR', interval_start_utc) AS hour_utc,
  avg(CASE WHEN lower(series_name) = 'load' THEN value END) AS load_mw,
  avg(CASE WHEN lower(series_name) = 'residual load' THEN value END) AS residual_load_mw,
  avg(CASE WHEN lower(series_name) = 'solar' THEN value END) AS solar_mw,
  avg(CASE WHEN lower(series_name) = 'wind onshore' THEN value END) AS wind_onshore_mw,
  avg(CASE WHEN lower(series_name) = 'wind offshore' THEN value END) AS wind_offshore_mw
FROM silver_generation
GROUP BY area, date_trunc('HOUR', interval_start_utc);

-- Helper: net import per hour (positive = import). The 'sum' row is excluded to avoid double counting
CREATE TEMPORARY VIEW flow_hourly AS
SELECT
  area AS country_code,
  date_trunc('HOUR', interval_start_utc) AS hour_utc,
  sum(flow_gw) / count(DISTINCT interval_start_utc) AS net_import_gw
FROM silver_flow
WHERE lower(neighbour) <> 'sum'
GROUP BY area, date_trunc('HOUR', interval_start_utc);

-- Fact: one row per area and hour
CREATE OR REFRESH MATERIALIZED VIEW fact_market_hourly (
  CONSTRAINT complete_hour EXPECT (is_complete_hour)
)
COMMENT 'Hourly price and fundamentals per area. 15-min prices are averaged to the hour' AS
SELECT
  p.area,
  CAST(date_format(from_utc_timestamp(p.hour_utc, 'Europe/Berlin'), 'yyyyMMdd') AS INT) AS date_key,
  p.hour_utc,
  from_utc_timestamp(p.hour_utc, 'Europe/Berlin') AS hour_local,
  CAST(p.price_eur_mwh AS DECIMAL(10,2)) AS price_eur_mwh,
  p.product_minutes,
  p.n_intervals * p.product_minutes = 60 AS is_complete_hour,
  CAST(g.load_mw AS DECIMAL(12,2)) AS load_mw,
  CAST(g.residual_load_mw AS DECIMAL(12,2)) AS residual_load_mw,
  CAST(g.solar_mw AS DECIMAL(12,2)) AS solar_mw,
  CAST(g.wind_onshore_mw AS DECIMAL(12,2)) AS wind_onshore_mw,
  CAST(g.wind_offshore_mw AS DECIMAL(12,2)) AS wind_offshore_mw,
  CAST(f.net_import_gw AS DECIMAL(10,3)) AS net_import_gw
FROM price_hourly p
JOIN dim_area a ON p.area = a.area
LEFT JOIN generation_hourly g ON g.country_code = a.country_code AND g.hour_utc = p.hour_utc
LEFT JOIN flow_hourly f ON f.country_code = a.country_code AND f.hour_utc = p.hour_utc;

-- DE-LU minus FR spread, only hours where both prices exist (missing is never treated as 0)
CREATE OR REFRESH MATERIALIZED VIEW gold_spread_de_fr_hourly
COMMENT 'Hourly price spread DE-LU minus FR. Same price = no congestion between the zones' AS
SELECT
  de.hour_utc,
  de.hour_local,
  de.date_key,
  de.price_eur_mwh AS price_de_lu,
  fr.price_eur_mwh AS price_fr,
  de.price_eur_mwh - fr.price_eur_mwh AS spread_eur_mwh,
  abs(de.price_eur_mwh - fr.price_eur_mwh) < 0.01 AS same_price,
  de.net_import_gw AS de_net_import_gw
FROM fact_market_hourly de
JOIN fact_market_hourly fr ON de.hour_utc = fr.hour_utc
WHERE de.area = 'DE-LU' AND fr.area = 'FR';

-- Daily summary with monthly fuel prices (as-of join: latest published month is used)
CREATE OR REFRESH MATERIALIZED VIEW gold_daily_market
COMMENT 'Daily price statistics per area with the latest monthly fuel prices (USD)' AS
WITH fuel_monthly AS (
  SELECT
    month,
    max(CASE WHEN fuel = 'gas_eu' THEN price END) AS gas_usd_mmbtu,
    max(CASE WHEN fuel = 'coal_au' THEN price END) AS coal_usd_t
  FROM practice_cat_stag.dev_jishan900_pwr_mkt.ref_fuel_prices
  GROUP BY month
),
fuel AS (
  SELECT *, lead(month) OVER (ORDER BY month) AS next_month
  FROM fuel_monthly
)
SELECT
  f.area,
  d.date,
  f.date_key,
  CAST(avg(f.price_eur_mwh) AS DECIMAL(10,2)) AS avg_price_eur_mwh,
  min(f.price_eur_mwh) AS min_price_eur_mwh,
  max(f.price_eur_mwh) AS max_price_eur_mwh,
  count_if(f.price_eur_mwh < 0) AS negative_hours,
  count(*) AS hours_with_price,
  fu.month AS fuel_month,
  fu.gas_usd_mmbtu,
  fu.coal_usd_t
FROM fact_market_hourly f
JOIN dim_date d ON f.date_key = d.date_key
LEFT JOIN fuel fu
  ON d.month_start >= fu.month
 AND (fu.next_month IS NULL OR d.month_start < fu.next_month)
GROUP BY f.area, d.date, f.date_key, fu.month, fu.gas_usd_mmbtu, fu.coal_usd_t;