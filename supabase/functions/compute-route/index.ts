import { withSupabase } from "jsr:@supabase/server@^1";
import { createRouteHandler } from "./handler.ts";

export default {
  fetch: withSupabase({ auth: "user" }, createRouteHandler()),
};
