// Edge Function: delete-account
// Store-compliant account deletion (Google Play / Apple App Store).
// Cancels active pending orders (restoring stock), purges PII / private records,
// preserves anonymized financial ledger snapshots where needed, and deletes
// the Supabase Auth user cleanly via service_role admin API.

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

    const userId = userData.user.id;
    const body = await req.json().catch(() => ({}));
    const confirmText = String(body?.confirm ?? '').trim().toUpperCase();
    if (confirmText !== 'DELETE') {
      return jsonResponse(
        { error: 'Please type DELETE to confirm permanent account deletion.' },
        400,
      );
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey);

    // Block deleting the last active super-admin to prevent accidental lockout
    const { data: profile } = await adminClient
      .from('profiles')
      .select('role')
      .eq('id', userId)
      .maybeSingle();

    if (profile?.role === 'admin') {
      const { count } = await adminClient
        .from('profiles')
        .select('id', { count: 'exact', head: true })
        .eq('role', 'admin')
        .eq('is_active', true);
      if ((count ?? 0) <= 1) {
        return jsonResponse(
          { error: 'Cannot delete the sole active administrator account.' },
          400,
        );
      }
    }

    // Cancel any open pending orders and restore stock before removing profile
    const { data: pendingOrders } = await adminClient
      .from('orders')
      .select('id')
      .eq('user_id', userId)
      .eq('status', 'pending');

    if (pendingOrders && pendingOrders.length > 0) {
      for (const ord of pendingOrders) {
        const { data: items } = await adminClient
          .from('order_items')
          .select('product_id, quantity, selected_size, selected_color')
          .eq('order_id', ord.id);

        if (items) {
          for (const it of items) {
            if (!it.product_id) continue;
            const { data: prod } = await adminClient
              .from('products')
              .select('stock_quantity, sales_count')
              .eq('id', it.product_id)
              .maybeSingle();
            if (prod) {
              await adminClient
                .from('products')
                .update({
                  stock_quantity: (prod.stock_quantity ?? 0) + (it.quantity ?? 0),
                  sales_count: Math.max(0, (prod.sales_count ?? 0) - (it.quantity ?? 0)),
                })
                .eq('id', it.product_id);
            }
          }
        }
        await adminClient
          .from('orders')
          .update({
            status: 'cancelled',
            cancelled_at: new Date().toISOString(),
            shipping_address: { deleted_user: true },
          })
          .eq('id', ord.id);
      }
    }

    // Anonymize PII on remaining historical orders before deleting profile (user_id -> SET NULL via FK)
    await adminClient
      .from('orders')
      .update({
        shipping_address: { anonymized: true },
        customer_notes: null,
      })
      .eq('user_id', userId);

    // Explicitly purge private personal tables
    await adminClient.from('user_device_tokens').delete().eq('user_id', userId);
    await adminClient.from('notifications').delete().eq('user_id', userId);
    await adminClient.from('wishlists').delete().eq('user_id', userId);
    await adminClient.from('addresses').delete().eq('user_id', userId);
    await adminClient.from('carts').delete().eq('user_id', userId);
    await adminClient.from('user_preferences').delete().eq('user_id', userId);
    await adminClient.from('support_tickets').delete().eq('user_id', userId);
    await adminClient.from('return_requests').delete().eq('user_id', userId);

    // Delete profile row & Auth user
    await adminClient.from('profiles').delete().eq('id', userId);
    const { error: deleteErr } = await adminClient.auth.admin.deleteUser(userId);

    if (deleteErr) {
      return jsonResponse({ error: `Account cleanup error: ${deleteErr.message}` }, 500);
    }

    return jsonResponse({
      success: true,
      message: 'Your account and personal data have been permanently deleted.',
    });
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
