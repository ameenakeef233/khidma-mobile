export function finitePositive(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value) && value > 0;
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
      .select("status, payment_status, fare, item_cost, category")
      .eq("id", id)
      .single();
    const total = Number(data?.fare) + Number(data?.item_cost ?? 0);
    if (error || !data || data.payment_status !== "unpaid" ||
        data.status === "cancelled" || data.status === "rejected" ||
        (["food", "essentials"].includes(data.category) &&
          (data.item_cost == null || data.status === "awaiting_approval")) ||
        !finitePositive(total)) return null;
    return total;
  }

  if (kind === "market") {
    const { data, error } = await ctx.supabase
      .from("marketplace_orders")
      .select("status, payment_status, amount, shipping_fee, deal_method, fulfillment_method, delivery_requests(fare, item_cost, status, payment_status)")
      .eq("id", id)
      .single();
    const delivery = data?.delivery_requests;
    const deferred = data?.shipping_fee != null;
    const shipping = deferred ? Number(data.shipping_fee) : delivery ? Number(delivery.fare) : 0;
    const total = Number(data?.amount) + shipping;
    if (error || !data || data.deal_method === "meetup" ||
        (!deferred && data.fulfillment_method === "seller") ||
        !Number.isFinite(shipping) || shipping < 0 ||
        data.status !== "pending" || data.payment_status !== "unpaid" ||
        (delivery && (delivery.payment_status !== "unpaid" ||
          ["cancelled", "rejected"].includes(delivery.status))) ||
        !finitePositive(total)) return null;
    return total;
  }
  return null;
}
