import { withSupabase } from "jsr:@supabase/server@^1";
import { createLocationHandler } from "./handler.ts";

export default {
  fetch: withSupabase({ auth: "user" }, createLocationHandler()),
};
