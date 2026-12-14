import os

import pandas as pd
import streamlit as st
from databricks.sdk import WorkspaceClient

"""Power Market Lakehouse Streamlit application.

Goal:
    Visualize recent day-ahead electricity prices across market areas
    and predict DE-LU electricity prices using market fundamentals.

Features:
    - Retrieve historical prices from Databricks SQL Warehouse.
    - Display hourly prices for selected periods and market areas.
    - Generate price forecasts using Databricks Model Serving.

Returns:
    Interactive dashboard with historical price charts and predicted
    electricity prices in EUR/MWh.
"""


st.set_page_config(page_title="Power Market Lakehouse", layout="wide")

w = WorkspaceClient()  # signs in as the app's own service principal
ENDPOINT = os.environ["SERVING_ENDPOINT"]
WAREHOUSE_ID = os.environ["WAREHOUSE_ID"]
FACT_TABLE = os.environ["FACT_TABLE"]
DAYS = {1: "Sunday", 2: "Monday", 3: "Tuesday", 4: "Wednesday", 5: "Thursday", 6: "Friday", 7: "Saturday"}


@st.cache_data(ttl=600)
def load_prices(days: int) -> pd.DataFrame:
    """Hourly prices per area for the last N days (plus tomorrow once published)."""
    sql = f"""
        SELECT hour_local, area, CAST(price_eur_mwh AS DOUBLE) AS price
        FROM {FACT_TABLE}
        WHERE hour_utc >= current_timestamp() - INTERVAL {int(days)} DAYS
        ORDER BY hour_local
    """
    res = w.statement_execution.execute_statement(warehouse_id=WAREHOUSE_ID, statement=sql, wait_timeout="50s")
    cols = [c.name for c in res.manifest.schema.columns]
    df = pd.DataFrame(res.result.data_array or [], columns=cols)
    df["price"] = df["price"].astype(float)
    df["hour_local"] = pd.to_datetime(df["hour_local"])
    return df


st.title("Power Market Lakehouse")
tab_prices, tab_forecast = st.tabs(["Market prices", "Price forecast"])

with tab_prices:
    days = st.slider("Days to show", 3, 60, 14)
    prices = load_prices(days)
    st.line_chart(prices.pivot_table(index="hour_local", columns="area", values="price"))
    st.caption("Day-ahead prices in EUR/MWh, Europe/Berlin time. 15-min prices are averaged to the hour.")

with tab_forecast:
    st.write("Expected DE-LU day-ahead price for the fundamentals you choose (model served by Databricks Model Serving).")
    left, right = st.columns(2)
    with left:
        hour = st.slider("Hour of day", 0, 23, 19)
        dow = st.selectbox("Day of week", list(DAYS), index=1, format_func=DAYS.get)
        month = st.slider("Month", 1, 12, 12)
        gas = st.number_input("Gas price (USD/MMBtu)", value=28.6)
    with right:
        load = st.slider("Load (GW)", 35.0, 80.0, 65.0)
        wind = st.slider("Wind (GW)", 0.0, 50.0, 5.0)
        solar = st.slider("Solar (GW)", 0.0, 60.0, 0.0)
        last_week = st.number_input("Price same hour last week (EUR/MWh)", value=250.0)

    if st.button("Forecast price"):
        record = {"hour_of_day": hour, "day_of_week": dow, "month": month, "load_gw": load,
                  "wind_gw": wind, "solar_gw": solar, "gas_usd_mmbtu": gas, "price_last_week": last_week}
        result = w.serving_endpoints.query(name=ENDPOINT, dataframe_records=[record])
        st.metric("Expected price", f"{result.predictions[0]:.1f} EUR/MWh")
        