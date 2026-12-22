import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { corsHeaders } from '../_shared/cors.ts';
import { getSupabaseAdmin, getSupabaseClient, verifyAuth } from '../_shared/supabase.ts';

serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const anonClient = getSupabaseClient(req);
    const user = await verifyAuth(req, anonClient);
    if (user.is_anonymous) {
      return new Response(JSON.stringify({ error: 'Sign in required to send messages' }), {
        status: 403,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }
    const userId = user.id;

    const body = await req.json();
    const {
      roomId,
      text,
      type = 'text',
      time,
      client_id,
      media_url,
      file_name,
      file_size,
      linkTitle,
      linkSubtitle,
      linkTargetRoute,
      metadata,
    } = body;

    if (!roomId || !text) {
      return new Response(JSON.stringify({ error: 'Missing roomId or text' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const admin = getSupabaseAdmin();

    // Verify caller is a participant of roomId
    const { data: membership } = await admin
      .from('chat_participants')
      .select('userId')
      .eq('roomId', roomId)
      .eq('userId', userId)
      .maybeSingle();

    if (!membership) {
      return new Response(JSON.stringify({ error: 'Forbidden: not a participant in this room' }), {
        status: 403,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const messageTime = time || new Date().toISOString();
    const clientId = typeof client_id === 'string' ? client_id.trim() : '';

    if (clientId) {
      const { data: existingMessage, error: existingError } = await admin
        .from('chat_messages')
        .select()
        .eq('roomId', roomId)
        .eq('client_id', clientId)
        .limit(1)
        .maybeSingle();

      if (existingError) throw existingError;
      if (existingMessage) {
        await admin
          .from('chat_rooms')
          .update({
            lastMessageText: existingMessage.text,
            lastMessageTime: existingMessage.time,
          })
          .eq('id', roomId);

        return new Response(JSON.stringify({ success: true, message: existingMessage }), {
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        });
      }
    }

    // 1. Insert message
    const { data: message, error: msgError } = await admin
      .from('chat_messages')
      .insert({
        roomId,
        senderId: userId,
        text,
        time: messageTime,
        type,
        status: 'sent',
        ...(clientId ? { client_id: clientId } : {}),
        ...(media_url !== undefined ? { media_url } : {}),
        ...(file_name !== undefined ? { file_name } : {}),
        ...(file_size !== undefined ? { file_size } : {}),
        ...(linkTitle !== undefined ? { linkTitle } : {}),
        ...(linkSubtitle !== undefined ? { linkSubtitle } : {}),
        ...(linkTargetRoute !== undefined ? { linkTargetRoute } : {}),
        ...(metadata !== undefined ? { metadata } : {}),
      })
      .select()
      .single();

    if (msgError) {
      throw msgError;
    }

    // 2. Update room lastMessage info atomically
    await admin
      .from('chat_rooms')
      .update({
        lastMessageText: text,
        lastMessageTime: messageTime,
      })
      .eq('id', roomId);

    // 3. Best-effort push notification dispatch (honors metadata.is_silent)
    const isSilent = metadata && typeof metadata === 'object' && metadata.is_silent === true;
    if (!isSilent) {
      const supabaseUrl = Deno.env.get('SUPABASE_URL');
      const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
      if (supabaseUrl && serviceKey) {
        fetch(`${supabaseUrl}/functions/v1/dispatch-push-notification`, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${serviceKey}`,
          },
          body: JSON.stringify({
            type: 'MESSAGE_NEW',
            record: message,
          }),
        }).catch((pushErr) => {
          console.warn('[send-message] push dispatch notice:', pushErr);
        });
      }
    }

    return new Response(JSON.stringify({ success: true, message }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err: any) {
    return new Response(JSON.stringify({ error: err.message }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
