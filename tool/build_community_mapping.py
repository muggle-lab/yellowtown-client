"""수집 시군구 목록으로 지역 커뮤니티 매핑 SQL을 만든다.

규칙
- '도 ○○시 ○○구' 형태(일반구)는 상위 시 커뮤니티로 묶는다. 커뮤니티 id는 시 코드.
- 시군구 목록에 따로 있는 상위 시 행(예: 41170 경기도 안양시)도 같은 커뮤니티에 매핑한다.
- 나머지(특별·광역시 자치구, 시·군, 세종)는 시군구 하나가 커뮤니티 하나다.
코드 끝자리로 판단하지 않는다(43745 증평군, 44825 태안군처럼 끝자리가 0이 아닌 군이 있다).

입력은 004 마이그레이션의 시드(기본값) 또는 운영 DB에서 내려받은 CSV(district,province,name)다.
행정구역 변경 대응 절차는 supabase/community-regions.md를 본다.
"""
import argparse
import csv
import re
from collections import OrderedDict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SEED = ROOT / "supabase/migrations/20261206024738_national_kindergarten_sync.sql"


def read_seed(path):
    text = path.read_text(encoding="utf-8")
    block = text.split("insert into private.kindergarten_sync_regions", 1)[1].split(";", 1)[0]
    return re.findall(r"\('(\d{5})','(\d{2})','([^']+)'\)", block)


def read_csv(path):
    with path.open(encoding="utf-8-sig", newline="") as f:
        return [(r["district"], r["province"], r["name"]) for r in csv.DictReader(f)]


def is_general_gu(tokens):
    return len(tokens) == 3 and tokens[1].endswith("시") and tokens[2].endswith("구")


def build(rows):
    cities_with_gu = {}  # (시도, 시) -> 시 코드
    for code, _, name in rows:
        t = name.split(" ")
        if is_general_gu(t):
            cid = code[:4] + "0"
            prev = cities_with_gu.setdefault((t[0], t[1]), cid)
            if prev != cid:
                raise SystemExit(f"같은 시의 구 코드 앞자리가 다릅니다: {name} ({prev}, {cid})")

    communities = {}  # id -> (시도 코드, 짧은 이름, 전체 이름)
    mapping = []  # (district, community_id, label, kind)
    for code, prov, name in sorted(rows):
        t = name.split(" ")
        if is_general_gu(t):
            cid = cities_with_gu[(t[0], t[1])]
            communities.setdefault(cid, (prov, t[1], f"{t[0]} {t[1]}"))
            mapping.append((code, cid, t[2], "gu"))
        elif len(t) == 2 and (t[0], t[1]) in cities_with_gu:
            cid = cities_with_gu[(t[0], t[1])]
            if cid != code:
                raise SystemExit(f"상위 시 코드가 구 코드와 맞지 않습니다: {name} ({code}, {cid})")
            communities.setdefault(cid, (prov, t[1], name))
            mapping.append((code, cid, None, "city_row"))
        else:
            full = t[0] if len(t) == 2 and t[0] == t[1] else name  # 세종특별자치시 세종특별자치시
            communities[code] = (prov, t[-1], full)
            mapping.append((code, code, None, "single"))

    fulls = [c[2] for c in communities.values()]
    dupes = sorted({f for f in fulls if fulls.count(f) > 1})
    if dupes:
        raise SystemExit(f"커뮤니티 전체 이름이 겹칩니다: {dupes}")
    return OrderedDict(sorted(communities.items())), mapping


def q(s):
    return "null" if s is None else "'" + s.replace("'", "''") + "'"


def render(communities, mapping):
    grouped = OrderedDict()
    for d, cid, label, kind in mapping:
        if kind != "single":
            grouped.setdefault(cid, []).append((d, label))
    gu_count = sum(1 for m in mapping if m[3] == "gu")

    L = [
        "-- 지역 커뮤니티와 시군구(유치원알리미 sggCode) 매핑. 초안.",
        "-- tool/build_community_mapping.py로 생성했다. 행정구역 변경 대응은 supabase/community-regions.md.",
        "-- 도(道) 소속 시의 일반구(예: 안양시 만안구·동안구)는 상위 시 커뮤니티 하나로 묶는다.",
        "-- 특별·광역시 자치구, 시·군, 세종은 시군구 하나가 커뮤니티 하나다.",
        "-- 커뮤니티 id는 대표 시군구 코드(묶인 시는 시 코드, 예: 41170)다.",
        "-- 행정구역이 바뀌면 코드 규칙으로 계산하지 말고 community_districts 행을 고친다.",
        f"-- 시군구 {len(mapping)}개 → 커뮤니티 {len(communities)}개 "
        f"(일반구 {gu_count}개를 시 {len(grouped)}곳으로 묶음).",
        "begin;",
        "create table public.communities (",
        "  id text primary key check (id ~ '^\\d{5}$'),",
        "  province text not null check (province ~ '^\\d{2}$'),",
        "  name text not null,        -- 짧은 이름: 안양시, 강남구, 중구",
        "  full_name text not null unique  -- 중복 없는 이름: 경기도 안양시, 부산광역시 중구",
        ");",
        "create table public.community_districts (",
        "  district text primary key references private.kindergarten_sync_regions(district),",
        "  community_id text not null references public.communities(id),",
        "  label text  -- 커뮤니티 안 구 필터·태그용(일반구만). 1:1 매핑과 상위 시 행은 null",
        ");",
        "create index community_districts_community_idx on public.community_districts(community_id);",
        "",
        "alter table public.communities enable row level security;",
        "alter table public.community_districts enable row level security;",
        "revoke all on public.communities, public.community_districts from public, anon, authenticated;",
        "grant select on public.communities, public.community_districts to anon, authenticated;",
        "create policy communities_read on public.communities for select to anon, authenticated using (true);",
        "create policy community_districts_read on public.community_districts for select to anon, authenticated using (true);",
        "",
        "insert into public.communities (id, province, name, full_name) values",
        ",\n".join(f"({q(i)},{q(p)},{q(s)},{q(f)})" for i, (p, s, f) in communities.items()) + ";",
        "",
        "-- 여러 시군구를 묶는 커뮤니티",
        "--   상위 시 행(label null)은 수집 시드에 시 코드가 구 코드와 함께 들어 있는 경우다.",
        "--   이 행으로 수집한 유치원이 구 행과 중복되는지는 따로 확인해야 한다.",
        "insert into public.community_districts (district, community_id, label) values",
    ]
    lines = []
    groups = list(grouped.items())
    for gi, (cid, items) in enumerate(groups):
        lines.append(f"-- {communities[cid][2]}")
        for ii, (d, label) in enumerate(items):
            last = gi == len(groups) - 1 and ii == len(items) - 1
            lines.append(f"({q(d)},{q(cid)},{q(label)})" + (";" if last else ","))
    L += lines
    L += [
        "",
        "-- 1:1 커뮤니티: 커뮤니티 id가 시군구 코드와 같다.",
        "insert into public.community_districts (district, community_id)",
        "select id, id from public.communities c",
        "where not exists (select 1 from public.community_districts d where d.community_id = c.id);",
        "",
        "-- 수집 시드의 모든 시군구가 매핑됐는지 확인",
        "do $$ begin",
        "  if exists (select 1 from private.kindergarten_sync_regions r",
        "              where not exists (select 1 from public.community_districts d where d.district = r.district)) then",
        "    raise exception 'unmapped district';",
        "  end if;",
        "end $$;",
        "commit;",
    ]
    return "\n".join(L) + "\n"


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    src = p.add_mutually_exclusive_group()
    src.add_argument("--seed", type=Path, default=SEED, help="시드 insert가 있는 마이그레이션 (기본: 004)")
    src.add_argument("--csv", type=Path, help="운영 DB에서 내려받은 district,province,name CSV")
    p.add_argument("-o", "--output", type=Path, help="쓸 SQL 파일 (없으면 요약만 출력)")
    args = p.parse_args()

    rows = read_csv(args.csv) if args.csv else read_seed(args.seed)
    if len({r[0] for r in rows}) != len(rows):
        raise SystemExit("시군구 코드가 중복됩니다.")
    communities, mapping = build(rows)

    print(f"시군구 {len(mapping)}개 → 커뮤니티 {len(communities)}개")
    grouped = OrderedDict()
    for d, cid, label, kind in mapping:
        if kind != "single":
            grouped.setdefault(cid, []).append(f"{d}({label or '시 행'})")
    for cid, items in grouped.items():
        print(f"  {communities[cid][2]}: {', '.join(items)}")
    if args.output:
        args.output.write_text(render(communities, mapping), encoding="utf-8")
        print(f"작성: {args.output}")


if __name__ == "__main__":
    main()
