import test from 'node:test';
import assert from 'node:assert/strict';
import { createGmailSender } from '../../supabase/functions/send-notification-email/smtp.ts';
import { createEmailWorker } from '../../supabase/functions/send-notification-email/worker.ts';

const job = { id: 'job-uuid', lease: 'lease', email: 'recipient@example.invalid', subject: 'Payment <recorded>', summary: 'Open KHIDMA & check your receipt.' };
function fixture(overrides = {}) {
  const sent = [], options = [], calls = [];
  let verifications = 0;
  const transport = {
    verify: async () => { verifications++; return true; },
    sendMail: async (message) => { sent.push(message); return { messageId: message.messageId, accepted: [job.email] }; },
    ...overrides,
  };
  const gmail = createGmailSender({ user: 'sender@gmail.com', password: 'abcd efgh ijkl mnop', createTransport: (config) => { options.push(config); return transport; } });
  const handler = createEmailWorker({
    provider: 'gmail', gmail, from: gmail.from, workerKey: 'worker-key', apiKey: '',
    fetch: async () => { throw new Error('Gmail must never fall back to another provider'); },
    rpc: async (name, params) => { calls.push({ name, params }); return name === 'khidma_claim_email_jobs' ? [job] : null; },
  });
  return { gmail, handler, sent, options, calls, verifications: () => verifications };
}
const request = (method = 'POST', auth = 'Bearer worker-key', body) => new Request('https://qa.invalid/email', { method, headers: { Authorization: auth, 'Content-Type': 'application/json' }, body });

test('Gmail uses verified TLS on port 465 and strips App Password display spaces', () => {
  const f = fixture();
  assert.equal(f.gmail.configured, true);
  assert.equal(f.options[0].host, 'smtp.gmail.com');
  assert.equal(f.options[0].port, 465);
  assert.equal(f.options[0].secure, true);
  assert.equal(f.options[0].tls.rejectUnauthorized, true);
  assert.equal(f.options[0].auth.pass, 'abcdefghijklmnop');
  assert.equal(f.options[0].debug, false);
});
test('missing credentials do not open an SMTP connection', async () => {
  const gmail = createGmailSender({ user: 'sender@gmail.com', password: '', createTransport: () => { throw new Error('Must not connect'); } });
  assert.equal(gmail.configured, false);
  assert.equal(await gmail.verify(), false);
});
test('Gmail readiness authenticates without sending or touching the queue', async () => {
  const f = fixture();
  const response = await f.handler(request('GET'));
  assert.equal(response.status, 200);
  assert.equal(f.verifications(), 1);
  assert.equal(f.sent.length, 0);
  assert.equal(f.calls.length, 0);
});
test('failed Gmail authentication reports only a generic readiness error', async () => {
  const f = fixture({ verify: async () => { throw new Error('Private SMTP details'); } });
  const response = await f.handler(request('GET'));
  assert.equal(response.status, 503);
  assert.doesNotMatch(await response.text(), /Private SMTP details/);
  assert.equal(f.calls.length, 0);
});
test('Gmail sends only leased server jobs and keeps a stable Message-ID', async () => {
  const f = fixture();
  await f.handler(request('POST', 'Bearer worker-key', JSON.stringify({ to: 'ignored@example.invalid', html: 'ignored' })));
  assert.deepEqual(f.sent[0].to, [job.email]);
  assert.equal(f.sent[0].from, 'KHIDMA <sender@gmail.com>');
  assert.equal(f.sent[0].messageId, '<khidma.job-uuid@gmail.com>');
  assert.match(f.sent[0].html, /&lt;recorded&gt;/);
  assert.match(f.sent[0].html, /&amp;/);
  assert.deepEqual(f.calls.at(-1).params, { p_id: job.id, p_lease: job.lease, p_result: 'sent', p_provider_id: '<khidma.job-uuid@gmail.com>' });
});
test('SMTP outages and authentication failures retry, while invalid recipients fail', async () => {
  for (const [error, expected] of [
    [{ responseCode: 421 }, 'retry'], [{ code: 'ETIMEDOUT' }, 'retry'],
    [{ code: 'EAUTH', responseCode: 535 }, 'retry'], [{ responseCode: 550 }, 'failed'],
  ]) {
    const f = fixture({ sendMail: async () => { throw error; } });
    await f.handler(request());
    assert.equal(f.calls.at(-1).params.p_result, expected);
    assert.equal(f.calls.at(-1).params.p_provider_id, null);
  }
});
test('unaccepted SMTP messages are not marked sent', async () => {
  const f = fixture({ sendMail: async () => ({ messageId: 'not-accepted', accepted: [] }) });
  await f.handler(request());
  assert.equal(f.calls.at(-1).params.p_result, 'failed');
});
test('public callers cannot send Gmail or check SMTP credentials', async () => {
  const f = fixture();
  assert.equal((await f.handler(request('GET', 'Bearer public-key'))).status, 401);
  assert.equal((await f.handler(request('POST', 'Bearer public-key'))).status, 401);
  assert.equal(f.verifications(), 0);
  assert.equal(f.sent.length, 0);
});
