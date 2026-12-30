import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const ALLOWED_ORIGINS = new Set([
  "https://qwst.run",
  "https://questrun-one.vercel.app",
]);

function buildCorsHeaders(req: Request): Record<string, string> {
  const origin = req.headers.get("origin") ?? "";
  const allowedOrigin = ALLOWED_ORIGINS.has(origin)
    ? origin
    : "https://qwst.run";
  return {
    "Access-Control-Allow-Origin": allowedOrigin,
    "Access-Control-Allow-Headers":
      "authorization, x-client-info, apikey, content-type",
    "Vary": "Origin",
  };
}

// Lightweight in-memory rate limiter (5 requests per 10 min per IP+handle).
const WINDOW_MS = 10 * 60 * 1000;
const MAX_REQUESTS = 5;
const buckets = new Map<string, number[]>();

function isRateLimited(key: string): boolean {
  const now = Date.now();
  const prev = (buckets.get(key) ?? []).filter((t) => now - t < WINDOW_MS);
  if (prev.length >= MAX_REQUESTS) {
    buckets.set(key, prev);
    return true;
  }
  prev.push(now);
  buckets.set(key, prev);
  return false;
}

function generateReplyToken(): string {
  const bytes = new Uint8Array(24);
  crypto.getRandomValues(bytes);
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

serve(async (req) => {
  const corsHeaders = buildCorsHeaders(req);
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    // GET ?t=<reply_token> — Anonymous web sender checks opened/reply status.
    if (req.method === "GET") {
      const url = new URL(req.url);
      const token = (url.searchParams.get("t") ?? "").trim();
      if (token.length < 32 || token.length > 96 || !/^[a-f0-9]+$/i.test(token)) {
        return new Response(
          JSON.stringify({ error: "Invalid reply token." }),
          {
            status: 400,
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          },
        );
      }

      const supabaseAdmin = createClient(
        Deno.env.get("SUPABASE_URL") ?? "",
        Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
      );

      const { data: note, error } = await supabaseAdmin
        .from("anonymous_inbox_notes")
        .select("body, created_at, read_at, reply_text, replied_at")
        .eq("reply_token", token)
        .maybeSingle();

      if (error || !note) {
        return new Response(
          JSON.stringify({ error: "Message not found." }),
          {
            status: 404,
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          },
        );
      }

      return new Response(
        JSON.stringify({
          body: note.body,
          created_at: note.created_at,
          opened: note.read_at != null,
          read_at: note.read_at,
          reply_text: note.reply_text,
          replied_at: note.replied_at,
        }),
        {
          status: 200,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    if (req.method !== "POST") {
      return new Response(
        JSON.stringify({ error: "Method not allowed" }),
        {
          status: 405,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const payload = await req.json().catch(() => ({}));
    const rawHandle = String(payload?.handle ?? "").trim().replace(/^@/, "");
    const rawBody = String(payload?.body ?? "").trim();
    const honeypot = String(payload?.website ?? "").trim();

    // Silently accept honeypot bot submissions without writing to DB.
    if (honeypot.length > 0) {
      return new Response(
        JSON.stringify({ success: true }),
        {
          status: 200,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    if (!rawHandle) {
      return new Response(
        JSON.stringify({ error: "Recipient handle is required." }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    if (rawBody.length < 1 || rawBody.length > 500) {
      return new Response(
        JSON.stringify({
          error: "Message must be between 1 and 500 characters.",
        }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const clientIp =
      req.headers.get("cf-connecting-ip")?.trim() ??
      req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ??
      "unknown";
    if (isRateLimited(`${clientIp}:${rawHandle.toLowerCase()}`)) {
      return new Response(
        JSON.stringify({
          error: "Too many messages sent. Please wait a few minutes.",
        }),
        {
          status: 429,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );

    const isUuid =
      /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
        rawHandle,
      );

    const profileQuery = supabaseAdmin
      .from("profiles")
      .select("id, username")
      .limit(1);

    const { data: profiles, error: profileError } = isUuid
      ? await profileQuery.eq("id", rawHandle)
      : await profileQuery.ilike("username", rawHandle);

    if (profileError || !profiles || profiles.length === 0) {
      return new Response(
        JSON.stringify({ error: "Quest user not found." }),
        {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const recipientId = profiles[0].id as string;

    const replyToken = generateReplyToken();
    const { data: inserted, error: insertError } = await supabaseAdmin
      .from("anonymous_inbox_notes")
      .insert({
        recipient_id: recipientId,
        body: rawBody,
        source: "web",
        reply_token: replyToken,
      })
      .select("id")
      .single();

    if (insertError) {
      throw new Error(insertError.message);
    }

    // Best-effort in-app notification for the recipient.
    await supabaseAdmin.from("notifications").insert({
      user_id: recipientId,
      type: "quest_ngl_new",
      title: "New Quest NGL",
      body: "Someone sent you an anonymous message from the web.",
      data: { note_id: inserted?.id, source: "web" },
    });

    return new Response(
      JSON.stringify({ success: true, reply_token: replyToken }),
      {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : "Internal Server Error";
    console.error("[send-public-ngl] Error:", message);
    return new Response(
      JSON.stringify({ error: message }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  }
});
