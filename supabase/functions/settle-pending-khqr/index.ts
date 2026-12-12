// Edge Function: settle-pending-khqr
// Background worker triggered via pg_cron or admin manual run:
// 1. Expires overdue KHQR payments & unpaid orders cleanly (restores stock).
// 2. Polls pending Bakong KHQR MD5 hashes against Bakong Open API (or relay)
//    so payments are settled even if the customer closes the app after paying.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-cron-secret',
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
    const cronSecret = Deno.env.get('KHQR_CRON_SECRET');

    const adminClient = createClient(supabaseUrl, serviceRoleKey);

    // Authorize either via cron secret header OR authenticated admin/staff JWT
    const reqCronSecret = req.headers.get('x-cron-secret');
    let authorized = Boolean(cronSecret && reqCronSecret && reqCronSecret === cronSecret);

    if (!authorized) {
      const authHeader = req.headers.get('Authorization');
      if (authHeader) {
        const userClient = createClient(supabaseUrl, anonKey, {
          global: { headers: { Authorization: authHeader } },
        });
        const { data: userData } = await userClient.auth.getUser();
        if (userData?.user) {
          const { data: prof } = await adminClient
            .from('profiles')
            .select('role, is_active')
            .eq('id', userData.user.id)
            .maybeSingle();
          if (prof && prof.is_active && ['admin', 'manager', 'staff'].includes(prof.role)) {
            authorized = true;
          }
        }
      }
    }

    if (!authorized) {
      return jsonResponse({ error: 'Unauthorized' }, 401);
    }

    // 1. Run expiry cleanup first so expired orders restore stock promptly
    const { data: cleanupRes } = await adminClient.rpc('cleanup_expired_khqr_and_orders');

    if (!bakongApiToken) {
      return jsonResponse({
        cleanup: cleanupRes ?? {},
        settled_orders: 0,
        settled_deposits: 0,
        note: 'BAKONG_API_TOKEN is not configured; only expiry cleanup executed.',
      });
    }

    const { data: settings } = await adminClient
      .from('store_settings')
      .select('bakong_account_id')
      .eq('id', 1)
      .maybeSingle();
    const defaultAccount = String(settings?.bakong_account_id ?? configuredAccountId ?? '').trim();

    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': `Bearer ${bakongApiToken}`,
    };
    if (bakongRelaySecret) {
      headers['x-relay-secret'] = bakongRelaySecret;
    }

    const nowIso = new Date().toISOString();
    let settledOrders = 0;
    let settledDeposits = 0;
    let checked = 0;

    // 2. Check active pending KHQR order payments
    const { data: pendingPayments } = await adminClient
      .from('payments')
      .select('*, orders(order_number)')
      .eq('method', 'bakong_khqr')
      .in('status', ['pending', 'awaiting_verification'])
      .not('md5_hash', 'is', null)
      .gt('expires_at', nowIso)
      .order('created_at', { ascending: true })
      .limit(20);

    for (const payment of pendingPayments ?? []) {
      checked++;
      try {
        const res = await fetch(`${bakongBaseUrl}/v1/check_transaction_by_md5`, {
          method: 'POST',
          headers,
          body: JSON.stringify({ md5: payment.md5_hash }),
        });
        const raw = await res.text();
        let json: Record<string, unknown> | null = null;
        try {
          json = JSON.parse(raw);
        } catch {
          continue;
        }
        if (!res.ok || json?.responseCode !== 0 || !json?.data) continue;

        const tx = json.data as Record<string, unknown>;
        const txHash = String(tx.hash ?? '').trim();
        const txToAccount = String(tx.toAccountId ?? '').trim();
        const txFromAccount = String(tx.fromAccountId ?? '').trim();
        const txCurrency = String(tx.currency ?? '').trim().toUpperCase();
        const txAmount = Number(tx.amount);
        const expectedAccount = String(payment.receiver_account ?? defaultAccount).trim();
        const expectedCurrency = String(payment.currency ?? 'USD').trim().toUpperCase();
        const expectedAmount = Number(payment.amount);
        const tolerance = expectedCurrency === 'KHR' ? 0.5 : 0.009;

        if (
          !txHash ||
          !expectedAccount ||
          txToAccount.toLowerCase() !== expectedAccount.toLowerCase() ||
          txCurrency !== expectedCurrency ||
          !Number.isFinite(txAmount) ||
          Math.abs(txAmount - expectedAmount) > tolerance
        ) {
          continue;
        }

        const { data: dup } = await adminClient
          .from('payments')
          .select('id')
          .eq('bakong_transaction_hash', txHash)
          .neq('id', payment.id)
          .maybeSingle();
        if (dup) continue;

        const { data: updatedRows } = await adminClient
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

        if (updatedRows && updatedRows.length > 0) {
          settledOrders++;
          await adminClient
            .from('orders')
            .update({
              payment_status: 'paid',
              status: 'confirmed',
              confirmed_at: new Date().toISOString(),
            })
            .eq('id', payment.order_id);

          if (payment.user_id) {
            await adminClient.from('notifications').insert({
              user_id: payment.user_id,
              title: `Payment Verified (${payment.orders?.order_number ?? ''})`,
              body: `Bakong KHQR payment of ${txAmount} ${txCurrency} confirmed automatically.`,
              type: 'payment',
              related_order_id: payment.order_id,
            });
          }
        }
      } catch {
        // Skip failed external lookup and retry next cron tick
      }
    }

    // 3. Check active pending wallet deposit KHQRs
    const { data: pendingDeposits } = await adminClient
      .from('wallet_deposits')
      .select('*')
      .in('status', ['pending', 'awaiting_verification'])
      .not('md5_hash', 'is', null)
      .gt('expires_at', nowIso)
      .order('created_at', { ascending: true })
      .limit(15);

    for (const dep of pendingDeposits ?? []) {
      checked++;
      try {
        const res = await fetch(`${bakongBaseUrl}/v1/check_transaction_by_md5`, {
          method: 'POST',
          headers,
          body: JSON.stringify({ md5: dep.md5_hash }),
        });
        const raw = await res.text();
        let json: Record<string, unknown> | null = null;
        try {
          json = JSON.parse(raw);
        } catch {
          continue;
        }
        if (!res.ok || json?.responseCode !== 0 || !json?.data) continue;

        const tx = json.data as Record<string, unknown>;
        const txHash = String(tx.hash ?? '').trim();
        const txToAccount = String(tx.toAccountId ?? '').trim();
        const txFromAccount = String(tx.fromAccountId ?? '').trim();
        const txCurrency = String(tx.currency ?? '').trim().toUpperCase();
        const txAmount = Number(tx.amount);
        const expectedAccount = String(dep.receiver_account ?? defaultAccount).trim();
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
          continue;
        }

        const { error: settleErr } = await adminClient.rpc('settle_khqr_wallet_deposit', {
          p_deposit_id: dep.id,
          p_tx_hash: txHash,
          p_from_account: txFromAccount,
          p_paid_amount: txAmount,
          p_paid_currency: txCurrency,
        });
        if (!settleErr) settledDeposits++;
      } catch {
        // Retry next tick
      }
    }

    return jsonResponse({
      cleanup: cleanupRes ?? {},
      checked,
      settled_orders: settledOrders,
      settled_deposits: settledDeposits,
    });
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
