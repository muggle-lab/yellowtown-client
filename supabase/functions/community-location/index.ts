import { checkQuota } from "../_shared/quota.ts";
// 동네이야기 위치 판정과 동네 인증.
//
// POST { action: "lookup" | "verify", lat, lng, replace_district? }
// - lookup: 좌표가 속한 커뮤니티·구·동을 알려 준다. 로그인 없이도 쓴다(근처 피드).
// - verify: 로그인한 사용자의 동네로 저장한다. 2곳 제한과 바꾸기는 verify_neighborhood()가 맡는다.
//
// 좌표는 카카오 coord2regioncode로 역지오코딩만 하고 저장하거나 로그에 남기지 않는다.
// 법정동 코드 앞 5자리를 시군구 코드로 보고 community_districts에서 커뮤니티를 찾는다.
// 화면에 보이는 동 이름은 행정동(예: 안양7동)을 쓴다.

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const kakaoKey = Deno.env.get("KAKAO_REST_API_KEY");

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

type Region = {
  region_type: "B" | "H";
  code: string;
  region_1depth_name: string;
  region_2depth_name: string;
  region_3depth_name: string;
};

Deno.serve(async (request) => {
  if (request.method !== "POST") return new Response(null, { status: 405 });
  let input: { action?: string; lat?: unknown; lng?: unknown; replace_district?: unknown };
  try {
    input = await request.json();
  } catch {
    return json(400, { error: "invalid_json" });
  }
  if (!input || typeof input !== "object") return json(400, { error: "invalid_json" });
  const { action, lat, lng } = input;
  const replace = input.replace_district;
  if (action !== "lookup" && action !== "verify") return json(400, { error: "invalid_action" });
  // 대한민국 범위 밖 좌표는 받지 않는다.
  if (typeof lat !== "number" || typeof lng !== "number" ||
      lat < 32.5 || lat > 39 || lng < 124 || lng > 132.5) {
    return json(400, { error: "invalid_position" });
  }
  if (replace !== undefined && replace !== null &&
      (typeof replace !== "string" || !/^\d{5}$/.test(replace))) {
    return json(400, { error: "invalid_replace_district" });
  }

  let userId: string | null = null;
  if (action === "verify") {
    const token = request.headers.get("Authorization");
    if (!token?.startsWith("Bearer ")) return json(401, { error: "login_required" });
    const caller = await fetch(supabaseUrl + "/auth/v1/user", {
      headers: { Authorization: token, apikey: anonKey },
    });
    if (!caller.ok) return json(401, { error: "login_required" });
    const { id } = await caller.json();
    if (typeof id !== "string" || !id) return json(401, { error: "login_required" });
    userId = id;
  }

  if (!kakaoKey) return json(503, { error: "geocoder_not_configured" });
  const limited = await checkQuota(action, userId);
  if (limited) return limited;
  const geo = await fetch(
    `https://dapi.kakao.com/v2/local/geo/coord2regioncode.json?x=${lng}&y=${lat}`,
    { headers: { Authorization: "KakaoAK " + kakaoKey }, signal: AbortSignal.timeout(5000), redirect: "error" },
  ).catch(() => null);
  if (!geo) return json(502, { error: "geocoder_failed" });
  if (!geo.ok) {
    console.error("kakao coord2regioncode failed", geo.status);
    return json(502, { error: "geocoder_failed" });
  }
  const regions: Region[] = (await geo.json()).documents ?? [];
  const legal = regions.find((r) => r.region_type === "B");
  const admin = regions.find((r) => r.region_type === "H");
  if (!legal || !/^\d{10}$/.test(legal.code)) return json(404, { error: "outside_korea" });
  const district = legal.code.slice(0, 5);
  const dong = (admin ?? legal).region_3depth_name || legal.region_3depth_name;
  const areaName = [legal.region_1depth_name, legal.region_2depth_name].filter(Boolean).join(" ");

  const rest = (path: string, init: RequestInit = {}) =>
    fetch(`${supabaseUrl}/rest/v1/${path}`, {
      ...init,
      headers: {
        apikey: serviceKey,
        Authorization: "Bearer " + serviceKey,
        "Content-Type": "application/json",
        ...init.headers,
      },
    });

  const mapping = await rest(
    `community_districts?district=eq.${district}` +
      "&select=label,community:communities(id,name,full_name,community_districts(label))",
  );
  if (!mapping.ok) return json(502, { error: "mapping_failed" });
  const [row] = await mapping.json();
  if (!row) {
    await rest("community_lookup_failures", {
      method: "POST",
      body: JSON.stringify({ district, area_name: areaName }),
    });
    return json(200, { status: "unmapped", district, area_name: areaName });
  }
  const community = {
    id: row.community.id,
    name: row.community.name,
    full_name: row.community.full_name,
    districts: (row.community.community_districts as { label: string | null }[])
      .map((d) => d.label)
      .filter((label): label is string => !!label),
  };
  const located = {
    status: "located",
    district,
    district_label: row.label,
    dong,
    community,
  };
  if (action === "lookup") return json(200, located);

  const saved = await rest("rpc/verify_neighborhood", {
    method: "POST",
    body: JSON.stringify({
      p_user: userId,
      p_district: district,
      p_dong: dong,
      p_replace: replace ?? null,
    }),
  });
  if (!saved.ok) {
    const error = await saved.json().catch(() => ({}));
    if (error.hint === "already_verified") return json(409, { error: "already_verified" });
    if (error.hint === "limit") return json(409, { error: "neighborhood_limit" });
    if (error.code === "P0002") return json(404, { error: "replace_not_found" });
    console.error("verify_neighborhood failed", saved.status, error.code);
    return json(502, { error: "verify_failed" });
  }
  const neighborhood = await saved.json();
  return json(200, { ...located, verified_at: neighborhood.verified_at });
});
