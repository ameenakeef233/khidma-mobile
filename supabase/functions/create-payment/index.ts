import { withSupabase } from "jsr:@supabase/server@^1";
import { createPaymentHandler } from "./handler.ts";
export default {
  fetch: withSupabase({ auth: "user" }, createPaymentHandler()),
};
