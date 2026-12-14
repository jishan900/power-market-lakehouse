# Databricks notebook source
# MAGIC %md
# MAGIC # Train a DE-LU day-ahead price model
# MAGIC Features: hour, weekday, month, load, wind, solar (GW), gas price, price last week. Target: price (EUR/MWh).

# COMMAND ----------

# MAGIC %pip install -q mlflow scikit-learn

# COMMAND ----------

dbutils.library.restartPython()

# COMMAND ----------

import mlflow
import pandas as pd
from mlflow import MlflowClient
from mlflow.models import infer_signature
from sklearn.ensemble import HistGradientBoostingRegressor
from sklearn.metrics import mean_absolute_error


"""Train and register a DE-LU day-ahead electricity price forecasting model.

Goal:
    Predict hourly electricity prices (EUR/MWh) using market fundamentals
    and historical prices.

Process:
    - Load and prepare hourly market data from Gold tables.
    - Engineer time-based and lag features.
    - Split data chronologically into training and test sets.
    - Train a HistGradientBoostingRegressor and compare it with a baseline.
    - Track parameters and metrics using MLflow.
    - Register the model in Unity Catalog and assign the champion alias.

Returns:
    A registered forecasting model, evaluation metrics (MAE),
    and the latest champion model version for deployment.
"""


# Catalog and schema come from the job, so the same notebook works in dev, staging and prod
dbutils.widgets.text("catalog", "practice_cat_stag")
dbutils.widgets.text("schema", "dev_jishan900_pwr_mkt")
CATALOG = dbutils.widgets.get("catalog")
SCHEMA = dbutils.widgets.get("schema")
MODEL_NAME = f"{CATALOG}.{SCHEMA}.price_model"
FEATURES = ["hour_of_day", "day_of_week", "month", "load_gw", "wind_gw", "solar_gw",
            "gas_usd_mmbtu", "price_last_week"]

mlflow.set_registry_uri("databricks-uc")

# COMMAND ----------

# Hourly DE-LU data from gold, joined to the daily table for the gas price (as-of month)
df = spark.sql(f"""
  SELECT f.hour_utc,
         hour(f.hour_local)      AS hour_of_day,
         dayofweek(f.hour_local) AS day_of_week,
         month(f.hour_local)     AS month,
         CAST(f.load_mw AS DOUBLE) / 1000 AS load_gw,
         CAST(f.wind_onshore_mw + COALESCE(f.wind_offshore_mw, 0) AS DOUBLE) / 1000 AS wind_gw,
         CAST(f.solar_mw AS DOUBLE) / 1000 AS solar_gw,
         CAST(d.gas_usd_mmbtu AS DOUBLE) AS gas_usd_mmbtu,
         CAST(f.price_eur_mwh AS DOUBLE) AS price
  FROM {CATALOG}.{SCHEMA}.fact_market_hourly f
  JOIN {CATALOG}.{SCHEMA}.gold_daily_market d
    ON d.area = f.area AND d.date_key = f.date_key
  WHERE f.area = 'DE-LU'
    AND f.hour_utc >= '2021-01-01'
    AND f.load_mw IS NOT NULL AND f.wind_onshore_mw IS NOT NULL AND f.solar_mw IS NOT NULL
    AND d.gas_usd_mmbtu IS NOT NULL
""").toPandas().sort_values("hour_utc").reset_index(drop=True)

# Price at the same hour one week earlier: a feature and also the baseline
df["price_last_week"] = df["price"].shift(168)
df = df.dropna(subset=["price_last_week"])

# Time-based split: the last 90 days are the test set (never shuffle time series)
cutoff = df["hour_utc"].max() - pd.Timedelta(days=90)
train = df[df["hour_utc"] < cutoff]
test = df[df["hour_utc"] >= cutoff]
print(f"train rows {len(train)}, test rows {len(test)}")

# COMMAND ----------

user = spark.sql("SELECT current_user()").first()[0]
mlflow.set_experiment(f"/Users/{user}/pwr_price_model")

with mlflow.start_run(run_name="hgb_de_lu_gas"):
    model = HistGradientBoostingRegressor(max_iter=300, learning_rate=0.05, random_state=42)
    model.fit(train[FEATURES], train["price"])

    mae_model = mean_absolute_error(test["price"], model.predict(test[FEATURES]))
    mae_baseline = mean_absolute_error(test["price"], test["price_last_week"])

    mlflow.log_params({"model": "HistGradientBoostingRegressor", "max_iter": 300,
                       "learning_rate": 0.05, "train_from": "2021-01-01", "test_days": 90,
                       "features": ",".join(FEATURES)})
    mlflow.log_metrics({"mae_test": mae_model, "mae_baseline_last_week": mae_baseline})

    signature = infer_signature(train[FEATURES], model.predict(train[FEATURES]))
    mlflow.sklearn.log_model(model, artifact_path="model", signature=signature,
                             input_example=train[FEATURES].head(3),
                             registered_model_name=MODEL_NAME)

# COMMAND ----------

# Mark the newest version as "champion" (the serving endpoint uses this alias)
client = MlflowClient()
latest = max(int(v.version) for v in client.search_model_versions(f"name='{MODEL_NAME}'"))
client.set_registered_model_alias(MODEL_NAME, "champion", latest)
print(f"MAE model {mae_model:.1f} EUR/MWh vs baseline {mae_baseline:.1f} EUR/MWh")
print(f"Registered {MODEL_NAME} version {latest} as champion")