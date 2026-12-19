import {
  type ApiContext,
  type ApiDependencies,
  coordinate,
  defaultDependencies,
  json,
  readUserRequest,
  requestBudget,
} from "../_shared/api_security.ts";

function validPoint(
  value: unknown,
): value is { latitude: number; longitude: number } {
  if (!value || typeof value !== "object") return false;
  const point = value as Record<string, unknown>;
  return coordinate(point.latitude, point.longitude);
}

export function createRouteHandler(
  deps: ApiDependencies = defaultDependencies,
) {
  return async (request: Request, context: ApiContext): Promise<Response> => {
    const body = await readUserRequest(request, context);
    if (body instanceof Response) return body;
    if (!validPoint(body.origin) || !validPoint(body.destination)) {
      return json({
        error: "Valid origin and destination coordinates are required.",
      }, 400);
    }
    const key = deps.env("ROUTES_API_KEY");
    if (!key) return json({ error: "Routes service is not configured." }, 503);
    const limited = await requestBudget(context, "route");
    if (limited) return limited;
    try {
      const response = await deps.fetch(
        "https://routes.googleapis.com/directions/v2:computeRoutes",
        {
          method: "POST",
          signal: AbortSignal.timeout(8000),
          headers: {
            "Content-Type": "application/json",
            "X-Goog-Api-Key": key,
            "X-Goog-FieldMask":
              "routes.distanceMeters,routes.duration,routes.polyline.encodedPolyline",
          },
          body: JSON.stringify({
            origin: { location: { latLng: body.origin } },
            destination: { location: { latLng: body.destination } },
            travelMode: "DRIVE",
            routingPreference: "TRAFFIC_AWARE",
          }),
        },
      );
      if (!response.ok) {
        return json({ error: "Unable to calculate a driving route." }, 502);
      }
      const data = await response.json();
      const route = data.routes?.[0];
      if (!route) return json({ error: "No driving route was found." }, 404);
      if (
        typeof route.distanceMeters !== "number" ||
        !Number.isFinite(route.distanceMeters) || route.distanceMeters < 0
      ) {
        return json({ error: "Invalid route response." }, 502);
      }
      return json({
        distanceKm: route.distanceMeters / 1000,
        duration: route.duration,
        encodedPolyline: route.polyline?.encodedPolyline ?? "",
      });
    } catch {
      return json({ error: "Unable to calculate a driving route." }, 502);
    }
  };
}
