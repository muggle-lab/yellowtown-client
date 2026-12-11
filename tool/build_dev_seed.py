"""dev 프로젝트용 supabase/seed.sql을 운영 DB에서 읽기 전용으로 뽑아 만든다.

공개 기관 정보(유치원 공시, 추가모집)만 담는다. 후기·차단·계정 등 사용자 데이터는 넣지 않는다.
대상 지역은 안양시(41170 시 행, 41171 만안구, 41173 동안구)다.

    python3 tool/build_dev_seed.py            # supabase/seed.sql 갱신
    supabase db query --remote=<dev ref> --yes -f supabase/seed.sql
"""

import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "supabase/seed.sql"
PROD = "zykviymtkudfsxogtfez"
DISTRICTS = ("41170", "41171", "41173")


def query(sql: str) -> list:
    raw = subprocess.run(
        ["supabase", "db", "query", f"--remote={PROD}", "--read-only", sql],
        cwd=ROOT, check=True, capture_output=True, text=True,
    ).stdout
    data = json.loads(raw[raw.index("{"):])
    return [row["r"] for row in data["rows"]]


def literal(rows: list) -> str:
    text = json.dumps(rows, ensure_ascii=False, sort_keys=True, indent=0)
    assert "$seed$" not in text
    return f"$seed${text}$seed$::jsonb"


def main() -> None:
    where = "k.disclosure->>'district' in (" + ",".join(f"'{d}'" for d in DISTRICTS) + ")"
    kindergartens = query(
        # latitude·longitude는 disclosure에서 계산되는 generated column이라 넣지 않는다.
        f"select jsonb_build_object('code', k.code, 'disclosure', k.disclosure) r "
        f"from public.kindergartens k where {where} order by k.code"
    )
    recruitments = query(
        "select to_jsonb(r) r from public.kindergarten_recruitments r "
        f"join public.kindergartens k on k.code = r.kindergarten_code where {where} "
        "order by r.kindergarten_code, r.school_year"
    )
    OUT.write_text(
        "-- tool/build_dev_seed.py로 생성했다. 직접 고치지 않는다.\n"
        f"-- 안양시 유치원 {len(kindergartens)}곳과 추가모집 {len(recruitments)}건(운영 DB의 공개 기관 정보).\n"
        "begin;\n"
        "insert into public.kindergartens (code, disclosure)\n"
        "select code, disclosure from jsonb_populate_recordset(null::public.kindergartens,\n"
        f"{literal(kindergartens)})\n"
        "on conflict (code) do update set disclosure = excluded.disclosure;\n"
        "insert into public.kindergarten_recruitments\n"
        f"select * from jsonb_populate_recordset(null::public.kindergarten_recruitments, {literal(recruitments)})\n"
        "on conflict (kindergarten_code, school_year) do update set starts_on = excluded.starts_on,\n"
        "  ends_on = excluded.ends_on, notice_url = excluded.notice_url;\n"
        "commit;\n",
        encoding="utf-8",
    )
    print(f"작성: {OUT.relative_to(ROOT)} (유치원 {len(kindergartens)}, 추가모집 {len(recruitments)})")


if __name__ == "__main__":
    main()
