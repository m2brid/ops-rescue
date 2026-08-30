#!/usr/bin/env python3
"""Fetch pycdlib (pure-python, no deps) from PyPI and extract it locally."""
import json
import os
import sys
import urllib.request
import zipfile

TARGET = r"C:\Users\wexp4\Desktop\OH-WorkSpace\ops-rescue\pylibs"
os.makedirs(TARGET, exist_ok=True)

data = json.load(urllib.request.urlopen("https://pypi.org/pypi/pycdlib/json", timeout=60))
wheels = [u for u in data["urls"] if u["filename"].endswith(".whl")]
if not wheels:
    sys.exit("no wheel found")
url = wheels[0]["url"]
wheel_path = os.path.join(TARGET, wheels[0]["filename"])
print("downloading", wheels[0]["filename"])
urllib.request.urlretrieve(url, wheel_path)
print("downloaded", os.path.getsize(wheel_path), "bytes")

with zipfile.ZipFile(wheel_path) as z:
    z.extractall(TARGET)
print("extracted to", TARGET)

sys.path.insert(0, TARGET)
import pycdlib
print("pycdlib OK", pycdlib.__version__)
