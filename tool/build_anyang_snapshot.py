"""Refresh the Manan-gu kindergarten catalog from the Ministry of Education API."""
import argparse
import json
import os
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.error import URLError
from urllib.parse import urlencode
from urllib.request import urlopen
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[1]
WEST, SOUTH, EAST, NORTH = 126.893, 37.371, 126.948, 37.435


def api_key():
    key = os.getenv("KINDER_API_KEY")
    if not key:
        config = ROOT / ".env.local"
        if config.exists():
            key = next((line.partition("=")[2].strip().strip(chr(34) + chr(39))
                        for line in config.read_text().splitlines()
                        if line.startswith("KINDER_API_KEY=")), "")
    if not key:
        raise SystemExit("KINDER_API_KEY 설정이 필요합니다.")
    return key


def fetch(key, endpoint, timing):
    page = 1
    while True:
        query = urlencode(dict(key=key, sidoCode=41, sggCode=41171, timing=timing,
                               currentPage=page, pageCnt=100))
        try:
            with urlopen(f"https://e-childschoolinfo.moe.go.kr/api/notice/{endpoint}.do?" + query,
                         timeout=30) as response:
                data = json.load(response)
        except (URLError, TimeoutError, ValueError):
            raise SystemExit(f"{endpoint} 응답을 읽을 수 없습니다.") from None
        rows = data.get("kinderInfo")
        if data.get("status") != "SUCCESS" or not isinstance(rows, list):
            raise SystemExit(f"{endpoint} 조회 실패")
        yield from rows
        if len(rows) < 100:
            return
        page += 1


GROUPS = [
    ("만 3세", "ag3fpcnt", "clcnt3", "ppcnt3"),
    ("만 4세", "ag4fpcnt", "clcnt4", "ppcnt4"),
    ("만 5세", "ag5fpcnt", "clcnt5", "ppcnt5"),
    ("혼합", "mixfpcnt", "mixclcnt", "mixppcnt"),
    ("특수", "spcnfpcnt", "shclcnt", "shppcnt"),
]


def enrollment(row):
    def number(key):
        value = str(row.get(key, "")).strip()
        return int(value) if value.isdigit() else None
    return dict(capacity=number("prmstfcnt"), groups=[
        dict(label=label, capacity=number(cap), classes=number(classes), children=number(children))
        for label, cap, classes, children in GROUPS])


def collect(timing):
    key = api_key()
    records = {}
    for row in fetch(key, "basicInfo2", timing):
        code = str(row.get("kindercode") or "").strip()
        if not code or code in records or str(row["pbnttmng"]) != timing:
            raise ValueError("기관코드 또는 공시차수 검증 실패")
        try:
            lat, lon = float(row["lttdcdnt"]), float(row["lngtcdnt"])
            if not (33 <= lat <= 39 and 124 <= lon <= 132):
                lat = lon = None
        except (TypeError, ValueError, KeyError):
            lat = lon = None
        records[code] = dict(kindercode=code, name=row["kindername"].strip(),
                             address=row["addr"].strip(), operator=row["establish"],
                             hours=row.get("opertime") or "", timing=timing,
                             latitude=lat, longitude=lon)
        records[code].update(enrollment=enrollment(row), phone=row.get("telno") or "",
                             basic={label: row[field] for field, label in {
                                 "hpaddr":"홈페이지", "edate":"설립일", "odate":"개원일",
                                 "faxno":"팩스", "officeedu":"교육청", "subofficeedu":"교육지원청",
                                 "rppnname":"대표자", "ldgrname":"원장", "rpstyn":"직무대리 여부"
                             }.items() if row.get(field)}, disclosures={})
    previous = f"{int(timing[:4])-1}2" if timing.endswith("1") else timing[:4]+"1"
    for row in fetch(key, "basicInfo2", previous):
        code = row.get("kindercode")
        if code in records and str(row.get("pbnttmng")) == previous:
            records[code]["previous"] = dict(timing=previous, **enrollment(row))
    schema = json.loads((ROOT / "tool/disclosure_fields.json").read_text())
    metadata = {"kindercode","officeedu","subofficeedu","kindername","establish","estb_pt","pbnttmng"}
    for endpoint, definition in schema.items():
        for period in (timing, previous):
            missing = {code for code, record in records.items() if endpoint not in record["disclosures"]}
            if not missing:
                break
            for row in fetch(key, endpoint, period):
                row = {k.lower(): v for k, v in row.items()}
                record = records.get(row.get("kindercode"))
                if row.get("kindercode") not in missing or record is None or str(row.get("pbnttmng")) != period:
                    continue
                fields = {label: str(row[k]).strip() for k, label in definition["fields"].items()
                          if k not in metadata and row.get(k) is not None and str(row[k]).strip()}
                if fields:
                    record["disclosures"].setdefault(endpoint, []).append(dict(공시차수=period, **fields))
    if not records:
        raise ValueError("빈 응답으로 기존 목록을 교체할 수 없습니다.")
    return sorted(records.values(), key=lambda record: record["name"])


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


def write_asset(name, data):
    target = ROOT / "assets" / name
    with NamedTemporaryFile("w", encoding="utf-8", dir=target.parent, delete=False) as output:
        json.dump(data, output, ensure_ascii=False, separators=(",", ":"))
        output.write("\n")
    Path(output.name).replace(target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--timing", default="20262")
    parser.add_argument("--osm", type=Path, help="선택적으로 배경 지도 XML도 갱신")
    args = parser.parse_args()
    records = collect(args.timing)
    if args.osm:
        write_asset("anyang_osm.json", map_geometry(args.osm))
    write_asset("anyang_institutions.json", records)
    print(f"유치원 {len(records)}곳 저장")
