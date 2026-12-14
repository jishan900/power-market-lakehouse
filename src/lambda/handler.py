"""AWS Lambda: fetch the latest Energy-Charts data every hour and save it to S3.
One file per area and day: raw/<endpoint>/<area>/<YYYY-MM-DD>.json
"""
import json
import os
import time
import urllib.parse
import urllib.request
from datetime import date, timedelta
import boto3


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
