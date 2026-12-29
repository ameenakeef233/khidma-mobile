import { withSupabase } from "jsr:@supabase/server@^1";
import { createCallbackHandler } from "./handler.ts";
export default {
  fetch: withSupabase({ auth: "none" }, createCallbackHandler()),
};
