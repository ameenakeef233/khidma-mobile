import type { EmailJob } from './worker.ts';

export type EmailMessage = { subject: string; text: string; html: string };
export type EmailDelivery = { result: 'sent' | 'retry' | 'failed'; providerId: string | null };
type SmtpTransport = {
  verify: () => Promise<boolean>;
  sendMail: (message: Record<string, unknown>) => Promise<{ messageId?: string; accepted?: unknown[] }>;
};
export type GmailSender = {
  configured: boolean; from: string;
  verify: () => Promise<boolean>;
  send: (job: EmailJob, message: EmailMessage) => Promise<EmailDelivery>;
};

export function createGmailSender(deps: {
  user: string; password: string;
  createTransport: (options: Record<string, unknown>) => SmtpTransport;
}): GmailSender {
  const user = deps.user.trim().toLowerCase();
  const password = deps.password.replace(/\s/g, '');
  const configured = /^[a-z0-9._%+-]+@gmail\.com$/.test(user) && /^[a-z0-9]{16}$/i.test(password);
  const from = `KHIDMA <${user}>`;
  const transport = configured ? deps.createTransport({
    host: 'smtp.gmail.com', port: 465, secure: true,
    auth: { user, pass: password },
    connectionTimeout: 10000, greetingTimeout: 10000, socketTimeout: 15000,
    logger: false, debug: false, disableFileAccess: true, disableUrlAccess: true,
    tls: { minVersion: 'TLSv1.2', rejectUnauthorized: true },
  }) : null;
  return {
    configured, from,
    verify: async () => transport ? await transport.verify() : false,
    send: async (job, message) => {
      if (!transport) return { result: 'retry', providerId: null };
      try {
        const response = await transport.sendMail({
          ...message, from, to: [job.email],
          messageId: `<khidma.${job.id.replace(/[^a-z0-9._-]/gi, '')}@gmail.com>`,
        });
        const accepted = response.accepted?.some((email) => String(email).toLowerCase() === job.email.toLowerCase());
        return accepted && response.messageId
          ? { result: 'sent', providerId: response.messageId }
          : { result: 'failed', providerId: null };
      } catch (error) {
        const smtp = error as { responseCode?: number; code?: string };
        const permanent = (smtp.responseCode ?? 0) >= 500 && smtp.code !== 'EAUTH';
        return { result: permanent ? 'failed' : 'retry', providerId: null };
      }
    },
  };
}
