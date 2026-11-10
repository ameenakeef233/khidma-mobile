type Coordinate = { latitude: number; longitude: number }

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  if (request.method !== 'POST') return response({ error: 'Method not allowed.' }, 405)

  const apiKey = Deno.env.get('ROUTES_API_KEY')
  if (!apiKey) return response({ error: 'Routes service is not configured.' }, 500)

  try {
    const { origin, destination } = await request.json()
    if (!isCoordinate(origin) || !isCoordinate(destination)) {
      return response({ error: 'Origin and destination coordinates are required.' }, 400)
    }

    const googleResponse = await fetch('https://routes.googleapis.com/directions/v2:computeRoutes', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': apiKey,
        'X-Goog-FieldMask': 'routes.distanceMeters,routes.duration,routes.polyline.encodedPolyline',
      },
      body: JSON.stringify({
        origin: waypoint(origin),
        destination: waypoint(destination),
        travelMode: 'DRIVE',
        routingPreference: 'TRAFFIC_AWARE',
      }),
    })
if (!googleResponse.ok) {
  const errorBody = await googleResponse.text()

  console.error('Google Routes API error:', {
    status: googleResponse.status,
    response: errorBody,
  })

  return response(
    {
      error: 'Unable to calculate a driving route.',
      googleStatus: googleResponse.status,
      googleError: errorBody,
    },
    googleResponse.status,
  )
}
    const payload = await googleResponse.json()
    const route = payload.routes?.[0]
    if (!route) return response({ error: 'No driving route was found.' }, 404)
    return response({
      distanceKm: route.distanceMeters / 1000,
      duration: route.duration,
      encodedPolyline: route.polyline?.encodedPolyline ?? '',
    })
} catch (error) {
  console.error('Compute route unexpected error:', error)

  return response({ error: 'Unable to calculate a driving route.' }, 500)
}
})

function waypoint(coordinate: Coordinate) {
  return { location: { latLng: coordinate } }
}

function isCoordinate(value: unknown): value is Coordinate {
  if (!value || typeof value !== 'object') return false
  const coordinate = value as Record<string, unknown>
  return typeof coordinate.latitude === 'number' && typeof coordinate.longitude === 'number'
}

function response(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  })
}
