import { createEmailWorker } from './worker.ts';
import { createGmailSender } from './smtp.ts';
import nodemailer from 'nodemailer';

const url = Deno.env.get('SUPABASE_URL') ?? '';
const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const provider = Deno.env.get('KHIDMA_EMAIL_PROVIDER') ?? 'resend';
const gmail = provider === 'gmail' ? createGmailSender({
  user: Deno.env.get('KHIDMA_SMTP_USER') ?? '',
  password: Deno.env.get('KHIDMA_SMTP_PASSWORD') ?? '',
  createTransport: (options) => nodemailer.createTransport(options),
}) : undefined;
const handler = createEmailWorker({
  provider, gmail,
  workerKey: Deno.env.get('KHIDMA_EMAIL_WORKER_KEY') ?? '',
  apiKey: Deno.env.get('RESEND_API_KEY') ?? '',
  from: gmail?.from ?? Deno.env.get('KHIDMA_EMAIL_FROM') ?? '',
  fetch,
  rpc: async (name, params = {}) => {
    const response = await fetch(`${url}/rest/v1/rpc/${name}`, {
      method: 'POST', headers: { apikey: serviceKey, Authorization: `Bearer ${serviceKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(params), signal: AbortSignal.timeout(15000),
    });
    if (!response.ok) throw new Error('Email queue unavailable');
    const text = await response.text();
    return text ? JSON.parse(text) : null;
  },
});
Deno.serve(handler);
