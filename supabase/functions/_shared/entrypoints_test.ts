import assert from "node:assert/strict";
import { exportJWK, generateKeyPair, SignJWT } from "npm:jose@^6.2.0";
const actor = "ac040000-0000-4000-8000-000000000002";
const { privateKey, publicKey } = await generateKeyPair("ES256");
const jwk = {
  ...await exportJWK(publicKey),
  kid: "isolated-qa",
  alg: "ES256",
  use: "sig",
};
for (
  const [key, value] of Object.entries({
    SUPABASE_URL: "https://qa.invalid",
    SUPABASE_JWKS: JSON.stringify({ keys: [jwk] }),
    SUPABASE_PUBLISHABLE_KEY: "sb_publishable_qa",
    SUPABASE_SECRET_KEY: "sb_secret_qa",
    GOOGLE_PLACES_API_KEY: "qa-only",
    ROUTES_API_KEY: "qa-only",
  })
) Deno.env.set(key, value);
const location = (await import("../google-location/index.ts")).default;
const route = (await import("../compute-route/index.ts")).default;
const token = (expired = false) =>
  new SignJWT({ role: "authenticated" }).setProtectedHeader({
    alg: "ES256",
    kid: "isolated-qa",
  }).setSubject(actor).setAudience("authenticated").setIssuer(
    "https://qa.invalid/auth/v1",
  ).setExpirationTime(expired ? 946684800 : "2h").sign(privateKey);
const valid = await token();
const expired = await token(true);
const payload = {
  action: "autocomplete",
  input: "Campus",
  sessionToken: "qa",
  latitude: 2.2,
  longitude: 102.2,
};
const trip = {
  origin: { latitude: 2.2, longitude: 102.2 },
  destination: { latitude: 2.3, longitude: 102.3 },
};
function request(auth: string | null, body: unknown, method = "POST") {
  return new Request("https://qa.invalid/functions/v1/test", {
    method,
    headers: auth
      ? { authorization: `Bearer ${auth}`, apikey: "sb_publishable_qa" }
      : {},
    ...(method === "POST" ? { body: JSON.stringify(body) } : {}),
  });
}
let budget: any = { allowed: true };
let calls: any[] = [];
let providerStatus = 200;
const original = globalThis.fetch;
globalThis.fetch = async (input, options) => {
  const req = input instanceof Request ? input : new Request(input, options);
  const url = req.url;
  if (url === "https://qa.invalid/rest/v1/rpc/consume_api_budget") {
    calls.push({ type: "budget", body: await req.json() });
    return Response.json(budget, { status: budget == null ? 500 : 200 });
  }
  if (url.startsWith("https://places.googleapis.com/")) {
    calls.push({ type: "provider" });
    return Response.json({ suggestions: [] }, { status: providerStatus });
  }
  if (url.startsWith("https://routes.googleapis.com/")) {
    calls.push({ type: "provider" });
    return Response.json({
      routes: [{
        distanceMeters: 1200,
        duration: "120s",
        polyline: { encodedPolyline: "qa" },
      }],
    }, { status: providerStatus });
  }
  throw new Error(`Unexpected outbound host: ${new URL(url).host}`);
};
for (
  const [name, endpoint, body] of [["google-location", location, payload], [
    "compute-route",
    route,
    trip,
  ]] as const
) {
  for (
    const [label, auth] of [
      ["anonymous", null],
      ["app key", "sb_publishable_qa"],
      ["invalid token", "invalid"],
      ["expired token", expired],
    ] as const
  ) {
    Deno.test(`${name} actual entry point rejects ${label} before SQL/provider`, async () => {
      calls = [];
      assert.equal((await endpoint.fetch(request(auth, body))).status, 401);
      assert.equal(calls.length, 0);
    });
  }
  Deno.test(`${name} actual entry point accepts verified user and charges actor budget`, async () => {
    calls = [];
    budget = { allowed: true };
    providerStatus = 200;
    const response = await endpoint.fetch(request(valid, body));
    assert.equal(response.status, 200, await response.text());
    assert.equal(calls[0].body.p_actor, actor);
    assert.equal(calls[0].type, "budget");
    assert.equal(calls[1].type, "provider");
  });
  Deno.test(`${name} actual entry point quota denial never calls provider`, async () => {
    calls = [];
    budget = { allowed: false, retry_after: 17 };
    const response = await endpoint.fetch(request(valid, body));
    assert.equal(response.status, 429);
    assert.equal(response.headers.get("retry-after"), "17");
    assert.equal(calls.length, 1);
  });
  Deno.test(`${name} actual entry point limiter outage fails closed`, async () => {
    calls = [];
    budget = null;
    assert.equal((await endpoint.fetch(request(valid, body))).status, 503);
    assert.equal(calls.length, 1);
  });
  Deno.test(`${name} actual entry point validates method/body before budget`, async () => {
    calls = [];
    budget = { allowed: true };
    assert.equal((await endpoint.fetch(request(valid, {}, "GET"))).status, 405);
    assert.equal((await endpoint.fetch(request(valid, {}))).status, 400);
    assert.equal(calls.length, 0);
  });
  Deno.test(`${name} actual entry point preflight is safe`, async () => {
    calls = [];
    assert.equal(
      (await endpoint.fetch(request(null, null, "OPTIONS"))).status,
      204,
    );
    assert.equal(calls.length, 0);
  });
}
Deno.test("entry point fetch fixture restored", () => {
  globalThis.fetch = original;
});
