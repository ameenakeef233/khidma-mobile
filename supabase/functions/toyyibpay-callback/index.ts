import { createClient } from "jsr:@supabase/supabase-js@2";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL") ?? "",
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
);

Deno.serve(async (req) => {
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

  if (statusId === "1") {
    if (bookingId.startsWith("delivery:")) {
      const deliveryId = bookingId.replace("delivery:", "");
      const { error } = await supabase
        .from("delivery_requests")
        .update({ payment_status: "paid", payment_method: "toyyibpay" })
        .eq("id", deliveryId);
      if (error) {
        console.error("Failed to update delivery request:", error);
        return new Response("db error", { status: 500 });
      }
    } else if (bookingId.startsWith("carpool:")) {
      const carpoolBookingId = bookingId.replace("carpool:", "");
      const { error } = await supabase
        .from("carpool_bookings")
        .update({ payment_status: "paid", payment_method: "toyyibpay" })
        .eq("id", carpoolBookingId);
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
        .select("listing_id, delivery_request_id")
        .single();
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
          .eq("id", orderRow.delivery_request_id);
      }
    } else {
      const { error } = await supabase
        .from("transport_bookings")
        .update({ payment_status: "paid", payment_method: "toyyibpay" })
        .eq("id", bookingId);
      if (error) {
        console.error("Failed to update booking:", error);
        return new Response("db error", { status: 500 });
      }
    }
  }

  return new Response("OK", { status: 200 });
});