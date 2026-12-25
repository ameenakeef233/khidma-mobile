import { expectedFare, finitePositive } from "./quote.ts";
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "jsr:@supabase/server@^1";

interface ReqPayload {
  bookingId: string;
  fare: number;
}

const TOYYIBPAY_SECRET_KEY = Deno.env.get("TOYYIBPAY_SECRET_KEY") ?? "";
const TOYYIBPAY_CATEGORY_CODE = Deno.env.get("TOYYIBPAY_CATEGORY_CODE") ?? "";
const TOYYIBPAY_BASE_URL =
  Deno.env.get("TOYYIBPAY_BASE_URL") ?? "https://dev.toyyibpay.com";
const CALLBACK_URL = Deno.env.get("TOYYIBPAY_CALLBACK_URL") ?? "";
const RETURN_URL = Deno.env.get("TOYYIBPAY_RETURN_URL") ?? TOYYIBPAY_BASE_URL;

function sameCents(left: number, right: number): boolean {
  return Math.round(left * 100) === Math.round(right * 100);
}

console.info("server started");

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    const { bookingId, fare }: ReqPayload = await req.json();

    if (typeof bookingId !== "string" || !finitePositive(fare)) {
      return Response.json(
        { error: "A booking reference and valid amount are required." },
        { status: 400 },
      );
    }

    const expected = await expectedFare(ctx, bookingId);
    if (expected == null || !sameCents(fare, expected)) {
      return Response.json(
        { error: "The payment amount does not match the order." },
        { status: 409 },
      );
    }

    const amountCents = Math.round(fare * 100);

    const form = new URLSearchParams();
    form.set("userSecretKey", TOYYIBPAY_SECRET_KEY);
    form.set("categoryCode", TOYYIBPAY_CATEGORY_CODE);
    form.set("billName", "KHIDMA Payment");
    form.set("billDescription", `Payment for KHIDMA order ${bookingId}`);
    form.set("billPriceSetting", "1");
    form.set("billPayorInfo", "1");
    form.set("billAmount", String(amountCents));
    form.set("billReturnUrl", RETURN_URL);
    form.set("billCallbackUrl", CALLBACK_URL);
    form.set("billExternalReferenceNo", bookingId);
    form.set("billTo", "Khidma User");
    form.set("billEmail", "user@khidma.app");
    form.set("billPhone", "0100000000");

    const response = await fetch(
      `${TOYYIBPAY_BASE_URL}/index.php/api/createBill`,
      {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: form.toString(),
      },
    );

    const result = await response.json();
    const billCode = result?.[0]?.BillCode;

    if (!billCode) {
      console.error("ToyyibPay createBill error:", result);
      return Response.json({ error: "Unable to create payment bill." }, { status: 502 });
    }

    return Response.json({
      billCode,
      paymentUrl: `${TOYYIBPAY_BASE_URL}/${billCode}`,
    });
  }),
};
