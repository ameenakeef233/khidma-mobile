import {
  type ApiContext,
  type ApiDependencies,
  boundedString,
  coordinate,
  defaultDependencies,
  json,
  readUserRequest,
  requestBudget,
} from "../_shared/api_security.ts";

export function createLocationHandler(
  deps: ApiDependencies = defaultDependencies,
) {
  return async (request: Request, context: ApiContext): Promise<Response> => {
    const body = await readUserRequest(request, context);
    if (body instanceof Response) return body;
    const { action, input, sessionToken, placeId, latitude, longitude } = body;
    let scope: string;
    let url: URL;
    let options: RequestInit;
    let keyName: string;
    if (action === "autocomplete") {
      if (
        !boundedString(input, 200) || !boundedString(sessionToken, 128) ||
        !coordinate(latitude, longitude)
      ) {
        return json({ error: "Invalid autocomplete request." }, 400);
      }
      scope = "location_autocomplete";
      keyName = "GOOGLE_PLACES_API_KEY";
      url = new URL("https://places.googleapis.com/v1/places:autocomplete");
      options = {
        method: "POST",
        body: JSON.stringify({
          input: input.trim(),
          sessionToken,
          locationBias: {
            circle: { center: { latitude, longitude }, radius: 10000 },
          },
          origin: { latitude, longitude },
        }),
      };
    } else if (action === "place-details") {
      if (!boundedString(placeId, 512)) {
        return json({ error: "Place ID is required." }, 400);
      }
      scope = "location_details";
      keyName = "GOOGLE_PLACES_API_KEY";
      url = new URL(
        `https://places.googleapis.com/v1/places/${
          encodeURIComponent(placeId)
        }`,
      );
      options = {
        headers: {
          "X-Goog-FieldMask": "id,displayName,formattedAddress,location",
        },
      };
    } else if (action === "reverse-geocode") {
      if (!coordinate(latitude, longitude)) {
        return json({ error: "Valid coordinates are required." }, 400);
      }
      scope = "location_reverse";
      keyName = "GOOGLE_GEOCODING_API_KEY";
      url = new URL("https://maps.googleapis.com/maps/api/geocode/json");
      url.searchParams.set("latlng", `${latitude},${longitude}`);
      options = {};
    } else {
      return json({ error: "Unsupported location action." }, 400);
    }
    const key = deps.env(keyName);
    if (!key) {
      return json({ error: "Location service is not configured." }, 503);
    }
    const limited = await requestBudget(context, scope);
    if (limited) return limited;
    const headers = new Headers(options.headers);
    if (action === "reverse-geocode") url.searchParams.set("key", key);
    else headers.set("X-Goog-Api-Key", key);
    if (options.body) headers.set("Content-Type", "application/json");
    try {
      const result = await deps.fetch(url, {
        ...options,
        headers,
        signal: AbortSignal.timeout(8000),
      });
      if (!result.ok) {
        return json({ error: "Location provider is unavailable." }, 502);
      }
      const data = await result.json();
      if (action === "autocomplete") {
        return json({
          suggestions: Array.isArray(data.suggestions) ? data.suggestions : [],
        });
      }
      if (action === "place-details") {
        const location = data.location;
        if (!coordinate(location?.latitude, location?.longitude)) {
          return json({ error: "This location has no coordinates." }, 404);
        }
        return json({
          placeId: data.id ?? placeId,
          name: data.displayName?.text ?? "Selected location",
          address: data.formattedAddress ?? "",
          latitude: location.latitude,
          longitude: location.longitude,
        });
      }
      if (!["OK", "ZERO_RESULTS"].includes(data.status)) {
        return json({ error: "Location provider is unavailable." }, 502);
      }
      return json({
        address: data.results?.[0]?.formatted_address ?? "Current Location",
      });
    } catch {
      return json({ error: "Location request failed." }, 502);
    }
  };
}
