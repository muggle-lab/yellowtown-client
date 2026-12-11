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
  for (const bucket of ["avatars", "community-photos"]) {
    await removeFolder(bucket, id, key).catch(() => {});
  }
  const result = await fetch(authUrl + "/admin/users/" + encodeURIComponent(id), {
    method: "DELETE",
    headers: { Authorization: "Bearer " + key, apikey: key },
  });
  return new Response(null, { status: result.ok ? 204 : 502 });
});

// 사용자 폴더(<bucket>/<id>/*)를 지운다: 프로필 사진, 동네이야기 사진. 실패해도 탈퇴는 진행한다.
async function removeFolder(bucket: string, id: string, key: string) {
  const storage = Deno.env.get("SUPABASE_URL") + "/storage/v1";
  const headers = { Authorization: "Bearer " + key, apikey: key, "Content-Type": "application/json" };
  const list = await fetch(storage + "/object/list/" + bucket, {
    method: "POST",
    headers,
    body: JSON.stringify({ prefix: id, limit: 1000 }),
  });
  if (!list.ok) return;
  const files: { name: string }[] = await list.json();
  if (files.length === 0) return;
  await fetch(storage + "/object/" + bucket, {
    method: "DELETE",
    headers,
    body: JSON.stringify({ prefixes: files.map((file) => `${id}/${file.name}`) }),
  });
}
