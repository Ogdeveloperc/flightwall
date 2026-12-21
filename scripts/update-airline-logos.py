#!/usr/bin/env python3
"""Refresh the bundled Wikimedia logo index from source metadata."""
import argparse
import collections
import json
import re
import time
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AGENT = "Flightwall/0.1 (personal macOS flight display; airline logo index)"
QUERY = """SELECT DISTINCT ?entity ?icao ?iata ?logo WHERE {
  ?entity wdt:P230 ?icao; wdt:P154 ?logo.
  FILTER NOT EXISTS { ?entity wdt:P576 ?ended }
  OPTIONAL { ?entity wdt:P229 ?iata }
}"""


def fetch(url, params, accept="application/json"):
    request = urllib.request.Request(
        url + "?" + urllib.parse.urlencode(params),
        headers={"User-Agent": AGENT, "Accept": accept},
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def field(row, key):
    return row.get(key, {}).get("value", "")


def inspect_files(titles):
    accepted = {}
    for offset in range(0, len(titles), 50):
        chunk = titles[offset:offset + 50]
        pages = fetch("https://commons.wikimedia.org/w/api.php", {
            "action": "query", "format": "json", "formatversion": 2,
            "prop": "imageinfo", "iiprop": "url|mime|extmetadata", "iiurlwidth": 250,
            "iiextmetadatafilter": "LicenseShortName|Copyrighted|Categories",
            "titles": "|".join(chunk),
        })["query"]["pages"]
        for page in pages:
            if not page.get("imageinfo"):
                continue
            info = page["imageinfo"][0]
            metadata = info.get("extmetadata", {})
            license_name = field(metadata, "LicenseShortName")
            categories = set(field(metadata, "Categories").split("|"))
            if any("deletion request" in value.lower() for value in categories):
                continue
            if license_name == "Public domain":
                if "PD textlogo" not in categories or field(metadata, "Copyrighted").lower() != "false":
                    continue
            elif license_name not in {"CC0", "CC0 1.0"}:
                continue
            image = info.get("thumburl") or info.get("url", "")
            parsed = urllib.parse.urlsplit(image)
            if (parsed.scheme != "https" or parsed.hostname not in {"upload.wikimedia.org", "thumb.wikimedia.org"}
                    or not parsed.path.lower().endswith((".png", ".jpg", ".jpeg"))):
                continue
            accepted[page["title"]] = {
                "thumbnail": image, "source": info["descriptionurl"], "license": license_name
            }
        if offset + 50 < len(titles):
            time.sleep(0.5)
    return accepted


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--wikidata-json", type=Path, help="Use a saved response to the query above.")
    args = parser.parse_args()
    if args.wikidata_json:
        data = json.loads(args.wikidata_json.read_text())
    else:
        data = fetch("https://query-next.wikidata.org/sparql", {"query": QUERY, "timeout": "20s"},
                     "application/sparql-results+json")
    rows = collections.defaultdict(set)
    iata_owners = collections.defaultdict(set)
    for item in data["results"]["bindings"]:
        icao, iata = field(item, "icao"), field(item, "iata")
        path = urllib.parse.urlsplit(field(item, "logo")).path
        if not re.fullmatch(r"[A-Z]{3}", icao) or "/Special:FilePath/" not in path:
            continue
        title = "File:" + urllib.parse.unquote(path.split("/Special:FilePath/", 1)[1]).replace("_", " ")
        entity = field(item, "entity")
        if re.fullmatch(r"[A-Z0-9]{2}", iata):
            iata_owners[iata].add(entity)
        rows[icao].add((entity, iata, title))
    titles = sorted({title for rows_for_code in rows.values() for _, _, title in rows_for_code})
    accepted = inspect_files(titles)
    catalog = []
    for icao, choices in sorted(rows.items()):
        if len({entity for entity, _, _ in choices}) != 1:
            continue
        choices = {choice for choice in choices if choice[2] in accepted}
        if len({title for _, _, title in choices}) != 1:
            continue
        _, _, title = min(choices)
        entry = dict(icao=icao, **accepted[title])
        iata_codes = {iata for _, iata, _ in choices if len(iata_owners[iata]) == 1}
        if len(iata_codes) == 1:
            entry["iata"] = next(iter(iata_codes))
        catalog.append(entry)
    if not catalog:
        raise RuntimeError("No verified logo records received")
    path = ROOT / "Sources/Flightwall/AirlineLogos/commons.json"
    path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n")
    print(f"{len(catalog)} verified Wikimedia logo entries from {len(titles)} files.")


if __name__ == "__main__":
    main()
