import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "jsr:@supabase/server@^1";

interface ReqPayload {
  to: string;
  subject: string;
  html: string;
}

const RESEND_API_KEY = Deno.env.get("RESEND_API_KEY") ?? "";

export default {
  fetch: withSupabase({ auth: ["publishable", "secret"] }, async (req, _ctx) => {
    const { to, subject, html }: ReqPayload = await req.json();

    if (!to || !subject || !html) {
      return Response.json(
        { error: "to, subject, html diperlukan." },
        { status: 400 },
      );
    }

    const response = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${RESEND_API_KEY}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        from: "Khidma <onboarding@resend.dev>",
        to: [to],
        subject,
        html,
      }),
    });

    if (!response.ok) {
      const errorText = await response.text();
      console.error("Resend error:", errorText);
      return Response.json({ error: "Gagal hantar email." }, { status: 502 });
    }

    return Response.json({ success: true });
  }),
};