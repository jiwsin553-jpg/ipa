"""Choose the newest installed iOS runtime with an available iPhone."""

import json
import re
import sys

with open(sys.argv[1], encoding="utf-8") as file:
    devices = json.load(file)["devices"]

versions = [key for key in devices if re.search(r"\.iOS-\d+", key)]
versions.sort(key=lambda key: tuple(map(int, re.findall(r"\d+", key))), reverse=True)
for runtime in versions:
    for device in devices[runtime]:
        if device.get("isAvailable") and device["name"].startswith("iPhone"):
            print(device["udid"])
            raise SystemExit(0)
raise SystemExit("Nenhum simulador iPhone disponível neste runner.")
