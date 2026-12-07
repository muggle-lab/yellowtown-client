// Resolve the caller from their access token before using the admin endpoint.
Deno.serve(async (request) => {
  if (request.method !== "POST") return new Response(null, { status: 405 });
  const token = request.headers.get("Authorization");
  if (!token?.startsWith("Bearer ")) return new Response(null, { status: 401 });

  const authUrl = Deno.env.get("SUPABASE_URL") + "/auth/v1";
  const caller = await fetch(authUrl + "/user", {
    headers: { Authorization: token, apikey: Deno.env.get("SUPABASE_ANON_KEY")! },
  });
  if (!caller.ok) return new Response(null, { status: caller.status });
  const { id } = await caller.json();
  if (typeof id !== "string" || !id) return new Response(null, { status: 401 });
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const result = await fetch(authUrl + "/admin/users/" + encodeURIComponent(id), {
    method: "DELETE",
    headers: { Authorization: "Bearer " + key, apikey: key },
  });
  return new Response(null, { status: result.ok ? 204 : 502 });
});
