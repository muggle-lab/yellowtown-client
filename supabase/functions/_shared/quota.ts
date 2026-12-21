export async function checkQuota(kind: "lookup" | "verify" | "search", actor: string | null = null) {
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const url = Deno.env.get("SUPABASE_URL");
  const unavailable = () => Response.json({ error: "quota_unavailable" }, { status: 503 });
  if (!key || !url) return unavailable();
  try {
    const result = await fetch(url + "/rest/v1/rpc/reserve_external_request", {
      method: "POST", redirect: "error", signal: AbortSignal.timeout(3000),
      headers: { apikey: key, Authorization: "Bearer " + key, "Content-Type": "application/json" },
      body: JSON.stringify({ p_kind: kind, p_actor: actor }),
    });
    if (result.ok && await result.json() === true) return null;
    if (!result.ok && result.status !== 429) return unavailable();
    return Response.json({ error: "rate_limited" }, { status: 429 });
  } catch {
    return unavailable();
  }
}
