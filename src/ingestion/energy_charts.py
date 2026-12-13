import json
import os

import requests


def fetch(endpoint, params):
    url = "https://api.energy-charts.info/" + endpoint
    response = requests.get(url, params=params, timeout=60)   # ask the API
    return response.json()                                    # answer -> dictionary


def save(data, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)   # create folders if missing
    with open(path, "w") as f:                          # open the file for writing
        json.dump(data, f)                              # write the dictionary into the file


data = fetch("price", {"bzn": "DE-LU", "start": "2025-12-10", "end": "2025-12-10"})
print(len(data["unix_seconds"]))
save(data, "data/raw/price/DE-LU/2025-12-10.json")
