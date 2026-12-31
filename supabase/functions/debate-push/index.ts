import { createClient } from "npm:@supabase/supabase-js@2";
import { importPKCS8, SignJWT } from "npm:jose@6";

const env = (name: string) => Deno.env.get(name);
const db = createClient(
  env("SUPABASE_URL")!,
  env("SUPABASE_SERVICE_ROLE_KEY")!,
);
const environment = new Map([
  ["https://hlygonavhxobsprxridh.supabase.co", "dev"],
  ["https://zykviymtkudfsxogtfez.supabase.co", "prod"],
]).get(env("SUPABASE_URL")!);
const oauth = "https://oauth2.googleapis.com/token";
type Job = {
  event_id: string;
  generation: string;
  token: string;
  attempt: number;
  day: string;
  title?: string;
  comment_id?: string;
  kind: "parenting_debate" | "debate_reply";
};

async function authorize() {
  const account = JSON.parse(env("FCM_SERVICE_ACCOUNT")!);
  if (
    !environment || account.project_id !== "yellowtown-e4967" ||
    account.client_email !==
      "community-push-" + environment +
        "@yellowtown-e4967.iam.gserviceaccount.com"
  ) {
    throw Error("Wrong environment");
  }
  const key = await importPKCS8(account.private_key, "RS256");
  const assertion = await new SignJWT({
    scope: "https://www.googleapis.com/auth/firebase.messaging",
  })
    .setProtectedHeader({ alg: "RS256" }).setIssuer(account.client_email)
    .setAudience(oauth).setIssuedAt().setExpirationTime("10m").sign(key);
  const res = await fetch(oauth, {
    method: "POST",
    signal: AbortSignal.timeout(8000),
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!res.ok) throw Error("OAuth failed");
  return {
    project: account.project_id,
    access: (await res.json()).access_token,
  };
}

async function send(
  job: Job,
  auth: Awaited<ReturnType<typeof authorize>>,
  errors: Record<string, number>,
) {
  const record = (code: string) => {
    errors[code] = (errors[code] ?? 0) + 1;
  };
  const { token, attempt: _, title: question, ...data } = job;
  const body = job.kind === "debate_reply" ? "내 댓글에 답글이 달렸어요." : question;
  try {
    const response = await fetch(
      "https://fcm.googleapis.com/v1/projects/" + auth.project +
        "/messages:send",
      {
        method: "POST",
        signal: AbortSignal.timeout(8000),
        headers: {
          Authorization: "Bearer " + auth.access,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token,
            data: { ...data, environment },
            notification: { title: job.kind === "debate_reply" ? "육아 토론" : "🐥 오늘의 육아 토론", body },
            android: { ttl: "3600s", notification: { tag: data.event_id } },
            apns: {
              headers: {
                "apns-collapse-id": data.event_id,
                "apns-expiration": String(Math.floor(Date.now() / 1000) + 3600),
              },
              payload: { aps: { sound: "default" } },
            },
          },
        }),
      },
    );
    if (response.ok) {
      await response.body?.cancel();
      return "sent";
    }
    const failure = (await response.json()).error;
    // Never return FCM messages, tokens or payloads.
    const codes = (failure?.details ?? []).flatMap(
      (detail: { errorCode?: string; reason?: string }) =>
        [detail.errorCode, detail.reason],
    ).filter((code: unknown) =>
      typeof code === "string" && /^[A-Za-z_]{1,48}$/.test(code)
    );
    record([response.status, ...codes].join("_"));
    if (
      failure?.details?.some((x: { errorCode: string }) =>
        x.errorCode === "UNREGISTERED"
      )
    ) return "invalid";
    return response.status === 400 ? "failed" : "retry";
  } catch (error) {
    record(error instanceof DOMException ? "timeout_or_abort" : "request_error");
    return "retry";
  }
}

Deno.serve(async (req) => {
  const secret = env("COMMUNITY_PUSH_SECRET");
  if (
    req.method !== "POST" || !secret ||
    req.headers.get("x-push-secret") !== secret
  ) return new Response(null, { status: 403 });
  if (req.headers.get("x-validate-only") === "true") {
    try {
      const auth = await authorize();
      const res = await fetch(
        "https://fcm.googleapis.com/v1/projects/" + auth.project +
          "/messages:send",
        {
          method: "POST",
          signal: AbortSignal.timeout(8000),
          headers: {
            Authorization: "Bearer " + auth.access,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            validate_only: true,
            message: {
              topic: "yellowtown-" + environment + "-validation",
              data: { environment },
            },
          }),
        },
      );
      return Response.json({ validated: res.ok, status: res.status });
    } catch {
      return Response.json({ validated: false }, { status: 503 });
    }
  }
  if (env("COMMUNITY_PUSH_ENABLED") !== "true") {
    return Response.json({ disabled: true });
  }
  try {
    const auth = await authorize();
    const replies = (await req.json().catch(() => ({})))?.replies === true;
    const { data, error } = await db.rpc(replies ? "claim_debate_reply_push" : "claim_debate_push");
    if (error) throw error;
    const counts: Record<string, number> = {};
    const errors: Record<string, number> = {};
    const results = await Promise.allSettled(
      (data as Job[]).map(async (job) => {
        const result = await send(job, auth, errors);
        counts[result] = (counts[result] ?? 0) + 1;
        const { error } = await db.rpc(replies ? "finish_debate_reply_push" : "finish_debate_push", {
          p_event: job.event_id,
          p_attempt: job.attempt,
          p_token: job.token,
          p_result: result,
        });
        if (error) throw error;
      }),
    );
    if (results.some((x) => x.status === "rejected")) throw Error("ack failed");
    console.info("debate-push", counts);
    return Response.json(environment === "dev" ? { ...counts, errors } : counts);
  } catch {
    return Response.json({ error: "debate push worker failed" }, {
      status: 503,
    });
  }
});
