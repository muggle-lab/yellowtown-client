import { checkQuota } from "../_shared/quota.ts";
import { searchQuery } from "./query.ts";
// Only allow searches for a public catalog entry. Never forward the user's JWT.
Deno.serve(async (req: Request) => {
  const fail = (status: number, error: string) => Response.json({ error }, { status });
  if (req.method !== "POST") return fail(405, "method");
  const key = req.headers.get("apikey");
  if (!key?.startsWith("sb_publishable_")) return fail(401, "key");
  const body = await req.json().catch(() => null);
  const { code, source } = body ?? {};
  if (typeof code !== "string" || !/^[a-zA-Z0-9_-]{1,64}$/.test(code) ||
      (source !== "blog" && source !== "cafearticle" && source !== "query")) return fail(400, "request");
  const id = Deno.env.get("NAVER_CLIENT_ID");
  const secret = Deno.env.get("NAVER_CLIENT_SECRET");


  try {
    const catalog = new URL("/rest/v1/kindergartens", Deno.env.get("SUPABASE_URL"));
    catalog.searchParams.set("select", "name:disclosure->>name,address:disclosure->>address");
    catalog.searchParams.set("code", "eq." + code);
    const record = await fetch(catalog, {
      headers: { apikey: key }, signal: AbortSignal.timeout(4000),
    });
    if (!record.ok) return fail(record.status === 401 ? 401 : 502, "catalog");
    const [school] = await record.json();
    if (!school?.name) return fail(404, "school");
    catalog.searchParams.set("select", "address:disclosure->>address");
    catalog.searchParams.set("code", "neq." + code);
    catalog.searchParams.set("school_name", "eq." + school.name);
    const matches = await fetch(catalog, {
      headers: { apikey: key }, signal: AbortSignal.timeout(4000),
    });
    if (!matches.ok) return fail(502, "catalog");
    const query = searchQuery(school, await matches.json());
    if (source === "query") return Response.json({ query });
    if (!id || !secret) return fail(503, "not_configured");
    const url = new URL("https://naverapihub.apigw.ntruss.com/search/v1/" + source);
    url.searchParams.set("query", query);
    url.searchParams.set("display", source === "cafearticle" ? "30" : "5");
    url.searchParams.set("format", "json");
    const limited = await checkQuota("search");
    if (limited) return limited;
    const result = await fetch(url, {
      headers: { "X-NCP-APIGW-API-KEY-ID": id, "X-NCP-APIGW-API-KEY": secret },
      redirect: "error", signal: AbortSignal.timeout(6000),
    });
    if (!result.ok) return fail(result.status === 429 ? 429 : 502, "naver");
    return Response.json({ ...await result.json(), query }, {
      headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" },
    });
  } catch {
    return fail(502, "unavailable");
  }
});
