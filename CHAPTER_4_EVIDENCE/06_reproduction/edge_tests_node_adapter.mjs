// Execute unchanged Deno.test bodies using Node's test runner and TypeScript loader.
// This validates handler logic; it does not claim a Deno deployment/runtime test.
import test from 'node:test';
globalThis.Deno = {test, env: {get: () => undefined}};
await import('../../supabase/functions/_shared/api_security_test.ts');
await import('../../supabase/functions/create-payment/index_test.ts');
