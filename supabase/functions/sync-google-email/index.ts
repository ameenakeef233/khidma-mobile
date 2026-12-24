import { createGoogleEmailHandler, EmailConflict, type Account } from './handler.ts';

const url = Deno.env.get('SUPABASE_URL') ?? '';
const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const anonymousKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
const adminHeaders = { apikey: serviceKey, Authorization: `Bearer ${serviceKey}`, 'Content-Type': 'application/json' };
Deno.serve(createGoogleEmailHandler({
  authenticate: async authorization => {
    const response = await fetch(`${url}/auth/v1/user`, {
      headers: { apikey: anonymousKey, Authorization: authorization }, signal: AbortSignal.timeout(15000),
    });
    if ([401,403].includes(response.status)) return null;
    if (!response.ok) throw new Error('Authentication unavailable');
    return await response.json() as Account;
  },
  updateEmail: async (id, email) => {
    const response = await fetch(`${url}/auth/v1/admin/users/${encodeURIComponent(id)}`, {
      method: 'PUT', headers: adminHeaders, body: JSON.stringify({ email, email_confirm: true }),
      signal: AbortSignal.timeout(15000),
    });
    if (!response.ok) {
      const error = await response.json().catch(() => ({}));
      if (['email_exists','identity_already_exists','email_address_not_authorized'].includes(error.error_code)) throw new EmailConflict();
      throw new Error('Email update unavailable');
    }
    return await response.json() as Account;
  },
  updateProfileEmail: async (id, email) => {
    const response = await fetch(`${url}/rest/v1/profiles?id=eq.${encodeURIComponent(id)}`, {
      method: 'PATCH', headers: { ...adminHeaders, Prefer: 'return=minimal' }, body: JSON.stringify({ email }),
      signal: AbortSignal.timeout(15000),
    });
    if (!response.ok) throw new Error('Profile update unavailable');
  },
}));
