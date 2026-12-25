import { EmailConflict, type Account, type Dependencies } from './handler.ts';

export function googleEmailBackend(url: string, serviceKey: string, anonymousKey: string,
  request: typeof fetch = fetch): Dependencies {
  const adminHeaders = { apikey: serviceKey, Authorization: `Bearer ${serviceKey}`, 'Content-Type': 'application/json' };
  return {
    authenticate: async authorization => {
      const response = await request(`${url}/auth/v1/user`, {
        headers: { apikey: anonymousKey, Authorization: authorization }, signal: AbortSignal.timeout(15000),
      });
      if ([401,403].includes(response.status)) return null;
      if (!response.ok) throw new Error('Authentication unavailable');
      return await response.json() as Account;
    },
    updateEmail: async (id, email) => {
      const response = await request(`${url}/auth/v1/admin/users/${encodeURIComponent(id)}`, {
        method: 'PUT', headers: adminHeaders, body: JSON.stringify({ email, email_confirm: true }),
        signal: AbortSignal.timeout(15000),
      });
      if (!response.ok) {
        const error = await response.json().catch(() => ({}));
        const code = error.code ?? error.error_code;
        if (['email_exists','identity_already_exists','identity_already_linked'].includes(code)) throw new EmailConflict();
        throw new Error('Email update unavailable');
      }
      return await response.json() as Account;
    },
    updateProfileEmail: async (id, email) => {
      const response = await request(`${url}/rest/v1/profiles?id=eq.${encodeURIComponent(id)}`, {
        method: 'PATCH', headers: { ...adminHeaders, Prefer: 'return=minimal' }, body: JSON.stringify({ email }),
        signal: AbortSignal.timeout(15000),
      });
      if (!response.ok) throw new Error('Profile update unavailable');
    },
  };
}
