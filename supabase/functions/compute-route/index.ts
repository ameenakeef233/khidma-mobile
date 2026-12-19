import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "jsr:@supabase/server@1.10.0";
import { corsHeaders } from "../_shared/api_security.ts";
import { createRouteHandler } from "./handler.ts";

const secured = withSupabase({ auth: "user" }, createRouteHandler());
export default {
  fetch: (request: Request) =>
    request.method === "OPTIONS"
      ? new Response("ok", { headers: corsHeaders })
      : secured(request),
};
