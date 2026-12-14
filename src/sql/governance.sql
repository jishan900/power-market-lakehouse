-- Governance: row-level access, secure view and tags (runs on the SQL warehouse after each refresh)
-- Parameters from the job: :catalog, :schema
USE CATALOG IDENTIFIER(:catalog);
USE SCHEMA IDENTIFIER(:schema);

-- Rule: full-access group sees every area, everyone else only DE-LU
CREATE OR REPLACE FUNCTION area_access(area STRING)
RETURNS BOOLEAN
COMMENT 'Row-level access rule for market areas'
RETURN is_account_group_member('pwr_mkt_full_access') OR area = 'DE-LU';

-- Secure view for analysts: the rule is applied to every query
CREATE OR REPLACE VIEW v_market_hourly
COMMENT 'Hourly market data for analysts, filtered by area_access()' AS
SELECT * FROM fact_market_hourly
WHERE area_access(area);

-- Tags for search and audit
ALTER SCHEMA IDENTIFIER(:schema) SET TAGS ('project' = 'power_market_lakehouse', 'owner_team' = 'data_engineering');
ALTER VIEW v_market_hourly SET TAGS ('layer' = 'gold', 'domain' = 'power_market', 'contains_pii' = 'false');
ALTER TABLE ref_fuel_prices SET TAGS ('layer' = 'reference', 'source' = 'postgres_neon', 'license' = 'fred_public');
ALTER TABLE bronze_price SET TAGS ('layer' = 'bronze', 'source' = 'energy_charts');

-- Column tags: licensed market prices must not be redistributed
ALTER VIEW v_market_hourly ALTER COLUMN price_eur_mwh SET TAGS ('data_classification' = 'licensed');
ALTER TABLE ref_fuel_prices ALTER COLUMN price SET TAGS ('data_classification' = 'licensed');