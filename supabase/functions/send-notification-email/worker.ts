import type { GmailSender } from './smtp.ts';

export type EmailJob = { id: string; lease: string; email: string; subject: string; summary: string };
export type WorkerDeps = {
  workerKey: string; apiKey: string; from: string;
  provider?: string; gmail?: GmailSender;
  rpc: (name: string, params?: Record<string,unknown>) => Promise<unknown>;
  fetch: typeof fetch;
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
export const escapeHtml = (value: string) => value.replace(/[&<>"']/g, c => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;' }[c]!));
export const isDemoRecipient = (email: string) => /^(user|driver)[0-9]+@khidma\.com$/i.test(email.trim());
export function createEmailWorker(deps: WorkerDeps) {
  return async (request: Request): Promise<Response> => {
    if (!deps.workerKey || request.headers.get('Authorization') !== `Bearer ${deps.workerKey}`) return json({ error: 'Unauthorized' }, 401);
    if (!['POST','GET'].includes(request.method)) return json({ error: 'Method not allowed' },405);
    const sender = deps.from.match(/^(?:KHIDMA <)?([^<>\s]+@([^<>\s]+))>?$/i);
    const provider = deps.provider ?? 'resend';
    const gmail = provider === 'gmail';
    if (!['gmail','resend'].includes(provider) || !sender || /[\r\n]/.test(deps.from) ||
      (gmail ? !deps.gmail?.configured || deps.gmail.from !== deps.from : !deps.apiKey)) {
      return json({ ready: false, reason: 'sender_not_configured' },503);
    }
    if (request.method === 'GET') {
      // Readiness never sends messages or claims queued jobs.
      try {
        if (gmail) {
          const ready = await deps.gmail!.verify();
          return json({ ready, provider: 'gmail', reason: ready ? null : 'gmail_not_ready' }, ready ? 200 : 503);
        }
        const response = await deps.fetch('https://api.resend.com/domains', { headers: { Authorization: `Bearer ${deps.apiKey}` }, signal: AbortSignal.timeout(10000) });
        if (!response.ok) return json({ ready: false, reason: 'verify_sender_domain_in_resend' },503);
        const data = await response.json();
        const ready = (data.data ?? []).some((d: {name: string; status: string}) => d.name.toLowerCase() === sender[2].toLowerCase() && d.status === 'verified');
        return json({ ready, reason: ready ? null : 'domain_not_verified' },ready ? 200 : 503);
      } catch (_) { return json({ ready: false, reason: 'sender_check_unavailable' },503); }
    }
    try {
      await deps.rpc('khidma_queue_email_reminders');
      const jobs = await deps.rpc('khidma_claim_email_jobs') as EmailJob[];
      let sent = 0, failed = 0;
      for (const job of jobs) {
        let result = 'retry', providerId: string | null = null;
        if (isDemoRecipient(job.email)) {
          // A stale lease must not send to a seeded sign-in alias either.
          await deps.rpc('khidma_finish_email_job', { p_id: job.id, p_lease: job.lease, p_result: 'failed', p_provider_id: null });
          failed++;
          continue;
        }
        try {
          const message = {
            subject: `KHIDMA · ${job.subject}`,
            text: `${job.subject}\n\n${job.summary}\n\nManage email notifications in KHIDMA: Profile → Account & notifications.`,
            html: `<div style="font-family:Arial,sans-serif;max-width:560px;margin:auto;padding:28px;color:#241c18"><p style="font-weight:bold;letter-spacing:2px">KHIDMA</p><h1 style="font-size:22px">${escapeHtml(job.subject)}</h1><p style="line-height:1.6">${escapeHtml(job.summary)}</p><hr style="border:0;border-top:1px solid #eee;margin:24px 0"><p style="font-size:12px;color:#78695f">Manage email notifications in KHIDMA: Profile → Account &amp; notifications.</p></div>`,
          };
          if (gmail) {
            const delivery = await deps.gmail!.send(job, message);
            result = delivery.result;
            providerId = delivery.providerId;
          } else {
          const response = await deps.fetch('https://api.resend.com/emails', {
            method: 'POST', signal: AbortSignal.timeout(10000),
            headers: { Authorization: `Bearer ${deps.apiKey}`, 'Content-Type': 'application/json', 'Idempotency-Key': `khidma-email/${job.id}` },
            body: JSON.stringify({ from: deps.from, to: [job.email], ...message }),
          });
          if (response.ok) {
            const body = await response.json();
            if (typeof body.id === 'string') { result = 'sent'; providerId = body.id; }
          } else if (response.status >= 400 && response.status < 500 && ![408,409,429].includes(response.status)) result = 'failed';
          }
        } catch (_) { /* Retry with the same immutable payload and idempotency key. */ }
        await deps.rpc('khidma_finish_email_job', { p_id: job.id, p_lease: job.lease, p_result: result, p_provider_id: providerId });
        if (result === 'sent') sent++; else failed++;
      }
      return json({ processed: jobs.length, sent, failed });
    } catch (_) { return json({ error: 'Delivery worker unavailable' },503); }
  };
}
