import { expectedFare } from "./index.ts";

function context(order: Record<string, unknown>) {
  const query = {
    select: () => query,
    eq: () => query,
    single: () => Promise.resolve({ data: order, error: null }),
  };
  return { supabase: { from: () => query } };
}

Deno.test("seller shipping cannot create a KHIDMA payment link", async () => {
  const value = await expectedFare(context({
    status: "pending", payment_status: "unpaid", amount: 20,
    deal_method: "delivery", fulfillment_method: "seller", delivery_requests: null,
  }), "market:qa-order");
  if (value !== null) throw new Error("Seller-arranged shipping must stay direct payment");
});

Deno.test("meetup cannot create a payment link", async () => {
  const value = await expectedFare(context({
    status: "pending", payment_status: "unpaid", amount: 20,
    deal_method: "meetup", fulfillment_method: null, delivery_requests: null,
  }), "market:qa-order");
  if (value !== null) throw new Error("Meetup must stay chat only");
});

Deno.test("KHIDMA shipping quote includes item and runner fee", async () => {
  const value = await expectedFare(context({
    status: "pending", payment_status: "unpaid", amount: 20,
    deal_method: "delivery", fulfillment_method: "khidma",
    delivery_requests: { fare: 3, payment_status: "unpaid", status: "pending_payment" },
  }), "market:qa-order");
  if (value !== 23) throw new Error("Incorrect checkout total");
});
