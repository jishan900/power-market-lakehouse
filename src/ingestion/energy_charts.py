import json
import os
import time
from datetime import date

import requests

"""
- Downloads historical electricity prices, generation, load, and cross-border flows.
- Covers Germany, France, and the Netherlands from 2019 to the current year.
- Skips existing historical files and refreshes current-year data.
- Saves raw API responses as organized JSON files.
- Returns API data as dictionaries; helper functions return dates or None.
"""


BASE_URL = "https://api.energy-charts.info/"
START_YEAR = 2019
END_YEAR = date.today().year


SOURCES = [
    ("price", "bzn", ["DE-LU", "FR", "NL"]),          # day-ahead prices
    ("public_power", "country", ["de", "fr", "nl"]),  # generation by fuel + load
    ("cbpf", "country", ["de"]),                       # cross-border physical flows
]


def fetch(endpoint, params):
    """Call one endpoint and return the answer as a dictionary ({} if refused)."""
    response = requests.get(BASE_URL + endpoint, params=params, timeout=60)
    if response.status_code != 200:
        return {}
    return response.json()


def save(data, path):
    """Save a dictionary as a JSON file, creating folders if needed."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(data, f)


def year_end(year):
    """Last day to ask for: 31 Dec, or today for the current year."""
    if year == date.today().year:
        return date.today().isoformat()
    return f"{year}-12-31"


def backfill():
    for endpoint, param_name, areas in SOURCES:
        for area in areas:
            for year in range(START_YEAR, END_YEAR + 1):
                path = f"data/raw/{endpoint}/{area}/{year}.json"
                if os.path.exists(path) and year != date.today().year:
                    print("skip", path)   
                    continue
                params = {param_name: area, "start": f"{year}-01-01", "end": year_end(year)}
                data = fetch(endpoint, params)
                save(data, path)
                print(endpoint, area, year, len(data.get("unix_seconds", [])))
                time.sleep(31)            # API allows about 2 calls per minute


if __name__ == "__main__": 
    backfill()
