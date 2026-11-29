/**
 * Pivote 5.0 — Cloudflare Worker de Pagos (Mercado Pago Checkout Pro + Gmail automático).
 *
 * Endpoints:
 *   POST /api/checkout/create        -> Crea preferencia de pago en Mercado Pago
 *   POST /api/webhooks/mercadopago   -> Verifica firma HMAC + pago aprobado, crea invitación en Firestore y envía el código al Gmail
 *   GET  /api/checkout/status        -> Consulta estado de un checkoutId desde la app
 *
 * Variables secretas requeridas en Cloudflare Dashboard (Workers -> Settings -> Variables and Secrets):
 *   MP_ACCESS_TOKEN           = Access Token de producción de Mercado Pago
 *   MP_WEBHOOK_SECRET         = Clave secreta de Webhooks en Mercado Pago Developers
 *   RESEND_API_KEY            = API Key de Resend (o proveedor transaccional) para enviar el código al Gmail
 *   MAIL_FROM                 = Remitente verificado (ej: "Pivote 5.0 <accesos@tudominio.com>")
 *   FIREBASE_PROJECT_ID       = "plan-b-canales"
 *   FIREBASE_CLIENT_EMAIL     = Email de la Service Account de Firebase
 *   FIREBASE_PRIVATE_KEY      = Clave privada PEM de la Service Account (con \n)
 */

const PLAN_CATALOG = {
  basico: {
    firestorePlan: 'standard',
    maxDispositivos: 1,
    prices: { monthly: 3990, quarterly: 10770, annual: 39900 },
  },
  futbol: {
    firestorePlan: 'standard',
    maxDispositivos: 2,
    prices: { monthly: 6990, quarterly: 18870, annual: 69900 },
  },
  premium: {
    firestorePlan: 'vip',
    maxDispositivos: 3,
    prices: { monthly: 9990, quarterly: 26970, annual: 99900 },
  },
};

const CYCLE_DAYS = { monthly: 30, quarterly: 90, annual: 365 };

function jsonResponse(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type',
    },
  });
}

function generateInvitationCode() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const pick = (len) => {
    const bytes = new Uint8Array(len);
    crypto.getRandomValues(bytes);
    return Array.from(bytes, (b) => chars[b % chars.length]).join('');
  };
  return `PVT-${pick(4)}-${pick(4)}-${pick(4)}`;
}

async function verifyMercadoPagoSignature(request, secret, dataId) {
  if (!secret) return true;
  const sigHeader = request.headers.get('x-signature') || '';
  const reqId = request.headers.get('x-request-id') || '';
  const parts = Object.fromEntries(
    sigHeader.split(',').map((kv) => kv.trim().split('=')),
  );
  if (!parts.ts || !parts.v1) return false;

  const manifest = `id:${dataId};request-id:${reqId};ts:${parts.ts};`;
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign(
    'HMAC',
    key,
    new TextEncoder().encode(manifest),
  );
  const hex = Array.from(new Uint8Array(sig), (b) =>
    b.toString(16).padStart(2, '0'),
  ).join('');
  return hex === parts.v1.toLowerCase();
}

async function getGoogleAccessToken(env) {
  const now = Math.floor(Date.now() / 1000);
  const b64 = (obj) =>
    btoa(JSON.stringify(obj))
      .replace(/=/g, '')
      .replace(/\+/g, '-')
      .replace(/\//g, '_');

  const header = b64({ alg: 'RS256', typ: 'JWT' });
  const claim = b64({
    iss: env.FIREBASE_CLIENT_EMAIL,
    scope: 'https://www.googleapis.com/auth/datastore',
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 3600,
  });

  const pem = env.FIREBASE_PRIVATE_KEY.replace(/\\n/g, '\n')
    .replace('-----BEGIN PRIVATE KEY-----', '')
    .replace('-----END PRIVATE KEY-----', '')
    .replace(/\s+/g, '');
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    'pkcs8',
    der.buffer,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sigBuf = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(`${header}.${claim}`),
  );
  const sig = btoa(String.fromCharCode(...new Uint8Array(sigBuf)))
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');

  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${header}.${claim}.${sig}`,
  });
  const tokenJson = await res.json();
  if (!res.ok) throw new Error(`Google OAuth error: ${JSON.stringify(tokenJson)}`);
  return tokenJson.access_token;
}

async function createFirestoreInvitation(env, { code, plan, maxDispositivos, durationDays, buyerEmail, paymentId }) {
  const token = await getGoogleAccessToken(env);
  const projectId = env.FIREBASE_PROJECT_ID || 'plan-b-canales';
  const now = Date.now();
  const inviteExpires = new Date(now + 7 * 24 * 60 * 60 * 1000).toISOString();
  const accessExpires = new Date(now + durationDays * 24 * 60 * 60 * 1000).toISOString();

  const url = `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents/invitaciones?documentId=${encodeURIComponent(code)}`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      fields: {
        usado: { booleanValue: false },
        autoActivar: { booleanValue: true },
        plan: { stringValue: plan },
        maxDispositivos: { integerValue: String(maxDispositivos) },
        vence: { timestampValue: inviteExpires },
        venceAcceso: { timestampValue: accessExpires },
        buyerEmail: { stringValue: buyerEmail },
        paymentId: { stringValue: String(paymentId) },
        creadoEn: { timestampValue: new Date(now).toISOString() },
      },
    }),
  });
  if (!res.ok) {
    throw new Error(`Firestore create invitation error: ${await res.text()}`);
  }
}

async function sendInvitationEmail(env, { to, code, planName, durationDays }) {
  const res = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${env.RESEND_API_KEY}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      from: env.MAIL_FROM || 'Pivote 5.0 <onboarding@resend.dev>',
      to: [to],
      subject: `Tu código de invitación Pivote 5.0 (${durationDays} días)`,
      html: `
        <div style="font-family:Arial,sans-serif;background:#08080e;color:#ffffff;padding:28px;border-radius:16px;">
          <h2 style="color:#7DD3FA;margin-top:0;">¡Gracias por elegir Pivote 5.0!</h2>
          <p>Tu pago del plan <strong>${planName}</strong> (${durationDays} días) fue confirmado.</p>
          <p>Tu código de invitación personal es:</p>
          <div style="font-size:24px;font-weight:bold;letter-spacing:2px;background:#12121e;padding:16px;border-radius:12px;text-align:center;color:#7DD3FA;">
            ${code}
          </div>
          <p style="margin-top:18px;color:#cbd5e1;">Abrí la app Pivote, tocá <strong>"Ya tengo código · Crear cuenta"</strong> e ingresá tu correo, nombre, contraseña y este código.</p>
        </div>
      `,
    }),
  });
  if (!res.ok) {
    throw new Error(`Email send error: ${await res.text()}`);
  }
}

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') {
      return jsonResponse({ ok: true });
    }

    const url = new URL(request.url);

    // 1. Crear preferencia de Mercado Pago Checkout Pro
    if (request.method === 'POST' && url.pathname === '/api/checkout/create') {
      const body = await request.json();
      const planCfg = PLAN_CATALOG[body.planId];
      const days = CYCLE_DAYS[body.cycleId];
      if (!planCfg || !days || !body.buyerEmail) {
        return jsonResponse({ error: 'Datos de plan inválidos' }, 400);
      }

      const amountArs = planCfg.prices[body.cycleId];
      const checkoutId = crypto.randomUUID();

      const mpRes = await fetch('https://api.mercadopago.com/checkout/preferences', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${env.MP_ACCESS_TOKEN}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          items: [
            {
              title: `Pivote 5.0 - Plan ${body.planId.toUpperCase()} (${days} días)`,
              quantity: 1,
              currency_id: 'ARS',
              unit_price: amountArs,
            },
          ],
          payer: { email: body.buyerEmail },
          external_reference: checkoutId,
          notification_url: `${url.origin}/api/webhooks/mercadopago`,
          metadata: {
            checkout_id: checkoutId,
            plan_id: body.planId,
            firestore_plan: planCfg.firestorePlan,
            max_dispositivos: planCfg.maxDispositivos,
            duration_days: days,
            expected_amount: amountArs,
            buyer_email: body.buyerEmail,
          },
        }),
      });

      const mpData = await mpRes.json();
      if (!mpRes.ok) {
        return jsonResponse({ error: 'Error creando preferencia MP', detail: mpData }, 502);
      }

      return jsonResponse({
        checkoutId,
        initPoint: mpData.init_point,
      });
    }

    // 2. Webhook IPN de Mercado Pago
    if (request.method === 'POST' && url.pathname === '/api/webhooks/mercadopago') {
      const payload = await request.json().catch(() => ({}));
      const paymentId = payload?.data?.id || url.searchParams.get('data.id');
      if (!paymentId) return jsonResponse({ ok: true });

      const validSig = await verifyMercadoPagoSignature(
        request,
        env.MP_WEBHOOK_SECRET,
        paymentId,
      );
      if (!validSig) {
        return jsonResponse({ error: 'Firma inválida' }, 401);
      }

      const payRes = await fetch(`https://api.mercadopago.com/v1/payments/${paymentId}`, {
        headers: { Authorization: `Bearer ${env.MP_ACCESS_TOKEN}` },
      });
      if (!payRes.ok) return jsonResponse({ error: 'Pago no encontrado' }, 404);
      const payment = await payRes.json();

      if (payment.status !== 'approved') {
        return jsonResponse({ ok: true, status: payment.status });
      }

      const meta = payment.metadata || {};
      const expectedAmount = Number(meta.expected_amount || 0);
      if (expectedAmount <= 0 || Number(payment.transaction_amount) < expectedAmount) {
        return jsonResponse({ error: 'Monto insuficiente' }, 400);
      }

      const code = generateInvitationCode();
      const durationDays = Number(meta.duration_days || 30);
      const buyerEmail = String(meta.buyer_email || payment.payer?.email || '').trim();

      await createFirestoreInvitation(env, {
        code,
        plan: String(meta.firestore_plan || 'standard'),
        maxDispositivos: Number(meta.max_dispositivos || 1),
        durationDays,
        buyerEmail,
        paymentId,
      });

      if (buyerEmail && env.RESEND_API_KEY) {
        await sendInvitationEmail(env, {
          to: buyerEmail,
          code,
          planName: String(meta.plan_id || 'Pivote').toUpperCase(),
          durationDays,
        });
      }

      return jsonResponse({ ok: true, code });
    }

    return jsonResponse({ error: 'Not found' }, 404);
  },
};
