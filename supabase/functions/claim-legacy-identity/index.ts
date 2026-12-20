// claim-legacy-identity
//
// Links an existing iOS user's CloudKit-era identity (friends, profile, feed)
// to their new anonymous Supabase account, with no sign-in screen.
//
// Proof of ownership: before calling, the iOS app writes a one-time random
// nonce into its OWN UserProfile record in the CloudKit public database
// (field `claimNonce`). Only the record's creator can modify it. (UserIdentity
// lives in each user's private database, which a server key can't read.) This function
// reads that record server-side via CloudKit Web Services (server-to-server
// key) and only links when the nonce matches. Anyone can't claim someone
// else's legacy ID, because they can't write that nonce.
//
// Request:  POST { legacyUserId: string, nonce: string }   (Authorization: Bearer <supabase anon session JWT>)
// Response: 200 { profileId } | 400/403/409 { error }
//
// Env: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, CLOUDKIT_CONTAINER (iCloud.co.brevinb.fridgecig),
//      CLOUDKIT_ENV (production), CLOUDKIT_KEY_ID, CLOUDKIT_PRIVATE_KEY (PEM, P-256)
//
// STATUS: scaffold. The CloudKit request-signing and the record lookup are
// written against Apple's documented server-to-server scheme but have not been
// run against the real container yet.

import { createClient } from "npm:@supabase/supabase-js@2";

const CK_HOST = "https://api.apple-cloudkit.com";

async function signCloudKitRequest(path: string, body: string) {
  const date = new Date().toISOString().replace(/\.\d{3}Z$/, "Z");
  const bodyHash = btoa(String.fromCharCode(...new Uint8Array(
    await crypto.subtle.digest("SHA-256", new TextEncoder().encode(body)),
  )));
  const message = `${date}:${bodyHash}:${path}`;
  const pem = Deno.env.get("CLOUDKIT_PRIVATE_KEY")!;
  const der = Uint8Array.from(atob(pem.replace(/-----[^-]+-----|\s/g, "")), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const raw = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(message)));
  // CloudKit expects a DER-encoded ECDSA signature; WebCrypto returns raw r||s.
  const derSig = rawToDer(raw);
  return {
    "X-Apple-CloudKit-Request-KeyID": Deno.env.get("CLOUDKIT_KEY_ID")!,
    "X-Apple-CloudKit-Request-ISO8601Date": date,
    "X-Apple-CloudKit-Request-SignatureV1": btoa(String.fromCharCode(...derSig)),
  };
}

function rawToDer(raw: Uint8Array): Uint8Array {
  const trim = (b: Uint8Array) => {
    let i = 0;
    while (i < b.length - 1 && b[i] === 0) i++;
    const v = b.slice(i);
    return v[0] & 0x80 ? Uint8Array.from([0, ...v]) : v;
  };
  const r = trim(raw.slice(0, 32)), s = trim(raw.slice(32));
  return Uint8Array.from([0x30, r.length + s.length + 4, 0x02, r.length, ...r, 0x02, s.length, ...s]);
}

/** Finds the public UserProfile record whose `userID` field is the legacy ID. */
async function fetchLegacyIdentity(legacyUserId: string) {
  const container = Deno.env.get("CLOUDKIT_CONTAINER")!;
  const env = Deno.env.get("CLOUDKIT_ENV") ?? "production";
  const path = `/database/1/${container}/${env}/public/records/query`;
  const body = JSON.stringify({
    query: {
      recordType: "UserProfile",
      filterBy: [{ fieldName: "userID", comparator: "EQUALS", fieldValue: { value: legacyUserId } }],
    },
    resultsLimit: 1,
  });
  const res = await fetch(CK_HOST + path, {
    method: "POST",
    headers: { "Content-Type": "application/json", ...(await signCloudKitRequest(path, body)) },
    body,
  });
  if (!res.ok) throw new Error(`CloudKit ${res.status}: ${await res.text()}`);
  const json = await res.json();
  return json.records?.[0]?.fields as Record<string, { value: unknown }> | undefined;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const jwt = req.headers.get("Authorization")?.replace("Bearer ", "");
  const { legacyUserId, nonce } = await req.json().catch(() => ({}));
  if (!jwt || typeof legacyUserId !== "string" || typeof nonce !== "string" || nonce.length < 32) {
    return Response.json({ error: "bad request" }, { status: 400 });
  }

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: { user } } = await admin.auth.getUser(jwt);
  if (!user) return Response.json({ error: "unauthenticated" }, { status: 401 });

  const fields = await fetchLegacyIdentity(legacyUserId);
  if (!fields || fields.claimNonce?.value !== nonce) {
    return Response.json({ error: "ownership not proven" }, { status: 403 });
  }

  // Already claimed by another account? Refuse rather than move it silently.
  const { data: existing } = await admin.from("profiles").select("id").eq("legacy_cloudkit_user_id", legacyUserId).maybeSingle();
  if (existing && existing.id !== user.id) return Response.json({ error: "already claimed" }, { status: 409 });

  const { error } = await admin.from("profiles").update({ legacy_cloudkit_user_id: legacyUserId }).eq("id", user.id);
  if (error) return Response.json({ error: error.message }, { status: 500 });

  // The bulk migration (scripts in supabase/README.md) imports legacy friend
  // connections keyed by legacy IDs; once claimed, rewrite them to this user.
  await admin.rpc("adopt_legacy_connections", { p_user: user.id, p_legacy: legacyUserId });

  return Response.json({ profileId: user.id });
});
