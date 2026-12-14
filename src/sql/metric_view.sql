CREATE OR REPLACE VIEW practice_cat_stag.dev_jishan900_pwr_mkt.pwr_market_metrics
WITH METRICS
LANGUAGE YAML
AS $$
version: 1.1
source: practice_cat_stag.dev_jishan900_pwr_mkt.fact_market_hourly
joins:
  - name: area_dim
    source: practice_cat_stag.dev_jishan900_pwr_mkt.dim_area
    on: source.area = area_dim.area
  - name: date_dim
    source: practice_cat_stag.dev_jishan900_pwr_mkt.dim_date
    on: source.date_key = date_dim.date_key
dimensions:
  - name: area
    expr: area
  - name: area_name
    expr: area_dim.area_name
  - name: date
    expr: date_dim.date
  - name: month
    expr: date_dim.month_start
  - name: year
    expr: CAST(date_dim.year AS STRING)
  - name: hour_of_day
    expr: lpad(CAST(hour(hour_local) AS STRING), 2, '0')
  - name: is_weekend
    expr: date_dim.is_weekend
measures:
  - name: avg_price_eur_mwh
    expr: AVG(price_eur_mwh)
  - name: max_price_eur_mwh
    expr: MAX(price_eur_mwh)
  - name: min_price_eur_mwh
    expr: MIN(price_eur_mwh)
  - name: negative_hours
    expr: COUNT_IF(price_eur_mwh < 0)
  - name: hours
    expr: COUNT(*)
  - name: avg_load_gw
    expr: AVG(load_mw) / 1000
  - name: avg_solar_gw
    expr: AVG(solar_mw) / 1000
  - name: avg_wind_gw
    expr: AVG(wind_onshore_mw + COALESCE(wind_offshore_mw, 0)) / 1000
  - name: avg_net_import_gw
    expr: AVG(net_import_gw)
$$;