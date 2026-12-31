import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "npm:@supabase/supabase-js";
import { AccessToken } from "npm:livekit-server-sdk@2.13.0";

/**
 * stage-token
 *
 * Issues an official LiveKit JWT access token for:
 *   1. Quest Stage audio rooms (`stage_id`)
 *   2. User-to-user audio/video calls (`call_id`)
 *
 * Validates the caller's Supabase auth session (blocking guests) and
 * verifies stage host or call participant entitlement.
 *
 * Required Secrets:
 *   LIVEKIT_API_KEY       — LiveKit Cloud or Self-Hosted API Key
 *   LIVEKIT_API_SECRET    — LiveKit Cloud or Self-Hosted API Secret
 *   LIVEKIT_URL           — LiveKit WebSocket URL (wss://...)
 *   LIVEKIT_FALLBACK_URL  — Optional fallback LiveKit WebSocket URL
 *   SUPABASE_URL          — Auto-injected by Supabase Edge Functions runtime
 *   SUPABASE_ANON_KEY     — Auto-injected by Supabase Edge Functions runtime
 */

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

interface StageTokenPayload {
  stage_id?: string;
  call_id?: string;
  role?: "host" | "speaker" | "audience";
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method Not Allowed" }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader?.startsWith("Bearer ")) {
    return new Response(
      JSON.stringify({ error: "Missing or invalid Authorization header" }),
      { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }

  const token = authHeader.replace("Bearer ", "");
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    { global: { headers: { Authorization: authHeader } } }
  );

  const { data: { user }, error: authError } = await supabase.auth.getUser(token);
  if (authError || !user || user.is_anonymous) {
    return new Response(
      JSON.stringify({ error: "Unauthorized", detail: authError?.message ?? "Non-guest session required" }),
      { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }

  try {
    const body: StageTokenPayload = await req.json();
    const stageId = body.stage_id?.trim();
    const callId = body.call_id?.trim();
    const requestedRole = body.role || "audience";

    if (!stageId && !callId) {
      return new Response(
        JSON.stringify({ error: "Missing required parameter: stage_id or call_id" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const livekitApiKey = Deno.env.get("LIVEKIT_API_KEY");
    const livekitApiSecret = Deno.env.get("LIVEKIT_API_SECRET");
    const livekitUrl = (Deno.env.get("LIVEKIT_URL") ?? "").trim();
    const livekitFallbackUrl = (Deno.env.get("LIVEKIT_FALLBACK_URL") ?? "").trim();
    if (!livekitApiKey || !livekitApiSecret || !livekitUrl) {
      return new Response(
        JSON.stringify({ error: "LiveKit RTC credentials or URL are not configured on server" }),
        { status: 503, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    let channelId: string;
    let effectiveRole: "host" | "speaker" | "audience" = "audience";

    if (callId) {
      // User-to-user call: verify caller/callee participation
      const { data: callSession, error: callErr } = await supabase
        .from("call_sessions")
        .select("id, channel_id, caller_id, callee_id, status")
        .eq("id", callId)
        .maybeSingle();

      if (callErr || !callSession) {
        return new Response(
          JSON.stringify({ error: "Call session not found" }),
          { status: 404, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      if (callSession.caller_id !== user.id && callSession.callee_id !== user.id) {
        return new Response(
          JSON.stringify({ error: "Forbidden: not a participant in this call" }),
          { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      if (["ended", "declined", "missed"].includes(callSession.status)) {
        return new Response(
          JSON.stringify({ error: "Call session has already ended" }),
          { status: 410, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      channelId = callSession.channel_id;
      effectiveRole = "speaker"; // Both parties publish audio/video in a 1:1 call
    } else {
      // Stage / Group Call / Community Voice room: verify room, membership, kick state & DB role
      const { data: stageRoom, error: stageErr } = await supabase
        .from("stage_rooms")
        .select("id, hostId, isActive, kind, community_id, chat_room_id")
        .eq("id", stageId!)
        .maybeSingle();

      if (stageErr || !stageRoom) {
        return new Response(
          JSON.stringify({ error: "Stage room not found" }),
          { status: 404, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      if (stageRoom.isActive === false) {
        return new Response(
          JSON.stringify({ error: "Stage room is no longer active" }),
          { status: 410, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      const isHost = stageRoom.hostId === user.id;

      // Enforce community membership for guild-scoped rooms
      if (stageRoom.community_id && !isHost) {
        const { data: membership } = await supabase
          .from("community_members")
          .select("user_id")
          .eq("community_id", stageRoom.community_id)
          .eq("user_id", user.id)
          .maybeSingle();
        if (!membership) {
          return new Response(
            JSON.stringify({ error: "Forbidden: community membership required" }),
            { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
          );
        }
      }

      // Enforce chat membership for group_call rooms
      if (stageRoom.chat_room_id && !isHost) {
        const { data: chatMember } = await supabase
          .from("chat_participants")
          .select("user_id")
          .eq("room_id", stageRoom.chat_room_id)
          .eq("user_id", user.id)
          .maybeSingle();
        if (!chatMember) {
          return new Response(
            JSON.stringify({ error: "Forbidden: group chat membership required" }),
            { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
          );
        }
      }

      // Check authoritative stage_participants row for kick status & verified speaker role
      const { data: participant } = await supabase
        .from("stage_participants")
        .select("role, kicked_at")
        .eq("stage_id", stageId!)
        .eq("user_id", user.id)
        .maybeSingle();

      if (participant?.kicked_at) {
        return new Response(
          JSON.stringify({ error: "Forbidden: removed from this stage" }),
          { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      if (requestedRole === "host" && !isHost) {
        return new Response(
          JSON.stringify({ error: "Forbidden: only the stage host can request host role" }),
          { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      channelId = stageId!;
      const roomKind = stageRoom.kind ?? "stage";
      const dbRole = participant?.role;
      const isOpenSpeakRoom =
        roomKind === "group_call" || roomKind === "community_voice";

      if (isHost) {
        effectiveRole = "host";
      } else if (
        dbRole === "host" ||
        dbRole === "co_host" ||
        dbRole === "speaker" ||
        isOpenSpeakRoom
      ) {
        effectiveRole = "speaker";
      } else {
        // Untrusted client cannot self-elevate to speaker without DB promotion
        effectiveRole = "audience";
      }
    }

    const canPublish = effectiveRole !== "audience";
    const expirationTimeInSeconds = callId ? 7200 : 3600; // 2h 1:1 call, 1h stage/group
    const currentTimestamp = Math.floor(Date.now() / 1000);
    const privilegeExpiredTs = currentTimestamp + expirationTimeInSeconds;

    const at = new AccessToken(livekitApiKey, livekitApiSecret, {
      identity: user.id,
      ttl: expirationTimeInSeconds,
    });
    at.addGrant({
      roomJoin: true,
      room: channelId,
      canPublish,
      canSubscribe: true,
      canPublishData: true,
    });
    const rtcToken = await at.toJwt();

    return new Response(
      JSON.stringify({
        token: rtcToken,
        url: livekitUrl,
        fallback_url: livekitFallbackUrl,
        channel_id: channelId,
        stage_id: stageId ?? null,
        call_id: callId ?? null,
        user_id: user.id,
        role: effectiveRole,
        expires_in: expirationTimeInSeconds,
        expires_at: privilegeExpiredTs,
      }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : "Failed to generate RTC token";
    return new Response(
      JSON.stringify({ error: message }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
