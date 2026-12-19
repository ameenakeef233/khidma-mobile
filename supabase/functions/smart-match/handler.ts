import {
  type ApiContext,
  type ApiDependencies,
  coordinate,
  defaultDependencies,
  json,
  readUserRequest,
  requestBudget,
} from "../_shared/api_security.ts";

interface Ride {
  id: string;
  driver_id: string;
  pickup_name: string;
  destination_name: string;
  pickup_lat: number;
  pickup_lng: number;
  destination_lat: number;
  destination_lng: number;
  departure_at: string;
  price_per_seat: number;
  seats_remaining: number;
}
interface RideQuery
  extends PromiseLike<{ data: Ride[] | null; error: unknown }> {
  select(fields: string): RideQuery;
  eq(field: string, value: string): RideQuery;
  gt(field: string, value: number): RideQuery;
  gte(field: string, value: string): RideQuery;
  lte(field: string, value: string): RideQuery;
  order(field: string): RideQuery;
  limit(count: number): RideQuery;
}
interface RideClient {
  from(table: string): RideQuery;
}
function km(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const radians = Math.PI / 180;
  const a = Math.sin((lat2 - lat1) * radians / 2) ** 2 +
    Math.cos(lat1 * radians) * Math.cos(lat2 * radians) *
      Math.sin((lng2 - lng1) * radians / 2) ** 2;
  return 6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(Math.max(0, 1 - a)));
}

export function createMatchHandler(
  deps: ApiDependencies = defaultDependencies,
) {
  return async (request: Request, context: ApiContext): Promise<Response> => {
    const body = await readUserRequest(request, context);
    if (body instanceof Response) return body;
    const {
      pickupLat,
      pickupLng,
      destinationLat,
      destinationLng,
      soloFare,
      soloEtaMinutes,
    } = body;
    if (
      !coordinate(pickupLat, pickupLng) ||
      !coordinate(destinationLat, destinationLng) ||
      typeof soloFare !== "number" || !Number.isFinite(soloFare) ||
      soloFare <= 0 || soloFare > 1000 ||
      typeof soloEtaMinutes !== "number" || !Number.isFinite(soloEtaMinutes) ||
      soloEtaMinutes < 0 || soloEtaMinutes > 1440
    ) {
      return json({ error: "Invalid ride request." }, 400);
    }
    const limited = await requestBudget(context, "smart_match");
    if (limited) return limited;
    try {
      const now = new Date();
      // The caller's RLS policies apply; never query all rides through an admin client.
      const { data, error } = await (context.supabase as RideClient).from(
        "carpool_rides",
      )
        .select(
          "id,driver_id,pickup_name,destination_name,pickup_lat,pickup_lng,destination_lat,destination_lng,departure_at,price_per_seat,seats_remaining",
        )
        .eq("status", "open").gt("seats_remaining", 0).gte(
          "departure_at",
          now.toISOString(),
        )
        .lte("departure_at", new Date(now.getTime() + 7200000).toISOString())
        .order("departure_at").limit(100);
      if (error) return json({ error: "Unable to find rides." }, 503);
      const best = (data ?? []).find((ride) =>
        km(
            pickupLat as number,
            pickupLng as number,
            ride.pickup_lat,
            ride.pickup_lng,
          ) <= 2 &&
        km(
            destinationLat as number,
            destinationLng as number,
            ride.destination_lat,
            ride.destination_lng,
          ) <= 1.5
      );
      if (!best) return json({ match: null });
      const wait = Math.max(
        0,
        Math.round((Date.parse(best.departure_at) - now.getTime()) / 60000),
      );
      const savings = (soloFare - Number(best.price_per_seat)).toFixed(2);
      let explanation =
        `Carpool ni jimat RM${savings}, cuma tambah ${wait} minit je.`;
      const key = deps.env("GEMINI_API_KEY");
      if (key) {
        try {
          const result = await deps.fetch(
            "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent",
            {
              method: "POST",
              signal: AbortSignal.timeout(5000),
              headers: {
                "Content-Type": "application/json",
                "X-Goog-Api-Key": key,
              },
              body: JSON.stringify({
                contents: [{
                  parts: [{
                    text:
                      `Recommend this carpool in one friendly Manglish sentence under 20 words. Solo RM${
                        soloFare.toFixed(2)
                      }, carpool RM${
                        Number(best.price_per_seat).toFixed(2)
                      }, savings RM${savings}, extra wait ${wait} minutes. No quotes or markdown.`,
                  }],
                }],
                generationConfig: { maxOutputTokens: 80 },
              }),
            },
          );
          if (result.ok) {
            const data = await result.json();
            const text = data.candidates?.[0]?.content?.parts?.[0]?.text;
            if (typeof text === "string" && text.trim()) {
              explanation = text.trim().slice(0, 300);
            }
          }
        } catch {
          /* Keep the local explanation when the provider is unavailable. */
        }
      }
      return json({
        match: {
          rideId: best.id,
          driverId: best.driver_id,
          pickupName: best.pickup_name,
          destinationName: best.destination_name,
          departureAt: best.departure_at,
          pricePerSeat: best.price_per_seat,
          seatsRemaining: best.seats_remaining,
        },
        explanation,
      });
    } catch {
      return json({ error: "Unable to find rides." }, 503);
    }
  };
}
