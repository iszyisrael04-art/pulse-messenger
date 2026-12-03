import { createClient } from 'npm:@supabase/supabase-js@2.99.1';
import { makeRegionalPricing } from './regional-pricing.mjs';

const regionalPricing = makeRegionalPricing();
const json = (data: unknown, status = 200) => new Response(JSON.stringify(data), {
  status, headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
});
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const emailOk = (v: unknown) => typeof v === 'string' && v.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v);
const checkoutUrl = (value: unknown): string | null => {
  try {
    const u = new URL(String(value));
    return u.protocol === 'https:' && u.hostname === 'checkout.paystack.com' &&
      !u.username && !u.password && !u.port ? u.href : null;
  } catch { return null; }
};
async function signatureValid(raw: string, signature: string | null, key: string) {
  if (!signature || !/^[0-9a-f]{128}$/i.test(signature)) return false;
  const cryptoKey = await crypto.subtle.importKey('raw', new TextEncoder().encode(key),
    { name: 'HMAC', hash: 'SHA-512' }, false, ['verify']);
  const bytes = Uint8Array.from(signature.match(/../g)!, x => parseInt(x, 16));
  return crypto.subtle.verify('HMAC', cryptoKey, bytes, new TextEncoder().encode(raw));
}
async function paystackVerify(reference: string, key: string) {
  const r = await fetch('https://api.paystack.co/transaction/verify/' + encodeURIComponent(reference), {
    headers: { Authorization: 'Bearer ' + key, Accept: 'application/json' },
    redirect: 'error', signal: AbortSignal.timeout(15000),
  });
  const data = await r.json().catch(() => ({}));
  return { ok: r.ok && data.status === true, data: data.data };
}
async function fulfill(reference: string, key: string, service: any) {
  const { data: order, error } = await service.rpc('pulse_paystack_order_service', {
    p_id: reference, p_action: 'get',
  });
  if (error || !order) return json({ error: 'Order unavailable' }, 404);
  if (order.state === 'paid') return json({ paid: true, reference, status: 'Already delivered.' });
  const verified = await paystackVerify(reference, key);
  const tx = verified.data;
  if (!verified.ok || tx?.status !== 'success' || tx?.reference !== reference ||
      tx?.currency !== 'NGN' || !Number.isSafeInteger(tx?.amount) ||
      tx.amount !== Number(order.charge_minor)) {
    return json({ paid: false, status: 'Payment is not confirmed or does not match this order.' }, 200);
  }
  const { error: grantError } = await service.rpc('pulse_paystack_order_service', {
    p_id: reference, p_action: 'fulfill', p_amount: tx.amount, p_currency: tx.currency,
  });
  if (grantError) return json({ error: 'Payment confirmed; delivery needs retry. Do not pay again.' }, 503);
  return json({ paid: true, reference, status: 'Payment verified and purchase delivered.' });
}

Deno.serve(async (req: Request) => {
  const key = Deno.env.get('PAYSTACK_SECRET_KEY') ?? '';
  const liveKey = /^sk_live_[A-Za-z0-9_-]+$/.test(key);
  const enabled = liveKey && Deno.env.get('PAYSTACK_LIVE_ENABLED') === 'true';
  if (req.method === 'GET') {
    if (!enabled) return json({ error: 'Paystack live checkout is not enabled.' }, 503);
    const reference = new URL(req.url).searchParams.get('reference');
    if (!uuid.test(reference ?? '')) return json({ error: 'Invalid payment reference' }, 400);
    const service = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
    try { return await fulfill(reference!, key, service); }
    catch { return json({ error: 'Payment verification unavailable. Return to Pulse and verify your purchase.' }, 503); }
  }
  if (req.method !== 'POST') return json({ error: 'POST required' }, 405);
  const webhook = req.headers.has('x-paystack-signature');
  if (Number(req.headers.get('content-length') ?? 0) > 20000) return json({ error: 'Request too large' }, 413);
  const raw = await req.text();
  if (raw.length > 20000) return json({ error: 'Request too large' }, 413);
  let body: any;
  try { body = JSON.parse(raw); if (!body || typeof body !== 'object' || Array.isArray(body)) throw new Error(); }
  catch { return json({ error: 'Invalid JSON' }, 400); }

  if (webhook) {
    if (!enabled || !await signatureValid(raw, req.headers.get('x-paystack-signature'), key))
      return json({ error: 'Invalid Paystack webhook signature' }, 401);
    if (body.event !== 'charge.success') return json({ received: true, ignored: true });
    const reference = body.data?.reference;
    if (!uuid.test(reference ?? '')) return json({ error: 'Invalid payment reference' }, 400);
    const service = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
      { auth: { persistSession: false } });
    try { return await fulfill(reference, key, service); }
    catch { return json({ error: 'Webhook processing unavailable' }, 503); }
  }

  const authorization = req.headers.get('Authorization') ?? '';
  if (!authorization.startsWith('Bearer ')) return json({ error: 'Sign in required' }, 401);
  const client = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: authorization } }, auth: { persistSession: false },
  });
  const { data: { user }, error: authError } = await client.auth.getUser(authorization.slice(7));
  if (authError || !user) return json({ error: 'Sign in required' }, 401);
  const { data: account, error: accountError } = await client.rpc('pulse_account_status');
  if (accountError || account?.active !== true) return json({ error: 'Active account required' }, 403);
  if (raw.length > 4096) return json({ error: 'Request too large' }, 413);
  if (body.action === 'pricing') {
    if (typeof body.currency !== 'string' || !/^[A-Z]{3}$/.test(body.currency)) return json({ error: 'Select a currency' }, 400);
    const display = await regionalPricing(body.currency);
    return json({ provider: 'paystack', charge_currency: 'NGN', ngn_per_catalog_usd: 450, display, display_unavailable: display === null });
  }
  if (body.action === 'health') return json({
    provider: 'paystack', configured: liveKey, purchases_enabled: enabled,
    provider_verified: false, currency: 'NGN',
  });
  if (!['checkout', 'verify'].includes(body.action)) return json({ error: 'Unknown action' }, 400);
  if (!enabled) return json({ error: 'Paystack live checkout is not enabled. No payment was started.' }, 503);
  const { error: limited } = await client.rpc('pulse_live_probe');
  if (limited) return json({ error: 'Please wait before trying again.' }, 429);
  const service = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    { auth: { persistSession: false } });

  try {
    if (body.action === 'checkout') {
      if (!uuid.test(body.order_id ?? '') || !emailOk(body.email) || typeof body.sku !== 'string')
        return json({ error: 'Valid order, product and receipt email required' }, 400);
      const { data: order, error } = await service.rpc('pulse_paystack_order_service', {
        p_id: body.order_id, p_action: 'quote', p_user: user.id, p_sku: body.sku, p_rate: 450,
      });
      if (error || !order) return json({ error: 'Order unavailable. Start a new order and retry.' }, 400);
      if (order.state === 'paid') return json({ paid: true, reference: order.id });
      let url = checkoutUrl(order.checkout_url);
      if (!url) {
        const response = await fetch('https://api.paystack.co/transaction/initialize', {
          method: 'POST',
          headers: { Authorization: 'Bearer ' + key, 'Content-Type': 'application/json', Accept: 'application/json' },
          body: JSON.stringify({
            email: body.email, amount: Number(order.charge_minor), currency: 'NGN',
            reference: order.id,
            callback_url: Deno.env.get('SUPABASE_URL') + '/functions/v1/pulse-payments',
            metadata: { pulse_order_id: order.id, pulse_user_id: user.id, sku: order.sku },
          }),
          redirect: 'error', signal: AbortSignal.timeout(15000),
        });
        const result = await response.json().catch(() => ({}));
        url = checkoutUrl(result.data?.authorization_url);
        if (!response.ok || result.status !== true || result.data?.reference !== order.id || !url)
          return json({ error: response.status === 401 || response.status === 403
            ? 'Paystack rejected the live key or merchant access.'
            : 'Paystack could not create checkout. Keep your order reference and retry verification before paying again.' }, 502);
        const { error: saveError } = await service.rpc('pulse_paystack_order_service', {
          p_id: order.id, p_action: 'checkout', p_user: user.id, p_url: url,
        });
        if (saveError) return json({ error: 'Could not save checkout. Verify this order before trying again.' }, 503);
      }
      return json({ provider: 'paystack', reference: order.id, checkout_url: url,
        currency: 'NGN', amount: Number(order.charge_minor) });
    }
    if (!uuid.test(body.reference ?? '')) return json({ error: 'Invalid reference' }, 400);
    const { data: order, error } = await service.rpc('pulse_paystack_order_service', {
      p_id: body.reference, p_action: 'get',
    });
    if (error || !order) return json({ error: 'Order unavailable' }, 404);
    if (order.user_id !== user.id) return json({ error: 'Own orders only' }, 403);
    return await fulfill(body.reference, key, service);
  } catch {
    return json({ error: 'Paystack is temporarily unavailable. Keep your reference and verify before paying again.' }, 503);
  }
});