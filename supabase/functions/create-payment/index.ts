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

function finitePositive(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value) && value > 0;
}

function sameCents(left: number, right: number): boolean {
  return Math.round(left * 100) === Math.round(right * 100);
}

export async function expectedFare(ctx: any, bookingId: string): Promise<number | null> {
  const [kind, id] = bookingId.includes(":")
    ? bookingId.split(":", 2)
    : ["transport", bookingId];
  if (!id) return null;

  if (kind === "transport") {
    const { data, error } = await ctx.supabase
      .from("transport_bookings")
      .select("status, payment_status, fare")
      .eq("id", id)
      .single();
    if (error || !data || data.payment_status !== "unpaid" ||
        data.status === "cancelled" || data.status === "rejected") return null;
    return finitePositive(Number(data.fare)) ? Number(data.fare) : null;
  }

  if (kind === "carpool") {
    const { data, error } = await ctx.supabase
      .from("carpool_bookings")
      .select("status, payment_status, seats_requested, carpool_rides(price_per_seat, status)")
      .eq("id", id)
      .single();
    const ride = data?.carpool_rides;
    const total = Number(data?.seats_requested) * Number(ride?.price_per_seat);
    if (error || !data || data.payment_status !== "unpaid" ||
        !["accepted", "completed"].includes(data.status) ||
        ride?.status === "cancelled" || !finitePositive(total)) return null;
    return total;
  }

  if (kind === "delivery") {
    const { data, error } = await ctx.supabase
      .from("delivery_requests")
      .select("status, payment_status, fare, item_cost")
      .eq("id", id)
      .single();
    const total = Number(data?.fare) + Number(data?.item_cost ?? 0);
    if (error || !data || data.payment_status !== "unpaid" ||
        data.status === "cancelled" || data.status === "rejected" ||
        !finitePositive(total)) return null;
    return total;
  }

  if (kind === "market") {
    const { data, error } = await ctx.supabase
      .from("marketplace_orders")
      .select("status, payment_status, amount, deal_method, fulfillment_method, delivery_requests(fare, item_cost, status, payment_status)")
      .eq("id", id)
      .single();
    const delivery = data?.delivery_requests;
    const total = Number(data?.amount) + (delivery ? Number(delivery.fare) : 0);
    if (error || !data || data.deal_method === "meetup" || data.fulfillment_method === "seller" ||
        data.status !== "pending" || data.payment_status !== "unpaid" ||
        (delivery && (delivery.payment_status !== "unpaid" ||
          ["cancelled", "rejected"].includes(delivery.status))) ||
        !finitePositive(total)) return null;
    return total;
  }
  return null;
}

console.info("server started");

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    const { bookingId, fare }: ReqPayload = await req.json();

    if (typeof bookingId !== "string" || !finitePositive(fare)) {
      return Response.json(
        { error: "bookingId dan fare diperlukan." },
        { status: 400 },
      );
    }

    const expected = await expectedFare(ctx, bookingId);
    if (expected == null || !sameCents(fare, expected)) {
      return Response.json(
        { error: "Jumlah bayaran tidak sepadan dengan tempahan." },
        { status: 409 },
      );
    }

    const amountCents = Math.round(fare * 100);

    const form = new URLSearchParams();
    form.set("userSecretKey", TOYYIBPAY_SECRET_KEY);
    form.set("categoryCode", TOYYIBPAY_CATEGORY_CODE);
    form.set("billName", "Khidma Transport Fare");
    form.set("billDescription", `Bayaran tambang untuk booking ${bookingId}`);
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
      return Response.json({ error: "Gagal jana bill." }, { status: 502 });
    }

    return Response.json({
      billCode,
      paymentUrl: `${TOYYIBPAY_BASE_URL}/${billCode}`,
    });
  }),
};
