import assert from "node:assert/strict";
import {
  type ApiContext,
  type ApiDependencies,
  requestBudget,
} from "./api_security.ts";
import { createLocationHandler } from "../google-location/handler.ts";
import { createRouteHandler } from "../compute-route/handler.ts";
import { createMatchHandler } from "../smart-match/handler.ts";
import { retiredEmailHandler } from "../send-notification-email/handler.ts";

const actor = "fa190000-0000-0000-0000-000000000001";
function fixture(budget: unknown = { allowed: true }) {
  const calls: { name: string; args: Record<string, unknown> }[] = [];
  const outbound: { url: string; options?: RequestInit }[] = [];
  const context: ApiContext = {
    authMode: "user",
    userClaims: { id: actor },
    supabaseAdmin: {
      rpc: (name, args) => {
        calls.push({ name, args });
        return Promise.resolve({ data: budget, error: null });
      },
    },
  };
  let provider: unknown = {
    suggestions: [{ placePrediction: { placeId: "campus" } }],
  };
  const deps: ApiDependencies = {
    env: () => "test-provider-key",
    fetch: (url, options) => {
      outbound.push({ url: String(url), options });
      return Promise.resolve(Response.json(provider));
    },
  };
  return {
    context,
    deps,
    calls,
    outbound,
    provider: (value: unknown) => {
      provider = value;
    },
  };
}
function post(body: unknown) {
  return new Request("https://example.invalid/function", {
    method: "POST",
    body: JSON.stringify(body),
  });
}
const autocomplete = {
  action: "autocomplete",
  input: "Campus",
  sessionToken: "test-session-token",
  latitude: 2.2,
  longitude: 102.2,
};
const route = {
  origin: { latitude: 2.2, longitude: 102.2 },
  destination: { latitude: 2.3, longitude: 102.3 },
};
const match = {
  pickupLat: 2.2,
  pickupLng: 102.2,
  destinationLat: 2.3,
  destinationLng: 102.3,
  soloFare: 10,
  soloEtaMinutes: 5,
};

for (const mode of ["publishable", "secret", "none", "user"]) {
  Deno.test(`billable handlers deny ${mode} without a verified user before SQL or provider calls`, async () => {
    for (
      const factory of [
        createLocationHandler,
        createRouteHandler,
        createMatchHandler,
      ]
    ) {
      const f = fixture();
      f.context.authMode = mode;
      f.context.userClaims = null;
      assert.equal(
        (await factory(f.deps)(post(autocomplete), f.context)).status,
        401,
      );
      assert.equal(f.calls.length, 0);
      assert.equal(f.outbound.length, 0);
    }
  });
}
Deno.test("publishable auth cannot use injected claims to reach billable handlers", async () => {
  const f = fixture();
  f.context.authMode = "publishable";
  assert.equal(
    (await createLocationHandler(f.deps)(post(autocomplete), f.context)).status,
    401,
  );
  assert.equal(f.calls.length, 0);
});
Deno.test("legacy email relay is retired for every caller and payload", async () => {
  for (const method of ["POST", "GET", "PUT", "DELETE"]) {
    assert.equal(
      retiredEmailHandler(
        new Request("https://example.invalid/email", {
          method,
          headers: { apikey: "test-key", Authorization: "Bearer test-token" },
        }),
      ).status,
      410,
    );
  }
  assert.equal(
    retiredEmailHandler(
      new Request("https://example.invalid/email", { method: "OPTIONS" }),
    ).status,
    200,
  );
});
Deno.test("invalid, oversized and non-object JSON requests never consume budget or call a provider", async () => {
  for (
    const body of [
      [],
      null,
      { ...autocomplete, latitude: 91 },
      { ...autocomplete, longitude: null },
      { ...autocomplete, input: "x".repeat(201) },
      { action: "place-details", placeId: "x".repeat(513) },
      { action: "reverse-geocode", latitude: "2", longitude: 102 },
      { action: "unknown" },
      { ...autocomplete, extra: "x".repeat(8192) },
    ]
  ) {
    const f = fixture();
    const response = await createLocationHandler(f.deps)(post(body), f.context);
    assert.ok([400, 413].includes(response.status));
    assert.equal(f.calls.length, 0);
    assert.equal(f.outbound.length, 0);
  }
  const f = fixture();
  assert.equal(
    (await createLocationHandler(f.deps)(
      new Request("https://example.invalid/", { method: "POST", body: "{" }),
      f.context,
    )).status,
    400,
  );
  assert.equal(
    (await createLocationHandler(f.deps)(
      new Request("https://example.invalid/"),
      f.context,
    )).status,
    405,
  );
});
Deno.test("quota actor comes only from verified identity, not request fields", async () => {
  const f = fixture();
  const response = await createLocationHandler(f.deps)(
    post({ ...autocomplete, actor: "someone-else", p_actor: "someone-else" }),
    f.context,
  );
  assert.equal(response.status, 200);
  assert.deepEqual(f.calls, [{
    name: "consume_api_budget",
    args: { p_actor: actor, p_scope: "location_autocomplete" },
  }]);
  assert.equal(
    new Headers(f.outbound[0].options?.headers).get("X-Goog-Api-Key"),
    "test-provider-key",
  );
});
Deno.test("every location action uses its own shared budget and preserves response shape", async () => {
  for (
    const [body, scope, provider, expected] of [
      [autocomplete, "location_autocomplete", { suggestions: [] }, {
        suggestions: [],
      }],
      [{ action: "place-details", placeId: "campus-id" }, "location_details", {
        id: "campus-id",
        displayName: { text: "Campus" },
        formattedAddress: "Jasin",
        location: { latitude: 2.2, longitude: 102.2 },
      }, {
        placeId: "campus-id",
        name: "Campus",
        address: "Jasin",
        latitude: 2.2,
        longitude: 102.2,
      }],
      [
        { action: "reverse-geocode", latitude: 2.2, longitude: 102.2 },
        "location_reverse",
        { status: "OK", results: [{ formatted_address: "Campus address" }] },
        { address: "Campus address" },
      ],
    ] as const
  ) {
    const f = fixture();
    f.provider(provider);
    const response = await createLocationHandler(f.deps)(post(body), f.context);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), expected);
    assert.equal(f.calls[0].args.p_scope, scope);
    assert.equal(f.outbound.length, 1);
  }
});
Deno.test("rate limits and limiter outages fail closed before any billable call", async () => {
  for (const data of [{ allowed: false, retry_after: 37 }, {}, null]) {
    const f = fixture(data);
    const response = await createLocationHandler(f.deps)(
      post(autocomplete),
      f.context,
    );
    assert.equal(response.status, data && "allowed" in data ? 429 : 503);
    if (response.status === 429) {
      assert.equal(response.headers.get("Retry-After"), "37");
    }
    assert.equal(f.outbound.length, 0);
  }
  const f = fixture();
  f.context.supabaseAdmin.rpc = () => {
    throw new Error("database down");
  };
  assert.equal((await requestBudget(f.context, "route"))?.status, 503);
});
Deno.test("provider errors and configuration errors never expose provider details", async () => {
  const f = fixture();
  f.deps.fetch = () =>
    Promise.resolve(
      Response.json({ secret: "provider-private-key" }, { status: 403 }),
    );
  const response = await createLocationHandler(f.deps)(
    post(autocomplete),
    f.context,
  );
  assert.equal(response.status, 502);
  assert.ok(!(await response.text()).includes("provider-private-key"));
  f.deps.env = () => undefined;
  assert.equal(
    (await createLocationHandler(f.deps)(post(autocomplete), f.context)).status,
    503,
  );
});
Deno.test("routes validate finite coordinates and enforce quota before fetch", async () => {
  for (
    const body of [{ origin: route.origin }, {
      ...route,
      origin: { latitude: null, longitude: 102 },
    }, { ...route, destination: { latitude: 2, longitude: 181 } }]
  ) {
    const f = fixture();
    assert.equal(
      (await createRouteHandler(f.deps)(post(body), f.context)).status,
      400,
    );
    assert.equal(f.calls.length, 0);
  }
  const f = fixture();
  f.provider({
    routes: [{
      distanceMeters: 3500,
      duration: "500s",
      polyline: { encodedPolyline: "route" },
    }],
  });
  const response = await createRouteHandler(f.deps)(post(route), f.context);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    distanceKm: 3.5,
    duration: "500s",
    encodedPolyline: "route",
  });
  assert.equal(f.calls[0].args.p_scope, "route");
  const blocked = fixture({ allowed: false, retry_after: 60 });
  assert.equal(
    (await createRouteHandler(blocked.deps)(post(route), blocked.context))
      .status,
    429,
  );
  assert.equal(blocked.outbound.length, 0);
});
Deno.test("smart matching uses user-scoped data and limits queries and provider work", async () => {
  const f = fixture();
  const queryCalls: string[] = [];
  const ride = {
    id: "ride",
    driver_id: "driver",
    pickup_name: "Campus",
    destination_name: "Town",
    pickup_lat: 2.2,
    pickup_lng: 102.2,
    destination_lat: 2.3,
    destination_lng: 102.3,
    departure_at: new Date(Date.now() + 600000).toISOString(),
    price_per_seat: 4,
    seats_remaining: 2,
  };
  const query = {
    select: (fields: string) => {
      assert.ok(!fields.includes("*"));
      queryCalls.push("select");
      return query;
    },
    eq: () => query,
    gt: () => query,
    gte: () => query,
    lte: () => query,
    order: () => query,
    limit: (count: number) => {
      assert.equal(count, 100);
      return query;
    },
    then: (resolve: (v: unknown) => unknown) =>
      Promise.resolve({ data: [ride], error: null }).then(resolve),
  };
  f.context.supabase = {
    from: (table: string) => {
      assert.equal(table, "carpool_rides");
      return query;
    },
  };
  f.provider({
    candidates: [{ content: { parts: [{ text: "Carpool ni jimat." }] } }],
  });
  const response = await createMatchHandler(f.deps)(post(match), f.context);
  assert.equal(response.status, 200);
  assert.equal((await response.json()).match.rideId, "ride");
  assert.deepEqual(queryCalls, ["select"]);
  assert.equal(f.calls[0].args.p_scope, "smart_match");
  assert.equal(f.outbound.length, 1);
  assert.ok(!f.outbound[0].url.includes("test-provider-key"));
});
Deno.test("invalid or over-budget smart matching cannot query rides or Gemini", async () => {
  const f = fixture();
  assert.equal(
    (await createMatchHandler(f.deps)(
      post({ ...match, soloFare: 100000 }),
      f.context,
    )).status,
    400,
  );
  assert.equal(f.calls.length, 0);
  const blocked = fixture({ allowed: false });
  assert.equal(
    (await createMatchHandler(blocked.deps)(post(match), blocked.context))
      .status,
    429,
  );
  assert.equal(blocked.outbound.length, 0);
});
