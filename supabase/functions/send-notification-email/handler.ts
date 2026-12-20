import { corsHeaders, json } from "../_shared/api_security.ts";

/** Retired public email relay. Admin notifications use their server-side mailer. */
export function retiredEmailHandler(request: Request): Response {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  return json({ error: "This email endpoint has been retired." }, 410);
}
