# UiTM Jasin location verification — 11 December 2026

These are public venue/geofence inputs prepared for review and local tests. Nothing in this folder has been deployed to production.

## Campus geofence

- UiTM identifies Kampus Jasin at 77300 Merlimau, Melaka: [official campus location](https://melaka.uitm.edu.my/index.php/en/component/content/article/557-lokasi-uitm-melaka?Itemid=286).
- Its [published location map](https://melaka.uitm.edu.my/images/lokasi/lokasi-kjm.jpg) labels the campus at approximately 2.22657 N, 102.45464 E. This point is inside the configured outline.
- [OpenStreetMap way 913262495](https://www.openstreetmap.org/way/913262495), version 2, supplies the 11-vertex mapped university perimeter. The public OSM API was fetched on 11 December 2026; vertices are retained in `verified_locations.json` in longitude/latitude order, with source/version provenance.
- The existing Google location service independently resolves UiTM Cawangan Melaka Kampus Jasin (`ChIJwz1oTZDC0TERoSa6ThYdayE`) to the public entrance at 2.2213407 N, 102.4531015 E. It is inside the outline.
- Bounding extent: south 2.2211342, west 102.4518979, north 2.2298806, east 102.4584188. The polygon, rather than the rectangle alone, determines Inside Campus. In particular, 2.222 N, 102.458 E is outside although inside the bounding box.

This is a mapped operational campus geofence, cross-checked against UiTM's location and Google entrance/cafeteria locations. It is not a cadastral survey. The mapped polygon is approximately 46.8 hectares; UiTM's historical campus introduction describes a larger 218-acre site. Consequently the polygon is not represented as verification of the entire legal landholding. Public map updates should be reviewed before replacing it.

## Public food venues

Verified with the application's existing Google Places autocomplete and place-details service on 11 December 2026:

| Venue | Google place ID | Latitude | Longitude | Scope |
|---|---|---:|---:|---|
| Kafetaria UiTM Jasin | `ChIJrS1F6wvD0TERhW2Z6WgEtyI` | 2.2248936 | 102.4574279 | Inside |
| Kedai Black UiTM Jasin | `ChIJIySD2I3C0TEROJthvZBa7Wk` | 2.2176392 | 102.4554748 | Outside |

Google autocomplete identifies the cafeteria as a cafe/food establishment and Kedai Black as a restaurant/food establishment. Addresses are public premises in Jalan UiTM / Kampung Seri Mendapat, 77300 Merlimau. These are venue locations, not customer delivery addresses. No reviews, menu claims, popularity counts or opening hours are seeded.

Independent corroboration:

- UiTM's [campus introduction](https://melaka.uitm.edu.my/index.php/en/component/content/category/12-en-gb/147-kampus-jasin/205-pengenalan-kampus?Itemid=102) confirms campus dining facilities.
- [Kafetaria UiTM Jasin on Google Maps](https://www.google.com/maps/search/?api=1&query=Kafetaria+UiTM+Jasin&query_place_id=ChIJrS1F6wvD0TERhW2Z6WgEtyI).
- [Kedai Black on Google Maps](https://www.google.com/maps/search/?api=1&query=Kedai+Black+UiTM+Jasin&query_place_id=ChIJIySD2I3C0TEROJthvZBa7Wk), [Waze listing](https://www.waze.com/live-map/directions/my/melaka/merlimau/kedai-black-uitm-jasin?to=place.ChIJIySD2I3C0TEROJthvZBa7Wk), and [public local directory](https://merlimau.com/place/kedai-black-uitm-jasin) agree on the premises; the directory's coordinates agree within a metre of Google Places.

The seed contains only these two confirmed public food locations. No unknown shop, private residence or individual order has been converted into a public point. A venue appears under Popular Food Spots only after the existing minimum contributor and completed-delivery conditions are met.

## Local execution

Apply the scoped Radar migration before `seed.sql`, and only to an explicitly chosen local/disposable database during this task. Production execution remains prohibited. Client and PostgreSQL tests cover the same outline, public venues, boundary vertices and the off-campus bounding-box corner.
