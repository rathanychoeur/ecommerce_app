// Edge Function: create-khqr
// Generates an official National Bank of Cambodia (NBC) dynamic KHQR string and MD5 hash
// using `bakong-khqr` for an individual order, reading authoritative amount & currency from Postgres.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { BakongKHQR, IndividualInfo, khqrData } from 'npm:bakong-khqr@1.0.20';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY')!;
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const envBakongAccountId = Deno.env.get('BAKONG_ACCOUNT_ID') ?? '';
    const envMerchantName = Deno.env.get('BAKONG_MERCHANT_NAME') ?? 'AuraStore';
    const merchantCity = (Deno.env.get('BAKONG_MERCHANT_CITY') ?? 'Phnom Penh').slice(0, 15);

    const adminClient = createClient(supabaseUrl, serviceRoleKey);

    // Read store_settings dynamically so admin edits to Bakong Account ID / Merchant Name take effect immediately
    const { data: storeCfg } = await adminClient
      .from('store_settings')
      .select('bakong_account_id, bakong_merchant_name, khqr_enabled')
      .eq('id', 1)
      .maybeSingle();

    if (storeCfg && storeCfg.khqr_enabled === false) {
      return jsonResponse({ error: 'Bakong KHQR is currently disabled in Store Settings.' }, 400);
    }

    const dbAcct = String(storeCfg?.bakong_account_id ?? '').trim();
    const dbName = String(storeCfg?.bakong_merchant_name ?? '').trim();
    const bakongAccountId = dbAcct || envBakongAccountId;
    const merchantName = (dbName || envMerchantName).slice(0, 25);

    if (!bakongAccountId) {
      return jsonResponse(
        { error: 'Bakong Account ID is not configured in Store Settings or server secrets.' },
        501
      );
    }

    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return jsonResponse({ error: 'Missing Authorization header' }, 401);
    }

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData.user) {
      return jsonResponse({ error: 'Unauthorized' }, 401);
    }

    const body = await req.json();
    const payment_id = body.payment_id as string | undefined;
    const deposit_id = body.deposit_id as string | undefined;

    if (!payment_id && !deposit_id) {
      return jsonResponse({ error: 'payment_id or deposit_id is required' }, 400);
    }

    // Support Wallet Deposit KHQR generation securely
    if (deposit_id) {
      const { data: dep, error: depErr } = await adminClient
        .from('wallet_deposits')
        .select('*')
        .eq('id', deposit_id)
        .single();

      if (depErr || !dep) {
        return jsonResponse({ error: 'Wallet deposit record not found' }, 404);
      }
      if (dep.user_id !== userData.user.id) {
        return jsonResponse({ error: 'Forbidden' }, 403);
      }
      if (dep.method !== 'bakong_khqr') {
        return jsonResponse({ error: 'Deposit method is not Bakong KHQR' }, 400);
      }
      if (['completed', 'cancelled', 'failed'].includes(dep.status)) {
        return jsonResponse({ error: `Deposit already ${dep.status}.` }, 400);
      }

      const expMs = dep.expires_at
        ? new Date(dep.expires_at).getTime()
        : Date.now() + 15 * 60 * 1000;
      if (Date.now() > expMs) {
        await adminClient.from('wallet_deposits').update({ status: 'expired' }).eq('id', dep.id);
        return jsonResponse({ status: 'expired', error: 'Deposit KHQR window expired.' }, 400);
      }

      if (dep.qr_payload && dep.md5_hash) {
        return jsonResponse({
          payment_id: dep.id,
          order_number: `WAL-${String(dep.id).slice(0, 8).toUpperCase()}`,
          qr_string: dep.qr_payload,
          md5: dep.md5_hash,
          amount: Number(dep.pay_amount),
          currency: dep.pay_currency,
          receiver_account: dep.receiver_account ?? bakongAccountId,
          receiver_name: dep.receiver_name ?? merchantName,
          expires_at: dep.expires_at,
          status: dep.status,
        });
      }

      const refNum = `WAL-${String(dep.id).slice(0, 8).toUpperCase()}`;
      const payCurrency = String(dep.pay_currency ?? 'USD').toUpperCase();
      const sdkCurrency = payCurrency === 'KHR' ? khqrData.currency.khr : khqrData.currency.usd;
      const payAmount = payCurrency === 'KHR'
        ? Math.round(Number(dep.pay_amount))
        : Number(Number(dep.pay_amount).toFixed(2));

      const individualInfo = new IndividualInfo(
        bakongAccountId,
        merchantName,
        merchantCity,
        {
          currency: sdkCurrency,
          amount: payAmount,
          billNumber: refNum,
          storeLabel: merchantName,
          terminalLabel: 'AuraWallet',
          purposeOfTransaction: `Wallet Top-Up ${refNum}`.slice(0, 25),
          expirationTimestamp: expMs,
        }
      );

      const khqr = new BakongKHQR();
      const generated = khqr.generateIndividual(individualInfo);
      if (!generated || generated.status?.code !== 0 || !generated.data?.qr || !generated.data?.md5) {
        return jsonResponse({ error: generated?.status?.message ?? 'Failed to generate Wallet KHQR.' }, 500);
      }
      if (!BakongKHQR.verify(generated.data.qr)?.isValid) {
        return jsonResponse({ error: 'Generated Wallet KHQR failed CRC check.' }, 500);
      }

      const expIso = new Date(expMs).toISOString();
      await adminClient
        .from('wallet_deposits')
        .update({
          qr_payload: generated.data.qr,
          md5_hash: generated.data.md5,
          receiver_account: bakongAccountId,
          receiver_name: merchantName,
          expires_at: expIso,
          status: 'awaiting_verification',
        })
        .eq('id', dep.id);

      return jsonResponse({
        payment_id: dep.id,
        order_number: refNum,
        qr_string: generated.data.qr,
        md5: generated.data.md5,
        amount: payAmount,
        currency: payCurrency,
        receiver_account: bakongAccountId,
        receiver_name: merchantName,
        expires_at: expIso,
        status: 'awaiting_verification',
      });
    }

    const { data: payment, error: payErr } = await adminClient
      .from('payments')
      .select('*, orders(order_number, status)')
      .eq('id', payment_id)
      .single();

    if (payErr) {
      return jsonResponse({ error: `Payment lookup failed: ${payErr.message}` }, 500);
    }

    if (!payment) {
      return jsonResponse({ error: 'Payment record not found' }, 404);
    }

    if (payment.user_id !== userData.user.id) {
      return jsonResponse({ error: 'Forbidden' }, 403);
    }

    if (payment.method !== 'bakong_khqr') {
      return jsonResponse({ error: 'Payment method is not Bakong KHQR' }, 400);
    }

    if (['paid', 'cancelled', 'failed', 'refunded'].includes(payment.status)) {
      return jsonResponse({
        payment_id: payment.id,
        status: payment.status,
        message: `Payment is already in terminal state: ${payment.status}.`,
      }, 400);
    }

    const expiresAtMs = payment.expires_at
      ? new Date(payment.expires_at).getTime()
      : Date.now() + 15 * 60 * 1000;

    if (Date.now() > expiresAtMs) {
      await adminClient
        .from('payments')
        .update({ status: 'expired', failure_reason: 'KHQR payment window expired.' })
        .eq('id', payment.id);
      await adminClient
        .from('orders')
        .update({ payment_status: 'expired' })
        .eq('id', payment.order_id);
      return jsonResponse({
        payment_id: payment.id,
        status: 'expired',
        error: 'Payment window has expired. Please place a new order.',
      }, 400);
    }

    // Idempotency: return existing generated dynamic KHQR if present
    if (payment.qr_payload && payment.md5_hash && !String(payment.qr_payload).startsWith('PENDING_')) {
      return jsonResponse({
        payment_id: payment.id,
        order_number: payment.orders?.order_number ?? '',
        qr_string: payment.qr_payload,
        md5: payment.md5_hash,
        amount: Number(payment.amount),
        currency: payment.currency,
        receiver_account: payment.receiver_account ?? bakongAccountId,
        receiver_name: payment.receiver_name ?? merchantName,
        expires_at: payment.expires_at,
        status: payment.status,
      });
    }

    const orderNumber = String(payment.orders?.order_number ?? payment.order_id).slice(0, 25);
    const payCurrency = String(payment.currency ?? 'USD').toUpperCase();
    const sdkCurrency = payCurrency === 'KHR' ? khqrData.currency.khr : khqrData.currency.usd;
    const payAmount = payCurrency === 'KHR'
      ? Math.round(Number(payment.amount))
      : Number(Number(payment.amount).toFixed(2));

    if (!Number.isFinite(payAmount) || payAmount <= 0) {
      return jsonResponse({ error: 'Dynamic KHQR requires a positive order amount.' }, 400);
    }

    const optionalData = {
      currency: sdkCurrency,
      amount: payAmount,
      billNumber: orderNumber,
      storeLabel: merchantName,
      terminalLabel: 'AuraCheckout',
      purposeOfTransaction: `Order ${orderNumber}`.slice(0, 25),
      expirationTimestamp: expiresAtMs,
    };

    const individualInfo = new IndividualInfo(
      bakongAccountId,
      merchantName,
      merchantCity,
      optionalData
    );

    const khqr = new BakongKHQR();
    const generated = khqr.generateIndividual(individualInfo);

    if (!generated || generated.status?.code !== 0 || !generated.data?.qr || !generated.data?.md5) {
      return jsonResponse(
        { error: generated?.status?.message ?? 'Failed to generate official Bakong KHQR.' },
        500
      );
    }

    const isValid = BakongKHQR.verify(generated.data.qr)?.isValid;
    if (!isValid) {
      return jsonResponse({ error: 'Generated KHQR failed EMV CRC verification.' }, 500);
    }

    const expiresIso = new Date(expiresAtMs).toISOString();

    const { error: updErr } = await adminClient
      .from('payments')
      .update({
        qr_payload: generated.data.qr,
        md5_hash: generated.data.md5,
        receiver_account: bakongAccountId,
        receiver_name: merchantName,
        expires_at: expiresIso,
        status: 'awaiting_verification',
      })
      .eq('id', payment.id);

    if (updErr) {
      return jsonResponse({ error: updErr.message }, 500);
    }

    await adminClient
      .from('orders')
      .update({ payment_status: 'awaiting_verification' })
      .eq('id', payment.order_id);

    return jsonResponse({
      payment_id: payment.id,
      order_number: orderNumber,
      qr_string: generated.data.qr,
      md5: generated.data.md5,
      amount: payAmount,
      currency: payCurrency,
      receiver_account: bakongAccountId,
      receiver_name: merchantName,
      expires_at: expiresIso,
      status: 'awaiting_verification',
    });
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
