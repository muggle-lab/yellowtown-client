"""Run with Python + Shapely 2 and HangJeongDong_ver20261001.geojson.
Source https://github.com/vuski/admdongkor/tree/master/ver20261001
SGIS (공공누리 제1유형), vuski/admdongkor CC BY 4.0. Merge, project and simplify.
"""
import json
import re
import sys
from itertools import combinations
from pathlib import Path

from shapely import get_parts, union_all, line_merge
from shapely.affinity import affine_transform
from shapely.algorithms.polylabel import polylabel
from shapely.geometry import shape

root = Path(__file__).resolve().parents[1]
sql = (root/'supabase/migrations/20261211114800_communities.sql').read_text()
names = dict(re.findall(r"\('(\d{5})','\d\d','[^']+','([^']+)'\)", sql))
links = {i: (g, n) for i, g, n in re.findall(r"\('(\d{5})','(\d{5})','([^']+)'\)", sql)}
parts = {}
for feature in json.loads(Path(sys.argv[1]).read_text())['features']:
    code = feature['properties']['sgg']
    parts.setdefault(code, []).append(shape(feature['geometry']).buffer(0))
assert set(parts) == set(links) | (names.keys() - {g for g, n in links.values()})

def coords(line):
    return [round(v) for xy in line.simplify(2).coords for v in xy]

groups = {}
for code, items in sorted(parts.items()):
    group, label = links.get(code, (code, names.get(code, '').split(' ')[-1]))
    area = affine_transform(union_all(items), [8000, 0, 0, -10000, -992000, 390000])
    point = polylabel(max(get_parts(area), key=lambda p: p.area), 10)
    groups.setdefault(group, []).append((area, [label, round(point.x), round(point.y)]))

result = {}
for key, districts in groups.items():
    areas, labels = zip(*districts)
    merged = union_all(areas)
    # Keep holes attached to their outer ring for Naver polygon overlays.
    polygons = sorted((p for p in get_parts(merged) if p.area > 2),
                      key=lambda p: -p.area)
    rings = [[coords(p.exterior), *map(coords, p.interiors)] for p in polygons]
    overview = [[coords(q.exterior), *map(coords, q.interiors)]
                for p in polygons if p.area > 1600 or p is polygons[0]
                for q in [p.simplify(32)]]
    borders = [coords(line) for a, b in combinations(areas, 2)
               for line in get_parts(line_merge(a.boundary.intersection(b.boundary)))
               if line.geom_type == 'LineString']
    # Use an interior point of the largest connected land area, even for islands.
    center = polylabel(polygons[0], 10)
    result[key] = dict(name=names[key], center=[round(center.x), round(center.y)], labels=labels, polygons=rings, overview=overview, borders=borders)
assert result.keys() == names.keys()
(root/'assets/community_map.json').write_text(json.dumps(result, ensure_ascii=False, separators=(',', ':')))
