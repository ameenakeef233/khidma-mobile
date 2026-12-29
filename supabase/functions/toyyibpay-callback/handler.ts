import { createHash, timingSafeEqual } from "node:crypto";
import {
  ApiContext,
  ApiDependencies,
  defaultDependencies,
} from "../_shared/api_security.ts";
import { paymentOrigin, validReference } from "../create-payment/handler.ts";

export function decimalCents(value: unknown): number | null {
  if (typeof value !== "string" || !/^\d{1,10}(?:\.\d{1,2})?$/.test(value)) {
    return null;
  }
  const [whole, fraction = ""] = value.split(".");
  const cents = Number(whole) * 100 + Number(fraction.padEnd(2, "0"));
  return Number.isSafeInteger(cents) && cents > 0 ? cents : null;
}
async function parameters(
  req: Request,
): Promise<Record<string, string> | null> {
  const reader = req.body?.getReader();
  if (!reader) return null;
  const chunks: Uint8Array[] = [];
  let length = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      length += value.byteLength;
      if (length > 8192) {
        await reader.cancel();
        return null;
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const bytes = new Uint8Array(length);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.length;
  }
  const type = req.headers.get("content-type") ?? "";
  let entries: [string, unknown][];
  if (type.includes("application/json")) {
    const obj = JSON.parse(new TextDecoder().decode(bytes));
    if (!obj || typeof obj !== "object" || Array.isArray(obj)) return null;
    entries = Object.entries(obj);
  } else if (type.includes("multipart/form-data")) {
    entries = [
      ...(await new Response(bytes, { headers: { "content-type": type } })
        .formData()).entries(),
    ];
  } else if (type.includes("application/x-www-form-urlencoded")) {
    entries = [...new URLSearchParams(new TextDecoder().decode(bytes))];
  } else return null;
  const result: Record<string, string> = Object.create(null);
  for (const [key, value] of entries) {
    if (
      Object.hasOwn(result, key) || typeof value !== "string" ||
      /[\u0000-\u001f]/.test(value)
    ) return null;
    result[key] = value;
  }
  return result;
}
export function createCallbackHandler(
  deps: ApiDependencies = defaultDependencies,
) {
  return async (req: Request, ctx: ApiContext): Promise<Response> => {
    const reply = (text: string, status = 200) =>
      new Response(text, { status, headers: { "Cache-Control": "no-store" } });
    if (req.method !== "POST") return reply("method not allowed", 405);
    let p: Record<string, string> | null;
    try {
      p = await parameters(req);
    } catch {
      return reply("invalid callback", 400);
    }
    if (
      !p || !validReference(p.order_id) ||
      !["1", "2", "3"].includes(p.status) ||
      !/^[A-Za-z0-9_-]{1,64}$/.test(p.billcode ?? "") || !p.refno ||
      p.refno.length > 128 ||
      (p.status_id != null && p.status_id !== p.status) ||
      (p.billExternalReferenceNo != null &&
        p.billExternalReferenceNo !== p.order_id)
    ) return reply("invalid callback", 400);
    const secret = deps.env("TOYYIBPAY_SECRET_KEY");
    const origin = paymentOrigin(deps);
    if (!secret || !origin) return reply("service unavailable", 503);
    const expected = createHash("md5").update(
      `${secret}${p.status}${p.order_id}${p.refno}ok`,
    ).digest();
    if (
      !/^[a-f0-9]{32}$/i.test(p.hash ?? "") ||
      !timingSafeEqual(expected, Buffer.from(p.hash, "hex"))
    ) return reply("invalid callback", 401);
    try {
      const lookup = await ctx.supabaseAdmin.rpc(
        "payment_intent_for_callback",
        {
          p_reference: p.order_id,
          p_bill: p.billcode,
          p_origin: origin,
        },
      );
      if (lookup.error) return reply("service unavailable", 503);
      const intent: any = lookup.data;
      if (!intent) return reply("unbound bill", 409);
      if (p.status !== "1") return reply("OK");
      const cents = decimalCents(p.amount);
      if (cents == null || cents !== Number(intent.amount_cents)) {
        return reply("amount mismatch", 409);
      }
      const response = await deps.fetch(
        `${origin}/index.php/api/getBillTransactions`,
        {
          method: "POST",
          body: new URLSearchParams({
            billCode: p.billcode,
            userSecretKey: secret,
            billpaymentStatus: "1",
          }),
          signal: AbortSignal.timeout(8000),
        },
      );
      if (!response.ok) return reply("provider unavailable", 503);
      const transactions = await response.json();
      if (!Array.isArray(transactions)) {
        return reply("provider unavailable", 503);
      }
      const verified = transactions.filter((t) =>
        t.billpaymentStatus === "1" &&
        t.billExternalReferenceNo === p.order_id &&
        decimalCents(t.billpaymentAmount) === cents &&
        typeof t.billpaymentInvoiceNo === "string" &&
        /^[^\x00-\x1f]{1,128}$/.test(t.billpaymentInvoiceNo)
      );
      // The provider lookup, scoped to the stored bill and owner secret, is authoritative.
      // Never settle using an unverified transaction alias supplied by the callback.
      const paid = verified.find((t) =>
        t.billpaymentInvoiceNo === intent.transaction_id
      ) ??
        verified.find((t) =>
          t.billpaymentInvoiceNo === p.refno
        ) ?? (verified.length === 1 ? verified[0] : null);
      if (!paid) return reply("payment not verified", 409);
      const settled = await ctx.supabaseAdmin.rpc("settle_payment_intent", {
        p_intent: intent.id,
        p_bill: p.billcode,
        p_origin: origin,
        p_reference: p.order_id,
        p_invoice: paid.billpaymentInvoiceNo,
        p_amount_cents: cents,
      });
      if (settled.error) return reply("settlement unavailable", 503);
      if ((settled.data as any)?.status === "review_required") {
        return reply("payment requires review", 409);
      }
      if (
        !["settled", "already_settled"].includes((settled.data as any)?.status)
      ) return reply("settlement unavailable", 503);
      return reply("OK");
    } catch {
      return reply("service unavailable", 503);
    }
  };
}
