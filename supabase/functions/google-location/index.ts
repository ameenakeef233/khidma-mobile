import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "jsr:@supabase/server@^1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function response(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function validCoordinate(lat: unknown, lng: unknown): boolean {
  return (
    typeof lat === "number" &&
    typeof lng === "number" &&
    Number.isFinite(lat) &&
    Number.isFinite(lng) &&
    lat >= -90 &&
    lat <= 90 &&
    lng >= -180 &&
    lng <= 180
  );
}

export default {
  fetch: withSupabase(
    { auth: ["publishable", "secret"] },
    async (request) => {
      if (request.method === "OPTIONS") {
        return new Response("ok", { headers: corsHeaders });
      }

      if (request.method !== "POST") {
        return response({ error: "Method not allowed." }, 405);
      }

      try {
        const body = await request.json();
        const { action } = body;

        if (action === "autocomplete") {
          const apiKey = Deno.env.get("GOOGLE_PLACES_API_KEY");
          if (!apiKey) {
            return response({ error: "Google Places is not configured." }, 500);
          }

          const { input, sessionToken, latitude, longitude } = body;

          if (
            typeof input !== "string" ||
            !input.trim() ||
            typeof sessionToken !== "string" ||
            !validCoordinate(latitude, longitude)
          ) {
            return response({ error: "Invalid autocomplete request." }, 400);
          }

          const googleResponse = await fetch(
            "https://places.googleapis.com/v1/places:autocomplete",
            {
              method: "POST",
              headers: {
                "Content-Type": "application/json",
                "X-Goog-Api-Key": apiKey,
              },
              body: JSON.stringify({
                input: input.trim(),
                sessionToken,
                locationBias: {
                  circle: {
                    center: { latitude, longitude },
                    radius: 10000,
                  },
                },
                origin: { latitude, longitude },
              }),
            },
          );

          const data = await googleResponse.json();

          if (!googleResponse.ok) {
            console.error("Google autocomplete error:", data);
            return response(
              { error: "Unable to search for locations." },
              googleResponse.status,
            );
          }

          return response(data);
        }

        if (action === "place-details") {
          const apiKey = Deno.env.get("GOOGLE_PLACES_API_KEY");
          if (!apiKey) {
            return response({ error: "Google Places is not configured." }, 500);
          }

          const { placeId } = body;

          if (typeof placeId !== "string" || !placeId.trim()) {
            return response({ error: "Place ID is required." }, 400);
          }

          const googleResponse = await fetch(
            `https://places.googleapis.com/v1/places/${encodeURIComponent(placeId)}`,
            {
              headers: {
                "X-Goog-Api-Key": apiKey,
                "X-Goog-FieldMask":
                  "id,displayName,formattedAddress,location",
              },
            },
          );

          const data = await googleResponse.json();

          if (!googleResponse.ok) {
            console.error("Google place details error:", data);
            return response(
              { error: "Unable to retrieve location details." },
              googleResponse.status,
            );
          }

          const location = data.location;

          if (
            typeof location?.latitude !== "number" ||
            typeof location?.longitude !== "number"
          ) {
            return response(
              { error: "This location does not have coordinates." },
              404,
            );
          }

          return response({
            placeId: data.id ?? placeId,
            name: data.displayName?.text ?? "Selected location",
            address: data.formattedAddress ?? "",
            latitude: location.latitude,
            longitude: location.longitude,
          });
        }

        if (action === "reverse-geocode") {
          const apiKey = Deno.env.get("GOOGLE_GEOCODING_API_KEY");
          if (!apiKey) {
            return response(
              { error: "Google Geocoding is not configured." },
              500,
            );
          }

          const { latitude, longitude } = body;

          if (!validCoordinate(latitude, longitude)) {
            return response(
              { error: "Valid coordinates are required." },
              400,
            );
          }

          const url = new URL(
            "https://maps.googleapis.com/maps/api/geocode/json",
          );

          url.searchParams.set("latlng", `${latitude},${longitude}`);
          url.searchParams.set("key", apiKey);

          const googleResponse = await fetch(url);
          const data = await googleResponse.json();

          if (!googleResponse.ok || data.status === "REQUEST_DENIED") {
            console.error("Google reverse geocoding error:", data);
            return response(
              { error: "Unable to retrieve the current address." },
              502,
            );
          }

          const address = data.results?.[0]?.formatted_address;

          return response({
            address:
              typeof address === "string" && address.length > 0
                ? address
                : "Current Location",
          });
        }

        return response({ error: "Unsupported location action." }, 400);
      } catch (error) {
        console.error("Google location function error:", error);
        return response({ error: "Location request failed." }, 500);
      }
    },
  ),
};
