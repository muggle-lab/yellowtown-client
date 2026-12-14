import { Image } from "https://deno.land/x/imagescript@1.3.0/mod.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const url = Deno.env.get("SUPABASE_URL")!;
const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const uuid = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i;

async function thumbnail(id: string) {
  const { data: { user } } = await admin.auth.admin.getUserById(id);
  if (!user) return;
  const meta = user.user_metadata;
  if (meta.profile_image === "default") return;
  let source: URL | undefined;
  if (meta.profile_image === "custom") {
    const photo = new URL(meta.profile_image_url);
    const prefix = "/storage/v1/object/public/avatars/" + id + "/";
    if (photo.origin !== new URL(url).origin || !photo.pathname.startsWith(prefix)) return;
    if (!/^[0-9]+\.(jpg|png|webp|heic)$/.test(photo.pathname.slice(prefix.length))) return;
    source = new URL(photo.pathname, url);
  } else {
    for (const data of [meta, ...(user.identities ?? []).map(i => i.identity_data)]) {
      for (const value of [data?.avatar_url, data?.picture]) {
        if (typeof value !== "string" || !URL.canParse(value)) continue;
        const photo = new URL(value);
        if (!photo.hostname.endsWith(".kakaocdn.net") || photo.port || photo.username || photo.password) continue;
        if (!["http:", "https:"].includes(photo.protocol)) continue;
        photo.protocol = "https:";
        source = photo;
        break;
      }
      if (source) break;
    }
  }
  if (!source) return;
  const response = await fetch(source, { redirect: "error", signal: AbortSignal.timeout(4000) });
  if (!response.ok || !response.body) return;
  const bytes = await response.bytes();
  if (bytes.length > 5242880) return;
  const image = await Image.decode(bytes);
  // Only transfer a 6 × 6 mosaic of averaged colours, never the original pixels or URL.
  const small = new Image(6, 6);
  const side = Math.min(image.width, image.height);
  const left = Math.floor((image.width - side) / 2);
  const top = Math.floor((image.height - side) / 2);
  for (let y = 0; y < 6; y++) {
    for (let x = 0; x < 6; x++) {
      let r = 0, g = 0, b = 0;
      for (let j = 0; j < 16; j++) {
        for (let i = 0; i < 16; i++) {
          const px = left + Math.floor((x * 16 + i + 0.5) * side / 96);
          const py = top + Math.floor((y * 16 + j + 0.5) * side / 96);
          const offset = 4 * (py * image.width + px);
          r += image.bitmap[offset];
          g += image.bitmap[offset + 1];
          b += image.bitmap[offset + 2];
        }
      }
      small.setPixelAt(x + 1, y + 1, Image.rgbToColor(r >> 8, g >> 8, b >> 8));
    }
  }
  return btoa(String.fromCharCode(...await small.encode()));
}

Deno.serve(async (request) => {
  const body = await request.json().catch(() => null);
  if (!uuid.test(body?.post_id) || !Array.isArray(body?.authors) ||
      body.authors.length > 12 || !body.authors.every((id: string) => typeof id === "string" && uuid.test(id))) {
    return Response.json({}, { status: 400 });
  }
  // Read through the caller's RLS views before using Auth admin for visible authors.
  const caller = createClient(url, anon, {
    global: { headers: { Authorization: request.headers.get("Authorization") || "Bearer " + anon } },
  });
  const { data: post } = await caller.from("community_feed").select("author_id")
    .eq("id", body.post_id).maybeSingle();
  if (!post) return Response.json({});
  const { data: comments } = await caller.from("community_comment_list").select("author_id")
    .eq("post_id", body.post_id).in("author_id", body.authors);
  const visible = new Set([post.author_id, ...(comments ?? []).map(c => c.author_id)]);
  const result: Record<string, string> = {};
  for (const id of new Set<string>(body.authors)) {
    if (!visible.has(id)) continue;
    const photo = await thumbnail(id).catch(() => undefined);
    if (photo) result[id] = photo;
  }
  return Response.json(result, { headers: { "Cache-Control": "no-store" } });
});
