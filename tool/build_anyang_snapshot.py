"""Prepare the app's public-data preview from local official source downloads."""
import argparse
from collections import Counter
from html.parser import HTMLParser
import json
from pathlib import Path
from xml.etree import ElementTree

# This viewport covers the address in Anyang 7-dong and reaches Anyang 6-dong.
WEST, SOUTH, EAST, NORTH = 126.925, 37.383, 126.945, 37.405


class ChildcareTable(HTMLParser):
    def __init__(self):
        super().__init__()
        self.rows = []
        self.row = None
        self.cell = None

    def handle_starttag(self, tag, attrs):
        if tag == "tr":
            self.row = []
        elif tag in ("td", "th") and self.row is not None:
            self.cell = []

    def handle_data(self, data):
        if self.cell is not None:
            self.cell.append(data)

    def handle_endtag(self, tag):
        if tag in ("td", "th") and self.cell is not None:
            self.row.append(" ".join("".join(self.cell).split()))
            self.cell = None
        elif tag == "tr" and self.row is not None:
            self.rows.append(self.row)
            self.row = None


def source_rows(path, daycare):
    if daycare:
        table = ChildcareTable()
        table.feed(path.read_text(encoding="utf-8"))
        header = next(row for row in table.rows if "어린이집명" in row)
        return [dict(zip(header, row)) for row in table.rows
                if len(row) == len(header) and row[0].isdigit()]
    data = json.loads(path.read_text(encoding="utf-8-sig"))
    return [dict(zip(data["header"], row)) for row in data["body"]]


def nearby_records(rows, daycare):
    counts = Counter()
    result = []
    seen = set()
    for row in rows:
        address = " ".join(row["주소"].split())
        if "안양시 만안구" not in address:
            continue
        counts["district"] += 1
        try:
            lat, lon = float(row["위도"]), float(row["경도"])
        except (TypeError, ValueError):
            continue
        if not (33 <= lat <= 39 and 124 <= lon <= 132):
            continue
        counts["valid_coordinates"] += 1
        if not (SOUTH < lat < NORTH and WEST < lon < EAST):
            continue
        counts["in_viewport"] += 1
        status = row.get("운영현황", "")
        if daycare and status not in {"정상", "재개"}:
            counts["not_operating"] += 1
            continue
        name = row["어린이집명" if daycare else "유치원명"].strip()
        key = name, address
        if key in seen:
            counts["duplicates"] += 1
            continue
        seen.add(key)
        result.append({
            "name": name,
            "address": address,
            "type": "daycare" if daycare else "kindergarten",
            "latitude": lat,
            "longitude": lon,
            "operator": row["어린이집유형구분" if daycare else "설립유형"].strip(),
            "status": status,
            "transport": row.get("통학차량운영여부", ""),
        })
    counts["included"] = len(result)
    if not counts["district"]:
        raise ValueError("The source contains no Manan-gu records")
    return sorted(result, key=lambda record: (record["name"], record["address"])), counts


def map_geometry(path):
    root = ElementTree.parse(path).getroot()
    nodes = {node.get("id"): (float(node.get("lon")), float(node.get("lat")))
             for node in root.findall("node")}
    layers = {name: [] for name in ("green", "water", "river", "local", "main")}
    for way in root.findall("way"):
        tags = {tag.get("k"): tag.get("v") for tag in way.findall("tag")}
        refs = [node.get("ref") for node in way.findall("nd")]
        if len(refs) < 2 or any(ref not in nodes for ref in refs):
            continue
        points = [nodes[ref] for ref in refs]
        if not any(WEST <= lon <= EAST and SOUTH <= lat <= NORTH for lon, lat in points):
            continue
        layer = None
        if tags.get("waterway") in {"river", "stream"}:
            layer = "river"
        elif tags.get("highway") in {"primary", "secondary", "tertiary", "trunk", "primary_link", "secondary_link"}:
            layer = "main"
        elif tags.get("highway") in {"residential", "living_street", "unclassified", "service"}:
            layer = "local"
        elif refs[0] == refs[-1]:
            if tags.get("natural") == "water" or tags.get("waterway") == "riverbank":
                layer = "water"
            elif tags.get("leisure") == "park" or tags.get("landuse") in {"forest", "grass", "recreation_ground"}:
                layer = "green"
        if layer:
            layers[layer].append([round(value, 6) for point in points for value in point])
    if not layers["main"] or not layers["local"]:
        raise ValueError("The source contains no roads for the viewport")
    return {"bounds": [WEST, SOUTH, EAST, NORTH], "layers": layers}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kindergarten", type=Path)
    parser.add_argument("daycare", type=Path)
    parser.add_argument("osm", type=Path)
    parser.add_argument("--output", type=Path, default=Path("assets"))
    args = parser.parse_args()
    records = []
    for path, daycare in ((args.kindergarten, False), (args.daycare, True)):
        nearby, counts = nearby_records(source_rows(path, daycare), daycare)
        records.extend(nearby)
        print(("daycare" if daycare else "kindergarten"), dict(counts))
    geometry = map_geometry(args.osm)
    args.output.mkdir(parents=True, exist_ok=True)
    for name, data in (("anyang_institutions.json", records), ("anyang_osm.json", geometry)):
        (args.output / name).write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
