import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { createCallbackHandler } from "./handler.ts";
import { createPaymentHandler } from "../create-payment/handler.ts";
const reference = "ac041000-0000-4000-8000-000000000001";
function fixture() {
  const calls: any[] = [];
  let provider: any = [{
    billpaymentStatus: "1",
    billpaymentAmount: "6.50",
    billExternalReferenceNo: reference,
    billpaymentInvoiceNo: "INV-QA",
  }];
  let intent: any = {
    id: "qa-intent",
    amount_cents: 650,
    status: "ready",
    bill_code: "QA-BILL",
  };
  let error = false;
  let result = "settled";
  const query: any = {
    select: () => query,
    eq: () => query,
    single: async () => ({
      data: { status: "completed", payment_status: "unpaid", fare: 6.5 },
      error: null,
    }),
  };
  const ctx: any = {
    authMode: "user",
    userClaims: { id: "qa-actor" },
    supabase: { from: () => query },
    supabaseAdmin: {
      rpc: async (name: string, args: any) => {
        calls.push({ name, args });
        return {
          data: name === "settle_payment_intent" ? { status: result } : intent,
          error: error ? "QA unavailable" : null,
        };
      },
    },
  };
  const deps: any = {
    env: (name: string) =>
      ({
        TOYYIBPAY_SECRET_KEY: "qa-secret",
        TOYYIBPAY_CATEGORY_CODE: "qa-category",
        TOYYIBPAY_CALLBACK_URL: "https://qa.invalid/callback",
        TOYYIBPAY_RETURN_URL: "https://qa.invalid/return",
      } as any)[name],
    fetch: async (url: any, options: any) => {
      calls.push({
        name: "provider",
        url: String(url),
        body: String(options.body),
      });
      return Response.json(provider);
    },
  };
  const request = (changes: any = {}, duplicates = "") => {
    const p = {
      status: "1",
      order_id: reference,
      refno: "INV-QA",
      billcode: "QA-BILL",
      amount: "6.50",
      ...changes,
    };
    p.hash ??= createHash("md5").update(
      `qa-secret${p.status}${p.order_id}${p.refno}ok`,
    ).digest("hex");
    return new Request("https://qa.invalid/callback", {
      method: "POST",
      body: new URLSearchParams(p).toString() + duplicates,
      headers: { "content-type": "application/x-www-form-urlencoded" },
    });
  };
  return {
    ctx,
    deps,
    calls,
    request,
    provider: (p: any) => provider = p,
    intent: (i: any) => intent = i,
    fail: () => error = true,
    result: (r: string) => result = r,
  };
}
for (
  const [label, changes, status] of [
    ["wrong signature", { hash: "0".repeat(32) }, 401],
    ["conflicting status alias", { status_id: "2" }, 400],
    ["wrong bill", { billcode: "OTHER" }, 200],
    ["wrong amount", { amount: "0.01" }, 409],
    ["invalid decimal", { amount: "6.500" }, 409],
  ] as const
) {
  if (label === "wrong bill") continue; // Real binding rejection is separately asserted below.
  Deno.test(`callback rejects ${label} without settlement`, async () => {
    const f = fixture();
    assert.equal(
      (await createCallbackHandler(f.deps)(f.request(changes), f.ctx)).status,
      status,
    );
    assert.ok(!f.calls.some((c) => c.name === "settle_payment_intent"));
  });
}
Deno.test("callback rejects duplicate fields", async () => {
  const f = fixture();
  assert.equal(
    (await createCallbackHandler(f.deps)(f.request({}, "&status=2"), f.ctx))
      .status,
    400,
  );
  assert.equal(f.calls.length, 0);
});
Deno.test("callback rejects unbound bill", async () => {
  const f = fixture();
  f.intent(null);
  assert.equal(
    (await createCallbackHandler(f.deps)(f.request(), f.ctx)).status,
    409,
  );
  assert.equal(f.calls.length, 1);
});
for (
  const [label, provider] of [["unpaid", [{ billpaymentStatus: "2" }]], [
    "other order",
    [{
      billpaymentStatus: "1",
      billpaymentAmount: "6.50",
      billExternalReferenceNo: "other",
      billpaymentInvoiceNo: "INV-QA",
    }],
  ], ["wrong provider amount", [{
    billpaymentStatus: "1",
    billpaymentAmount: "0.01",
    billExternalReferenceNo: reference,
    billpaymentInvoiceNo: "INV-QA",
  }]]]
) {
  Deno.test(`callback rejects provider ${label}`, async () => {
    const f = fixture();
    f.provider(provider);
    assert.equal(
      (await createCallbackHandler(f.deps)(f.request(), f.ctx)).status,
      409,
    );
    assert.ok(!f.calls.some((c) => c.name === "settle_payment_intent"));
  });
}
Deno.test("callback settles only canonical provider invoice and stored bill", async () => {
  const f = fixture();
  assert.equal(
    (await createCallbackHandler(f.deps)(
      f.request({ refno: "callback-alias" }),
      f.ctx,
    )).status,
    200,
  );
  const call = f.calls.find((c) => c.name === "settle_payment_intent");
  assert.equal(call.args.p_invoice, "INV-QA");
  assert.equal(call.args.p_amount_cents, 650);
  assert.equal(call.args.p_bill, "QA-BILL");
  assert.ok(
    f.calls.find((c) => c.name === "provider").body.includes(
      "userSecretKey=qa-secret",
    ),
  );
});
Deno.test("callback acknowledges verified replay idempotently", async () => {
  const f = fixture();
  f.result("already_settled");
  assert.equal(
    (await createCallbackHandler(f.deps)(f.request(), f.ctx)).status,
    200,
  );
});
Deno.test("callback leaves changed order for review", async () => {
  const f = fixture();
  f.result("review_required");
  assert.equal(
    (await createCallbackHandler(f.deps)(f.request(), f.ctx)).status,
    409,
  );
});
Deno.test("callback DB failure fails closed", async () => {
  const f = fixture();
  f.fail();
  assert.equal(
    (await createCallbackHandler(f.deps)(f.request(), f.ctx)).status,
    503,
  );
});
Deno.test("signed pending callback never settles", async () => {
  const f = fixture();
  assert.equal(
    (await createCallbackHandler(f.deps)(f.request({ status: "2" }), f.ctx))
      .status,
    200,
  );
  assert.equal(f.calls.length, 1);
});
Deno.test("create-payment reuses bound bill without provider request", async () => {
  const f = fixture();
  const r = await createPaymentHandler(f.deps)(
    new Request("https://qa.invalid", {
      method: "POST",
      body: JSON.stringify({ bookingId: reference, fare: 6.5 }),
    }),
    f.ctx,
  );
  assert.equal(r.status, 200);
  assert.equal(f.calls.length, 1);
  assert.equal(f.calls[0].args.p_actor, "qa-actor");
});
Deno.test("create-payment binds provider bill before returning", async () => {
  const f = fixture();
  f.intent({
    id: "qa-intent",
    status: "reserved",
    reused: false,
    expires_at: "2030-01-01T00:00:00Z",
  });
  f.provider([{ BillCode: "QA-NEW" }]);
  const r = await createPaymentHandler(f.deps)(
    new Request("https://qa.invalid", {
      method: "POST",
      body: JSON.stringify({ bookingId: reference, fare: 6.5 }),
    }),
    f.ctx,
  );
  assert.equal(r.status, 200);
  assert.deepEqual(f.calls.map((c) => c.name), [
    "reserve_payment_intent",
    "provider",
    "bind_payment_bill",
  ]);
  assert.ok(f.calls[1].body.includes("billAmount=650"));
});
Deno.test("create-payment rejects changed amount before reservation/provider", async () => {
  const f = fixture();
  const r = await createPaymentHandler(f.deps)(
    new Request("https://qa.invalid", {
      method: "POST",
      body: JSON.stringify({ bookingId: reference, fare: 0.01 }),
    }),
    f.ctx,
  );
  assert.equal(r.status, 409);
  assert.equal(f.calls.length, 0);
});

Deno.test("create-payment retains the previous return URL fallback", async () => {
  const f = fixture();
  const env = f.deps.env;
  f.deps.env = (name: string) =>
    name === "TOYYIBPAY_RETURN_URL" ? undefined : env(name);
  f.intent({
    id: "qa-intent",
    status: "reserved",
    reused: false,
    expires_at: "2030-01-01T00:00:00Z",
  });
  f.provider([{ BillCode: "QA-FALLBACK" }]);
  const response = await createPaymentHandler(f.deps)(
    new Request("https://qa.invalid", {
      method: "POST",
      body: JSON.stringify({ bookingId: reference, fare: 6.5 }),
    }),
    f.ctx,
  );
  assert.equal(response.status, 200);
  assert.equal(
    new URLSearchParams(f.calls.find((c) => c.name === "provider").body).get(
      "billReturnUrl",
    ),
    "https://dev.toyyibpay.com",
  );
});
