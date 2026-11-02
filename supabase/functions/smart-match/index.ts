import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "jsr:@supabase/server@^1";
import { createClient } from "jsr:@supabase/supabase-js@2";

interface ReqPayload {
  pickupLat: number;
  pickupLng: number;
  destinationLat: number;
  destinationLng: number;
  soloFare: number;
  soloEtaMinutes: number;
}

const GEMINI_API_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";

const supabaseAdmin = createClient(
  Deno.env.get("SUPABASE_URL") ?? "",
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
);

function haversineKm(lat1: number, lng1: number, lat2: number, lng2: number) {
  const R = 6371;
  const dLat = (lat2 - lat1) * Math.PI / 180;
  const dLng = (lng2 - lng1) * Math.PI / 180;
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(lat1 * Math.PI / 180) * Math.cos(lat2 * Math.PI / 180) *
      Math.sin(dLng / 2) ** 2;
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return R * c;
}

async function generateExplanation(
  soloFare: number,
  carpoolFare: number,
  waitMinutes: number,
): Promise<string> {
  const savings = (soloFare - carpoolFare).toFixed(2);
  const prompt =
    `Generate ONE short friendly sentence in casual Manglish (Malay-English mix) recommending a carpool ride to a Malaysian student. ` +
    `Solo fare: RM${soloFare.toFixed(2)}, Carpool fare: RM${carpoolFare.toFixed(2)} (save RM${savings}), extra wait: ${waitMinutes} minutes. ` +
    `Keep it under 20 words, no quotes, no markdown.`;

  try {
    const response = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${GEMINI_API_KEY}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ contents: [{ parts: [{ text: prompt }] }] }),
      },
    );
    const data = await response.json();
    const text = data?.candidates?.[0]?.content?.parts?.[0]?.text as
      | string
      | undefined;
    return text?.trim() ??
      `Carpool ni jimat RM${savings}, cuma tambah ${waitMinutes} minit je.`;
  } catch (_) {
    return `Carpool ni jimat RM${savings}, cuma tambah ${waitMinutes} minit je.`;
  }
}

export default {
  fetch: withSupabase({ auth: ["publishable", "secret"] }, async (req, _ctx) => {
    const {
      pickupLat,
      pickupLng,
      destinationLat,
      destinationLng,
      soloFare,
      soloEtaMinutes: _soloEtaMinutes,
    }: ReqPayload = await req.json();

    const now = new Date();
    const twoHoursLater = new Date(now.getTime() + 2 * 60 * 60 * 1000);

    console.log("Server 'now' (UTC):", now.toISOString());

    const { data: allOpenRides, error: debugError } = await supabaseAdmin
      .from("carpool_rides")
      .select("id, status, departure_at, seats_remaining, pickup_name, destination_name")
      .eq("status", "open");

    console.log("ALL open rides (no time filter):", JSON.stringify(allOpenRides));
    if (debugError) console.error("Debug query error:", debugError);

    const { data: rides, error } = await supabaseAdmin
      .from("carpool_rides")
      .select("*")
      .eq("status", "open")
      .gt("seats_remaining", 0)
      .gte("departure_at", now.toISOString())
      .lte("departure_at", twoHoursLater.toISOString());

    if (error) {
      console.error("Query error:", error);
      return Response.json({ match: null });
    }

    console.log("Rides found before filter:", rides?.length ?? 0);
    if (rides) {
      for (const r of rides) {
        console.log(
          "Ride:", r.id,
          "status:", r.status,
          "departure:", r.departure_at,
          "pickup:", r.pickup_lat, r.pickup_lng,
          "dest:", r.destination_lat, r.destination_lng,
        );
      }
    }
    const candidates = (rides ?? []).filter((ride: any) => {
      const pickupDist = haversineKm(pickupLat, pickupLng, ride.pickup_lat, ride.pickup_lng);
      const destDist = haversineKm(destinationLat, destinationLng, ride.destination_lat, ride.destination_lng);
      return pickupDist <= 2 && destDist <= 1.5;
    });
    console.log("Candidates after distance filter:", candidates.length);
    if (candidates.length === 0) {
      return Response.json({ match: null });
    }

    candidates.sort((a: any, b: any) =>
      new Date(a.departure_at).getTime() - new Date(b.departure_at).getTime()
    );
    const best = candidates[0];

    const waitMinutes = Math.max(
      0,
      Math.round((new Date(best.departure_at).getTime() - now.getTime()) / 60000),
    );

    const explanation = await generateExplanation(soloFare, best.price_per_seat, waitMinutes);

    return Response.json({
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
  }),
};