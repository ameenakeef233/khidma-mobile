import { createClient } from "jsr:@supabase/supabase-js@2";
import { createHash } from "node:crypto";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL") ?? "",
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
);

function callbackIsAuthentic(params: Record<string, string>): boolean {
  const secret = Deno.env.get("TOYYIBPAY_SECRET_KEY") ?? "";
  const status = params["status"] ?? "";
  const orderId = params["order_id"] ?? "";
  const refno = params["refno"] ?? "";
  const received = (params["hash"] ?? "").toLowerCase();
  if (!secret || !status || !orderId || !refno || !received) return false;
  const expected = createHash("md5")
    .update(`${secret}${status}${orderId}${refno}ok`)
    .digest("hex");
  return expected === received;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("method not allowed", { status: 405 });
  }
  const contentType = req.headers.get("content-type") ?? "";
  let params: Record<string, string> = {};

  if (contentType.includes("multipart/form-data")) {
    const formData = await req.formData();
    for (const [key, value] of formData.entries()) {
      params[key] = value.toString();
    }
  } else if (contentType.includes("application/x-www-form-urlencoded")) {
    const text = await req.text();
    params = Object.fromEntries(new URLSearchParams(text));
  } else {
    try {
      params = await req.json();
    } catch (_) {
      params = {};
    }
  }

  console.log("Final parsed params:", JSON.stringify(params));

  const bookingId = params["order_id"] ?? params["billExternalReferenceNo"];
  const statusId = params["status_id"] ?? params["status"];

  if (!bookingId) {
    return new Response("missing order_id", { status: 400 });
  }
  if (!callbackIsAuthentic(params)) {
    console.warn("Rejected unauthenticated ToyyibPay callback", bookingId);
    return new Response("invalid callback", { status: 401 });
  }

  if (statusId === "1") {
    if (bookingId.startsWith("delivery:")) {
      const deliveryId = bookingId.replace("delivery:", "");
      const { error } = await supabase
        .from("delivery_requests")
        .update({ payment_status: "paid", payment_method: "toyyibpay" })
        .eq("id", deliveryId)
        .eq("payment_status", "unpaid")
        .not("status", "in", "(cancelled,rejected)");
      if (error) {
        console.error("Failed to update delivery request:", error);
        return new Response("db error", { status: 500 });
      }
    } else if (bookingId.startsWith("carpool:")) {
      const carpoolBookingId = bookingId.replace("carpool:", "");
      const { error } = await supabase
        .from("carpool_bookings")
        .update({ payment_status: "paid", payment_method: "toyyibpay" })
        .eq("id", carpoolBookingId)
        .eq("payment_status", "unpaid")
        .neq("status", "cancelled");
      if (error) {
        console.error("Failed to update carpool booking:", error);
        return new Response("db error", { status: 500 });
      }
    } else if (bookingId.startsWith("market:")) {
      const orderId = bookingId.replace("market:", "");
      const { data: orderRow, error } = await supabase
        .from("marketplace_orders")
        .update({ payment_status: "paid", payment_method: "toyyibpay" })
        .eq("id", orderId)
        .eq("status", "pending")
        .eq("payment_status", "unpaid")
        .select("listing_id, delivery_request_id")
        .maybeSingle();
      if (error) {
        console.error("Failed to update marketplace order:", error);
        return new Response("db error", { status: 500 });
      }
      if (orderRow?.listing_id) {
        await supabase
          .from("marketplace_listings")
          .update({ status: "sold" })
          .eq("id", orderRow.listing_id);
      }
      if (orderRow?.delivery_request_id) {
        await supabase
          .from("delivery_requests")
          .update({
            payment_status: "paid",
            payment_method: "toyyibpay",
            status: "finding_driver",
          })
          .eq("id", orderRow.delivery_request_id)
          .eq("payment_status", "unpaid")
          .eq("status", "pending_payment");
      }
    } else {
      const { error } = await supabase
        .from("transport_bookings")
        .update({ payment_status: "paid", payment_method: "toyyibpay" })
        .eq("id", bookingId)
        .eq("payment_status", "unpaid")
        .neq("status", "cancelled");
      if (error) {
        console.error("Failed to update booking:", error);
        return new Response("db error", { status: 500 });
      }
    }
  }

  return new Response("OK", { status: 200 });
});
