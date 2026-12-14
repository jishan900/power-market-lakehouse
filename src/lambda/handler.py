import json
import os
import time
import urllib.parse
import urllib.request
from datetime import date, timedelta

import boto3

"""AWS Lambda function for collecting electricity market data.

Goal:
    Automatically retrieve day-ahead prices, public electricity generation,
    and cross-border physical flows from the Energy-Charts API.

Process:
    - Fetch data for selected European countries and market areas.
    - Retrieve data for the previous day.
    - Store raw JSON responses in Amazon S3.
    - Respect API rate limits between requests.

Returns:
    A list of S3 object keys containing the successfully stored raw data.
"""


BASE_URL = "https://api.energy-charts.info/"
BUCKET = os.environ["BUCKET"]         
SOURCES = [
    ("price", "bzn", ["DE-LU", "FR", "NL"]),
    ("public_power", "country", ["de", "fr", "nl"]),
    ("cbpf", "country", ["de"]),
]
s3 = boto3.client("s3")


def fetch(endpoint, params):
    url = BASE_URL + endpoint + "?" + urllib.parse.urlencode(params)
    with urllib.request.urlopen(url, timeout=60) as response:   
        return json.loads(response.read())


def lambda_handler(event, context):
    today = date.today()                                  # Lambda runs in UTC
    start = (today - timedelta(days=1)).isoformat()       
    saved = []
    for endpoint, param_name, areas in SOURCES:
        for area in areas:
            data = fetch(endpoint, {param_name: area, "start": start, "end": today.isoformat()})
            key = f"raw/{endpoint}/{area}/{today.isoformat()}.json"
            s3.put_object(Bucket=BUCKET, Key=key, Body=json.dumps(data))
            saved.append(key)
            time.sleep(31)                                # API limit: 2 calls/min
    return {"saved": saved}
