// Edge Function: send-push
// Dispatches remote FCM push notifications to registered user_device_tokens
// when FCM_SERVER_KEY is configured in Supabase Secrets; safely no-ops otherwise.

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
    const fcmServerKey = Deno.env.get('FCM_SERVER_KEY');

    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return jsonResponse({ error: 'Unauthorized' }, 401);
    }

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: userData } = await userClient.auth.getUser();
    if (!userData?.user) {
      return jsonResponse({ error: 'Unauthorized' }, 401);
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey);
    const { data: caller } = await adminClient
      .from('profiles')
      .select('role, is_active')
      .eq('id', userData.user.id)
      .maybeSingle();

    if (!caller || !caller.is_active || !['admin', 'manager', 'staff'].includes(caller.role)) {
      return jsonResponse({ error: 'Forbidden' }, 403);
    }

    const body = await req.json();
    const userId = body?.user_id as string | undefined;
    const title = String(body?.title ?? 'AuraStore Notification');
    const message = String(body?.body ?? '');

    let query = adminClient.from('user_device_tokens').select('token');
    if (userId) {
      query = query.eq('user_id', userId);
    }
    const { data: tokens } = await query;

    if (!fcmServerKey) {
      return jsonResponse({
        dispatched: 0,
        token_count: tokens?.length ?? 0,
        fcm_configured: false,
        message: 'In-app realtime notification saved; set FCM_SERVER_KEY for background FCM delivery.',
      });
    }

    let sent = 0;
    for (const row of tokens ?? []) {
      const res = await fetch('https://fcm.googleapis.com/fcm/send', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `key=${fcmServerKey}`,
        },
        body: JSON.stringify({
          to: row.token,
          notification: { title, body: message },
        }),
      });
      if (res.ok) sent++;
    }

    return jsonResponse({
      dispatched: sent,
      token_count: tokens?.length ?? 0,
      fcm_configured: true,
    });
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
