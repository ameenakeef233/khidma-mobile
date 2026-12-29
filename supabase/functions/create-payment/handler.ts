import { expectedFare, finitePositive } from "./quote.ts";
import {
  ApiContext,
  ApiDependencies,
  defaultDependencies,
  json,
  readUserRequest,
} from "../_shared/api_security.ts";

export const validReference = (value: unknown): value is string =>
  typeof value === "string" &&
  /^(?:(?:delivery|carpool|market):)?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
    .test(value);
export function paymentOrigin(deps: ApiDependencies): string | null {
  const origin = deps.env("TOYYIBPAY_BASE_URL") ?? "https://dev.toyyibpay.com";
  return ["https://dev.toyyibpay.com", "https://toyyibpay.com"].includes(origin)
    ? origin
    : null;
}
export function createPaymentHandler(
  deps: ApiDependencies = defaultDependencies,
) {
  return async (req: Request, ctx: ApiContext): Promise<Response> => {
    const body = await readUserRequest(req, ctx);
    if (body instanceof Response) return body;
    const { bookingId, fare } = body;
    if (
      !validReference(bookingId) || !finitePositive(fare) ||
      !Number.isSafeInteger(Math.round(fare * 100))
    ) {
      return json({
        error: "A booking reference and valid amount are required.",
      }, 400);
    }
    const amountCents = Math.round(fare * 100);
    const expected = await expectedFare(ctx, bookingId);
    if (expected == null || Math.round(expected * 100) !== amountCents) {
      return json(
        { error: "The payment amount does not match the order." },
        409,
      );
    }
    const origin = paymentOrigin(deps);
    const secret = deps.env("TOYYIBPAY_SECRET_KEY");
    const category = deps.env("TOYYIBPAY_CATEGORY_CODE");
    const callback = deps.env("TOYYIBPAY_CALLBACK_URL");
    const returnUrl = deps.env("TOYYIBPAY_RETURN_URL") ?? origin;
    if (
      !origin || !secret || !category || !callback?.startsWith("https://") ||
      !returnUrl?.startsWith("https://")
    ) {
      return json({ error: "Payment service temporarily unavailable." }, 503);
    }
    let intent: any;
    try {
      const reserved = await ctx.supabaseAdmin.rpc("reserve_payment_intent", {
        p_actor: ctx.userClaims!.id,
        p_reference: bookingId,
        p_expected_cents: amountCents,
        p_origin: origin,
      });
      if (reserved.error || !reserved.data) {
        return json(
          { error: "The payment quote changed or is unavailable." },
          409,
        );
      }
      intent = reserved.data;
      if (
        intent.status === "ready" &&
        /^[A-Za-z0-9_-]{1,64}$/.test(intent.bill_code)
      ) {
        return json({
          billCode: intent.bill_code,
          paymentUrl: `${origin}/${intent.bill_code}`,
        });
      }
      if (intent.reused) {
        return json({
          error: "Payment is being prepared. Please retry shortly.",
        }, 409);
      }
      const expiry = new Intl.DateTimeFormat("en-GB", {
        timeZone: "Asia/Kuala_Lumpur",
        day: "2-digit",
        month: "2-digit",
        year: "numeric",
        hour: "2-digit",
        minute: "2-digit",
        second: "2-digit",
        hourCycle: "h23",
      }).format(new Date(intent.expires_at)).replace(/\//g, "-").replace(
        ",",
        "",
      );
      const form = new URLSearchParams({
        userSecretKey: secret,
        categoryCode: category,
        billName: "KHIDMA Payment",
        billDescription: `Payment for KHIDMA order ${bookingId}`,
        billPriceSetting: "1",
        billPayorInfo: "0",
        billAmount: String(amountCents),
        billReturnUrl: returnUrl,
        billCallbackUrl: callback,
        billExternalReferenceNo: bookingId,
        billExpiryDate: expiry,
      });
      const response = await deps.fetch(`${origin}/index.php/api/createBill`, {
        method: "POST",
        body: form,
        signal: AbortSignal.timeout(8000),
      });
      const result = response.ok ? await response.json() : null;
      const billCode = result?.[0]?.BillCode;
      if (
        typeof billCode !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(billCode)
      ) throw new Error("Invalid provider bill");
      const bound = await ctx.supabaseAdmin.rpc("bind_payment_bill", {
        p_intent: intent.id,
        p_bill: billCode,
      });
      if (bound.error) throw new Error("Unable to bind bill");
      return json({ billCode, paymentUrl: `${origin}/${billCode}` });
    } catch {
      if (intent?.id) {
        try {
          await ctx.supabaseAdmin.rpc("fail_payment_intent", {
            p_intent: intent.id,
          });
        } catch {
          /* Remains reserved until expiry; never return an unbound bill. */
        }
      }
      return json(
        { error: "Unable to create payment bill. Please retry." },
        502,
      );
    }
  };
}
