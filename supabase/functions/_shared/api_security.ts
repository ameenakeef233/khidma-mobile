export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export interface ApiContext {
  authMode: string;
  userClaims: { id: string } | null;
  supabase?: unknown;
  supabaseAdmin: {
    rpc(
      name: string,
      args: Record<string, unknown>,
    ): PromiseLike<{ data: unknown; error: unknown }>;
  };
}

export interface ApiDependencies {
  env(name: string): string | undefined;
  fetch: typeof fetch;
}

export const defaultDependencies: ApiDependencies = {
  env: (name) => Deno.env.get(name),
  fetch: (...args) => fetch(...args),
};

export function json(
  body: unknown,
  status = 200,
  extra: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
      "Cache-Control": "no-store",
      ...extra,
    },
  });
}

/** Defense in depth: even a misconfigured wrapper cannot authorize an app key. */
export async function readUserRequest(
  request: Request,
  context: ApiContext,
): Promise<Record<string, unknown> | Response> {
  if (context.authMode !== "user" || !context.userClaims?.id) {
    return json({ error: "Please sign in." }, 401);
  }
  if (request.method !== "POST") {
    return json({ error: "Method not allowed." }, 405);
  }
  const reader = request.body?.getReader();
  if (!reader) return json({ error: "A JSON request is required." }, 400);
  const chunks: Uint8Array[] = [];
  let length = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      length += value.byteLength;
      if (length > 8192) {
        await reader.cancel();
        return json({ error: "Request too large." }, 413);
      }
      chunks.push(value);
    }
    const bytes = new Uint8Array(length);
    let offset = 0;
    for (const chunk of chunks) {
      bytes.set(chunk, offset);
      offset += chunk.length;
    }
    const body = JSON.parse(new TextDecoder().decode(bytes));
    if (!body || typeof body !== "object" || Array.isArray(body)) {
      throw new Error("Invalid JSON object");
    }
    return body;
  } catch {
    return json({ error: "A valid JSON object is required." }, 400);
  } finally {
    reader.releaseLock();
  }
}

/** The server-only RPC atomically enforces user and project minute/day limits. */
export async function requestBudget(
  context: ApiContext,
  scope: string,
): Promise<Response | null> {
  if (context.authMode !== "user" || !context.userClaims?.id) {
    return json({ error: "Please sign in." }, 401);
  }
  try {
    const { data, error } = await context.supabaseAdmin.rpc(
      "consume_api_budget",
      {
        p_actor: context.userClaims.id,
        p_scope: scope,
      },
    );
    if (error || !data || typeof data !== "object" || !("allowed" in data)) {
      return json({ error: "Service temporarily unavailable." }, 503);
    }
    if (data.allowed !== true) {
      const retry =
        "retry_after" in data && typeof data.retry_after === "number"
          ? Math.max(1, Math.ceil(data.retry_after))
          : 60;
      return json(
        { error: "Too many requests. Please try again later." },
        429,
        { "Retry-After": String(retry) },
      );
    }
    return null;
  } catch {
    // A missing/failed limiter must never fall through to a billable request.
    return json({ error: "Service temporarily unavailable." }, 503);
  }
}

export function coordinate(lat: unknown, lng: unknown): boolean {
  return typeof lat === "number" && typeof lng === "number" &&
    Number.isFinite(lat) && Number.isFinite(lng) && lat >= -90 && lat <= 90 &&
    lng >= -180 && lng <= 180;
}

export function boundedString(value: unknown, max: number): value is string {
  return typeof value === "string" && value.trim().length > 0 &&
    value.length <= max && !/[\u0000-\u001f]/.test(value);
}
