export type Account = {
  id: string;
  email?: string;
  email_confirmed_at?: string | null;
  new_email?: string;
  identities?: { provider: string; identity_data?: Record<string, unknown> }[];
};
export type Dependencies = {
  authenticate: (authorization: string) => Promise<Account | null>;
  updateEmail: (userId: string, email: string) => Promise<Account>;
  updateProfileEmail: (userId: string, email: string) => Promise<void>;
};
export class EmailConflict extends Error {}
const headers = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Content-Type': 'application/json',
  'Cache-Control': 'no-store',
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers });

export async function synchronizeGoogleEmail(user: Account, deps: Dependencies) {
  // Only GoTrue's authenticated identity response is trusted, never user metadata
  // or an email/UID provided in the request body.
  const identities = (user.identities ?? []).filter(i => i.provider === 'google');
  if (!identities.length) return { linked: false, changed: false };
  if (identities.length !== 1) throw new Error('Ambiguous Google identity');
  const identity = identities[0].identity_data;
  const email = typeof identity?.email === 'string' ? identity.email.trim().toLowerCase() : '';
  if (identity?.email_verified !== true || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw new Error('Google email is not verified');
  }
  const changed = user.email !== email || !user.email_confirmed_at || Boolean(user.new_email);
  if (changed) {
    const updated = await deps.updateEmail(user.id, email);
    if (updated.id !== user.id || updated.email?.toLowerCase() !== email || !updated.email_confirmed_at) {
      throw new Error('Account email was not synchronized');
    }
  }
  // Repair a stale profile copy too, without touching names, photos or roles.
  // A newly registered Google user might not have a profile until app bootstrap.
  await deps.updateProfileEmail(user.id, email);
  return { linked: true, changed, email };
}

export function createGoogleEmailHandler(deps: Dependencies) {
  return async (request: Request): Promise<Response> => {
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers });
    if (request.method !== 'POST') return json({ error: 'Method not allowed.' }, 405);
    const authorization = request.headers.get('Authorization') ?? '';
    if (!/^Bearer \S+$/i.test(authorization)) return json({ error: 'Please sign in again.' }, 401);
    try {
      const user = await deps.authenticate(authorization);
      if (!user) return json({ error: 'Please sign in again.' }, 401);
      return json(await synchronizeGoogleEmail(user, deps));
    } catch (error) {
      return error instanceof EmailConflict
        ? json({ error: 'That Google email belongs to another KHIDMA account. Your existing account is unchanged.' }, 409)
        : json({ error: 'Couldn’t update your account email. Please try again.' }, 503);
    }
  };
}
