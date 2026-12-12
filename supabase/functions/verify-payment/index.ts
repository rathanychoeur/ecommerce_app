// Edge Function: verify-payment
// Verifies payments through the official NBC Bakong Open API (`check_transaction_by_md5`).
// Strictly validates amount, currency, receiver account, and unique transaction hash.
// Never simulates or marks an order paid without real Bakong transaction verification.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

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
    const bakongApiToken = Deno.env.get('BAKONG_API_TOKEN');
    const configuredAccountId = Deno.env.get('BAKONG_ACCOUNT_ID');
    const bakongBaseUrl = Deno.env.get('BAKONG_BASE_URL') ?? 'https://api-bakong.nbc.gov.kh';
    const bakongRelaySecret = Deno.env.get('BAKONG_RELAY_SECRET');
    const gatewaySecret = Deno.env.get('ONLINE_GATEWAY_SECRET');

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

    const adminClient = createClient(supabaseUrl, serviceRoleKey);

    // -----------------------------------------------------------------------
    // WALLET DEPOSIT VERIFICATION BRANCH
    // -----------------------------------------------------------------------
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
        const { data: callerProfile } = await adminClient
          .from('profiles')
          .select('role, is_active')
          .eq('id', userData.user.id)
          .maybeSingle();
        if (!callerProfile || callerProfile.role !== 'admin' || !callerProfile.is_active) {
          return jsonResponse({ error: 'Forbidden' }, 403);
        }
      }

      if (dep.status === 'completed') {
        return jsonResponse({
          payment_id: dep.id,
          status: 'completed',
          gateway_configured: true,
          already_paid: true,
          transaction_hash: dep.bakong_transaction_hash,
          message: 'Wallet deposit already verified and credited.',
        });
      }

      if (['cancelled', 'failed', 'expired'].includes(dep.status)) {
        return jsonResponse({
          payment_id: dep.id,
          status: dep.status,
          gateway_configured: true,
          message: `Deposit is ${dep.status}.`,
        });
      }

      if (dep.expires_at && new Date(dep.expires_at).getTime() < Date.now()) {
        await adminClient.from('wallet_deposits').update({ status: 'expired' }).eq('id', dep.id);
        return jsonResponse({
          payment_id: dep.id,
          status: 'expired',
          gateway_configured: true,
          message: 'Deposit QR window expired.',
        });
      }

      if (!bakongApiToken) {
        return jsonResponse({
          payment_id: dep.id,
          status: dep.status,
          gateway_configured: false,
          message: 'BAKONG_API_TOKEN secret is not configured on the server.',
        }, 501);
      }

      if (!dep.md5_hash) {
        return jsonResponse({
          payment_id: dep.id,
          status: dep.status,
          gateway_configured: true,
          message: 'Deposit KHQR not initialized yet.',
        }, 400);
      }

      const headers: Record<string, string> = {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': `Bearer ${bakongApiToken}`,
      };
      if (bakongRelaySecret) {
        headers['x-relay-secret'] = bakongRelaySecret;
      }

      const bakongRes = await fetch(`${bakongBaseUrl}/v1/check_transaction_by_md5`, {
        method: 'POST',
        headers,
        body: JSON.stringify({ md5: dep.md5_hash }),
      });

      const rawBody = await bakongRes.text();
      let bakongJson: Record<string, unknown> | null = null;
      try {
        bakongJson = JSON.parse(rawBody);
      } catch {
        const titleMatch = rawBody.match(/<title>([^<]+)<\/title>/i);
        const htmlSummary = titleMatch ? titleMatch[1].trim() : 'Non-JSON HTML response';
        return jsonResponse({
          payment_id: dep.id,
          status: 'awaiting_verification',
          gateway_configured: true,
          bakong_http_status: bakongRes.status,
          bakong_blocked: true,
          message: `Bakong API returned HTTP ${bakongRes.status} (${htmlSummary}) from cloud edge IP.`,
        });
      }

      if (!bakongRes.ok || bakongJson?.responseCode !== 0 || !bakongJson?.data) {
        return jsonResponse({
          payment_id: dep.id,
          status: 'awaiting_verification',
          gateway_configured: true,
          message:
            (bakongJson?.responseMessage as string | undefined) ??
            'Transaction not settled yet at Bakong.',
        });
      }

      const tx = bakongJson.data as Record<string, unknown>;
      const txHash = String(tx.hash ?? '').trim();
      const txToAccount = String(tx.toAccountId ?? '').trim();
      const txFromAccount = String(tx.fromAccountId ?? '').trim();
      const txCurrency = String(tx.currency ?? '').trim().toUpperCase();
      const txAmount = Number(tx.amount);
      const expectedAccount = String(dep.receiver_account ?? configuredAccountId ?? '').trim();
      const expectedCurrency = String(dep.pay_currency ?? 'USD').trim().toUpperCase();
      const expectedAmount = Number(dep.pay_amount);
      const tolerance = expectedCurrency === 'KHR' ? 0.5 : 0.009;

      if (
        !txHash ||
        !expectedAccount ||
        txToAccount.toLowerCase() !== expectedAccount.toLowerCase() ||
        txCurrency !== expectedCurrency ||
        !Number.isFinite(txAmount) ||
        Math.abs(txAmount - expectedAmount) > tolerance
      ) {
        await adminClient.from('wallet_deposits').update({ status: 'failed' }).eq('id', dep.id);
        return jsonResponse({
          payment_id: dep.id,
          status: 'failed',
          gateway_configured: true,
          message: 'Bakong deposit verification mismatch (amount, currency, or receiver).',
        });
      }

      const { data: settled, error: settleErr } = await adminClient.rpc(
        'settle_khqr_wallet_deposit',
        {
          p_deposit_id: dep.id,
          p_tx_hash: txHash,
          p_from_account: txFromAccount,
          p_paid_amount: txAmount,
          p_paid_currency: txCurrency,
        }
      );

      if (settleErr) {
        return jsonResponse({ error: settleErr.message }, 500);
      }

      return jsonResponse({
        payment_id: dep.id,
        status: 'completed',
        gateway_configured: true,
        transaction_hash: txHash,
        from_account_id: txFromAccount,
        paid_amount: txAmount,
        paid_currency: txCurrency,
        wallet_balance: settled?.balance,
        message: 'Bakong KHQR wallet deposit verified and credited!',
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

    // Allow payment owner or admin
    if (payment.user_id !== userData.user.id) {
      const { data: callerProfile } = await adminClient
        .from('profiles')
        .select('role, is_active')
        .eq('id', userData.user.id)
        .maybeSingle();

      if (!callerProfile || callerProfile.role !== 'admin' || !callerProfile.is_active) {
        return jsonResponse({ error: 'Forbidden' }, 403);
      }
    }

    // Terminal states short-circuit safely (idempotent, prevents duplicate processing)
    if (payment.status === 'paid') {
      return jsonResponse({
        payment_id: payment.id,
        status: 'paid',
        gateway_configured: true,
        already_paid: true,
        transaction_hash: payment.bakong_transaction_hash,
        message: 'Payment already verified and settled.',
      });
    }

    if (['cancelled', 'failed', 'refunded', 'expired'].includes(payment.status)) {
      return jsonResponse({
        payment_id: payment.id,
        status: payment.status,
        gateway_configured: true,
        message: payment.failure_reason ?? `Payment is ${payment.status}.`,
      });
    }

    // Expiration check
    if (payment.expires_at && new Date(payment.expires_at).getTime() < Date.now()) {
      await adminClient
        .from('payments')
        .update({ status: 'expired', failure_reason: 'Payment window expired.' })
        .eq('id', payment.id)
        .in('status', ['pending', 'awaiting_verification']);

      await adminClient
        .from('orders')
        .update({ payment_status: 'expired' })
        .eq('id', payment.order_id);

      return jsonResponse({
        payment_id: payment.id,
        status: 'expired',
        gateway_configured: true,
        message: 'Payment session has expired.',
      });
    }

    if (payment.method === 'cod') {
      return jsonResponse({
        payment_id: payment.id,
        status: payment.status,
        gateway_configured: true,
        message: 'Cash on Delivery payments are verified upon delivery by staff.',
      });
    }

    if (payment.method === 'bakong_khqr') {
      if (!bakongApiToken) {
        return jsonResponse({
          payment_id: payment.id,
          status: payment.status,
          gateway_configured: false,
          message: 'BAKONG_API_TOKEN secret is not configured on the server.',
        }, 501);
      }

      const md5 = payment.md5_hash;
      if (!md5) {
        return jsonResponse({
          payment_id: payment.id,
          status: payment.status,
          gateway_configured: true,
          message: 'Dynamic KHQR has not been initialized yet for this payment.',
        }, 400);
      }

      // Query official NBC Bakong Open API (directly or via Cambodia-hosted relay)
      const headers: Record<string, string> = {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': `Bearer ${bakongApiToken}`,
      };
      if (bakongRelaySecret) {
        headers['x-relay-secret'] = bakongRelaySecret;
      }

      const bakongRes = await fetch(`${bakongBaseUrl}/v1/check_transaction_by_md5`, {
        method: 'POST',
        headers,
        body: JSON.stringify({ md5 }),
      });

      const rawBody = await bakongRes.text();
      let bakongJson: Record<string, unknown> | null = null;
      try {
        bakongJson = JSON.parse(rawBody);
      } catch {
        const titleMatch = rawBody.match(/<title>([^<]+)<\/title>/i);
        const htmlSummary = titleMatch ? titleMatch[1].trim() : 'Non-JSON HTML response';
        return jsonResponse({
          payment_id: payment.id,
          status: 'awaiting_verification',
          gateway_configured: true,
          bakong_http_status: bakongRes.status,
          bakong_blocked: true,
          message: `Bakong API returned HTTP ${bakongRes.status} (${htmlSummary}) from cloud edge IP. NBC Bakong often restricts non-Cambodian cloud IPs.`,
        });
      }

      if (!bakongRes.ok || bakongJson?.responseCode !== 0 || !bakongJson?.data) {
        return jsonResponse({
          payment_id: payment.id,
          status: 'awaiting_verification',
          gateway_configured: true,
          message:
            (bakongJson?.responseMessage as string | undefined) ??
            'Transaction not settled yet at Bakong. Please scan and complete payment.',
        });
      }

      const tx = bakongJson.data as Record<string, unknown>;
      const txHash = String(tx.hash ?? '').trim();
      const txToAccount = String(tx.toAccountId ?? '').trim();
      const txFromAccount = String(tx.fromAccountId ?? '').trim();
      const txCurrency = String(tx.currency ?? '').trim().toUpperCase();
      const txAmount = Number(tx.amount);

      const expectedAccount = String(payment.receiver_account ?? configuredAccountId ?? '').trim();
      const expectedCurrency = String(payment.currency ?? 'USD').trim().toUpperCase();
      const expectedAmount = Number(payment.amount);

      // 1. Verify transaction hash exists and hasn't been used by another payment
      if (!txHash) {
        await adminClient.from('payments').update({
          status: 'failed',
          failure_reason: 'Bakong response missing transaction hash.',
          gateway_payload: bakongJson,
        }).eq('id', payment.id);
        await adminClient.from('orders').update({ payment_status: 'failed' }).eq('id', payment.order_id);
        return jsonResponse({ payment_id: payment.id, status: 'failed', gateway_configured: true, message: 'Invalid Bakong transaction hash.' });
      }

      const { data: duplicateTx } = await adminClient
        .from('payments')
        .select('id')
        .eq('bakong_transaction_hash', txHash)
        .neq('id', payment.id)
        .maybeSingle();

      if (duplicateTx) {
        await adminClient.from('payments').update({
          status: 'failed',
          failure_reason: 'Duplicate Bakong transaction hash detected.',
          gateway_payload: bakongJson,
        }).eq('id', payment.id);
        await adminClient.from('orders').update({ payment_status: 'failed' }).eq('id', payment.order_id);
        return jsonResponse({
          payment_id: payment.id,
          status: 'failed',
          gateway_configured: true,
          message: 'Duplicate transaction hash rejected.',
        });
      }

      // 2. Verify receiver account
      if (!expectedAccount || txToAccount.toLowerCase() !== expectedAccount.toLowerCase()) {
        const reason = `Receiver account mismatch (expected ${expectedAccount}, got ${txToAccount}).`;
        await adminClient.from('payments').update({
          status: 'failed',
          failure_reason: reason,
          gateway_payload: bakongJson,
        }).eq('id', payment.id);
        await adminClient.from('orders').update({ payment_status: 'failed' }).eq('id', payment.order_id);
        return jsonResponse({ payment_id: payment.id, status: 'failed', gateway_configured: true, message: reason });
      }

      // 3. Verify currency
      if (txCurrency !== expectedCurrency) {
        const reason = `Currency mismatch (expected ${expectedCurrency}, got ${txCurrency}).`;
        await adminClient.from('payments').update({
          status: 'failed',
          failure_reason: reason,
          gateway_payload: bakongJson,
        }).eq('id', payment.id);
        await adminClient.from('orders').update({ payment_status: 'failed' }).eq('id', payment.order_id);
        return jsonResponse({ payment_id: payment.id, status: 'failed', gateway_configured: true, message: reason });
      }

      // 4. Verify exact payment amount (strict tolerance)
      const tolerance = expectedCurrency === 'KHR' ? 0.5 : 0.009;
      if (!Number.isFinite(txAmount) || Math.abs(txAmount - expectedAmount) > tolerance) {
        const reason = `Amount mismatch (expected ${expectedAmount} ${expectedCurrency}, got ${txAmount} ${txCurrency}).`;
        await adminClient.from('payments').update({
          status: 'failed',
          failure_reason: reason,
          gateway_payload: bakongJson,
        }).eq('id', payment.id);
        await adminClient.from('orders').update({ payment_status: 'failed' }).eq('id', payment.order_id);
        return jsonResponse({ payment_id: payment.id, status: 'failed', gateway_configured: true, message: reason });
      }

      // Atomic conditional update to prevent concurrent duplicate settlement
      const { data: updatedRows, error: settleErr } = await adminClient
        .from('payments')
        .update({
          status: 'paid',
          bakong_transaction_hash: txHash,
          from_account_id: txFromAccount || null,
          paid_amount: txAmount,
          paid_currency: txCurrency,
          verified_at: new Date().toISOString(),
          gateway_payload: tx,
        })
        .eq('id', payment.id)
        .in('status', ['pending', 'awaiting_verification'])
        .select('id');

      if (settleErr) {
        return jsonResponse({ error: settleErr.message }, 500);
      }

      if (updatedRows && updatedRows.length > 0) {
        await adminClient
          .from('orders')
          .update({
            payment_status: 'paid',
            status: 'confirmed',
            confirmed_at: new Date().toISOString(),
          })
          .eq('id', payment.order_id);

        await adminClient.from('notifications').insert({
          user_id: payment.user_id,
          title: `Payment Verified (${payment.orders?.order_number ?? ''})`,
          body: `Bakong KHQR payment of ${txAmount} ${txCurrency} confirmed (Ref: ${txHash.slice(0, 12)}...).`,
          type: 'payment',
          related_order_id: payment.order_id,
        });
      }

      return jsonResponse({
        payment_id: payment.id,
        status: 'paid',
        gateway_configured: true,
        transaction_hash: txHash,
        from_account_id: txFromAccount,
        paid_amount: txAmount,
        paid_currency: txCurrency,
        message: 'Bakong KHQR payment verified and confirmed.',
      });
    }

    if (payment.method === 'online_gateway') {
      if (!gatewaySecret) {
        return jsonResponse({
          payment_id: payment.id,
          status: payment.status,
          gateway_configured: false,
          message: 'ONLINE_GATEWAY_SECRET is not configured on the server.',
        }, 501);
      }
    }

    return jsonResponse({
      payment_id: payment.id,
      status: payment.status,
      gateway_configured: true,
    });
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
