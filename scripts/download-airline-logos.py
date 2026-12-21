#!/usr/bin/env python3
"""Download the verified Wikimedia logo previews listed in commons.json."""
import json
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FOLDER = ROOT / "Sources/Flightwall/AirlineLogos"
AGENT = "Flightwall/0.1 (personal macOS flight display; airline logo download)"


def download(url, target):
    request = urllib.request.Request(url, headers={"User-Agent": AGENT})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                target.write_bytes(response.read())
            return True
        except Exception as error:  # noqa: BLE001
            wait = 5 * (attempt + 1)
            print(f"  retry {target.name} in {wait}s: {error}")
            time.sleep(wait)
    return False


def main():
    catalog = json.loads((FOLDER / "commons.json").read_text())
    failed = []
    for entry in catalog:
        icao, url = entry["icao"], entry["thumbnail"]
        path = url.split("?", 1)[0].lower()
        extension = "jpg" if path.endswith((".jpg", ".jpeg")) else "png"
        target = FOLDER / f"{icao}.{extension}"
        if target.exists() or (FOLDER / f"{icao}.png").exists():
            continue
        if not download(url, target):
            failed.append(icao)
        time.sleep(0.4)
    notices = ROOT / "ThirdPartyNotices.txt"
    text = notices.read_text()
    marker = "\nAirline identification artwork"
    head = text.split(marker)[0].rstrip("\n")
    lines = [
        head, "", "Airline identification artwork", "",
        "Wikimedia Commons lists the following files as public domain text logos or CC0.",
        "Flightwall uses the previews to identify the airlines. The marks belong",
        "to their respective owners.", "",
    ]
    for entry in catalog:
        if (FOLDER / f"{entry['icao']}.png").exists() or (FOLDER / f"{entry['icao']}.jpg").exists():
            lines.append(f"{entry['icao']} — {entry['license']} — {entry['source']}")
    notices.write_text("\n".join(lines) + "\n")
    print(f"{len(catalog) - len(failed)} logos ready; failed: {failed}")


if __name__ == "__main__":
    main()
