import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "npm:@supabase/supabase-js";
import { RtcTokenBuilder, RtcRole } from "npm:agora-token@2.0.5";

/**
 * stage-token
 *
 * Issues an official Agora AccessToken2 (007...) RTC token for:
 *   1. Quest Stage audio rooms (`stage_id`)
 *   2. User-to-user audio/video calls (`call_id`)
 *
 * Validates the caller's Supabase auth session (blocking guests),
 * verifies stage host or call participant entitlement, and binds a
 * deterministic positive 31-bit integer Agora UID derived from `user.id`.
 *
 * Required Secrets:
 *   AGORA_APP_ID            — Agora Project App ID
 *   AGORA_APP_CERTIFICATE   — Agora Project Primary App Certificate
 *   SUPABASE_URL            — Auto-injected by Supabase Edge Functions runtime
 *   SUPABASE_ANON_KEY       — Auto-injected by Supabase Edge Functions runtime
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

/** Deterministic positive 31-bit integer UID from a Supabase UUID string. */
function uuidToAgoraUid(uuid: string): number {
  let hash = 2166136261;
  for (let i = 0; i < uuid.length; i++) {
    hash ^= uuid.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  const uid = hash & 0x7fffffff;
  return uid === 0 ? 1 : uid;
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

    const agoraAppId = Deno.env.get("AGORA_APP_ID");
    const agoraAppCert = Deno.env.get("AGORA_APP_CERTIFICATE");
    if (!agoraAppId || !agoraAppCert) {
      return new Response(
        JSON.stringify({ error: "Stage RTC credentials are not configured on server" }),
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
      // Stage room: verify stage exists and is active
      const { data: stageRoom, error: stageErr } = await supabase
        .from("stage_rooms")
        .select("id, hostId, isActive")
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
      if (requestedRole === "host" && !isHost) {
        return new Response(
          JSON.stringify({ error: "Forbidden: only the stage host can request host role" }),
          { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      channelId = stageId!;
      effectiveRole = requestedRole === "host"
        ? "host"
        : requestedRole === "speaker"
        ? "speaker"
        : "audience";
    }

    const agoraUid = uuidToAgoraUid(user.id);
    const agoraRole =
      effectiveRole === "audience" ? RtcRole.SUBSCRIBER : RtcRole.PUBLISHER;

    const expirationTimeInSeconds = 86400; // 24 hours
    const currentTimestamp = Math.floor(Date.now() / 1000);
    const privilegeExpiredTs = currentTimestamp + expirationTimeInSeconds;

    const rtcToken = RtcTokenBuilder.buildTokenWithUid(
      agoraAppId,
      agoraAppCert,
      channelId,
      agoraUid,
      agoraRole,
      privilegeExpiredTs,
      privilegeExpiredTs
    );

    return new Response(
      JSON.stringify({
        token: rtcToken,
        channel_id: channelId,
        stage_id: stageId ?? null,
        call_id: callId ?? null,
        uid: agoraUid,
        user_id: user.id,
        role: effectiveRole,
        app_id: agoraAppId,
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
