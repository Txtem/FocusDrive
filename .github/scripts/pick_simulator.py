"""Wählt ein iPhone-Simulatorgerät, dessen iOS-Version zum installierten SDK passt.

Gibt die UDID auf stdout aus, Name und Version auf stderr.
"""
import json
import re
import subprocess
import sys


def version_tuple(text):
    return tuple(int(part) for part in re.findall(r"\d+", text))


sdk = version_tuple(
    subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"], text=True).strip()
)
data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"], text=True))

candidates = []
for runtime, devices in data["devices"].items():
    match = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not match:
        continue
    version = (int(match.group(1)), int(match.group(2)))
    if version[:2] > sdk[:2]:
        continue
    for device in devices:
        if device.get("isAvailable", True) and device["name"].startswith("iPhone"):
            # Bevorzugt: neueste passende iOS-Version, dann ein Gerät ohne "Plus/Max/SE"
            plain = not re.search(r"Plus|Max|SE|mini|Air|e$", device["name"])
            candidates.append((version, plain, device["name"], device["udid"]))

if not candidates:
    sys.exit("Kein passender iPhone-Simulator gefunden")

candidates.sort(key=lambda c: (c[0], c[1], c[2]))
version, _, name, udid = candidates[-1]
print(f"Simulator: {name} (iOS {version[0]}.{version[1]}), SDK {'.'.join(map(str, sdk))}", file=sys.stderr)
print(udid)
