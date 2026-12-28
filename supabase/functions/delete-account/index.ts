import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

async function purgeUserStorageBucket(
  // deno-lint-ignore no-explicit-any
  supabaseAdmin: any,
  bucket: string,
  userId: string,
): Promise<void> {
  try {
    const prefixes = [userId, `avatars/${userId}`, `stories/${userId}`, `chat/${userId}`];
    for (const prefix of prefixes) {
      const { data: items, error } = await supabaseAdmin.storage
        .from(bucket)
        .list(prefix, { limit: 1000 });
      if (error || !items || items.length === 0) continue;

      const paths = items
        // deno-lint-ignore no-explicit-any
        .filter((item: any) => item?.name && item.id !== null)
        // deno-lint-ignore no-explicit-any
        .map((item: any) => `${prefix}/${item.name}`);

      if (paths.length > 0) {
        await supabaseAdmin.storage.from(bucket).remove(paths);
      }
    }
  } catch (err) {
    console.error(`[delete-account] Storage purge warning (${bucket}):`, err);
  }
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    if (req.method !== "POST") {
      return new Response(
        JSON.stringify({ error: "Method not allowed" }),
        {
          status: 405,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return new Response(
        JSON.stringify({ error: "Missing authorization header" }),
        {
          status: 401,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

    const supabaseClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const token = authHeader.replace("Bearer ", "").trim();
    const {
      data: { user },
      error: authError,
    } = await supabaseClient.auth.getUser(token);

    if (authError || !user) {
      return new Response(
        JSON.stringify({ error: "Unauthorized" }),
        {
          status: 401,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey);
    let targetUserId = user.id;

    // Optional admin override for moderation/support deletions.
    let body: { target_user_id?: string } = {};
    try {
      body = await req.json();
    } catch {
      // Body is optional.
    }

    if (body.target_user_id && body.target_user_id !== user.id) {
      const { data: callerProfile } = await supabaseAdmin
        .from("profiles")
        .select("role")
        .eq("id", user.id)
        .single();

      if (
        callerProfile?.role === "admin" ||
        callerProfile?.role === "super_admin"
      ) {
        targetUserId = body.target_user_id;
      } else {
        return new Response(
          JSON.stringify({
            error: "Forbidden: Only admins can delete other accounts",
          }),
          {
            status: 403,
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          },
        );
      }
    }

    // 1. Clear non-cascading FK references that would block auth.users deletion.
    await Promise.allSettled([
      supabaseAdmin
        .from("videos")
        .update({ reviewed_by: null })
        .eq("reviewed_by", targetUserId),
      supabaseAdmin
        .from("creator_videos")
        .update({ reviewed_by: null })
        .eq("reviewed_by", targetUserId),
      supabaseAdmin.from("stories").delete().eq("user_id", targetUserId),
      supabaseAdmin.from("push_devices").delete().eq("user_id", targetUserId),
    ]);

    // 2. Purge user-owned media objects in Supabase Storage.
    await purgeUserStorageBucket(supabaseAdmin, "gallery", targetUserId);

    // 3. Hard-delete auth.users (triggers ON DELETE CASCADE across profiles,
    //    videos, beacons, call_sessions, chat_messages, user_locations,
    //    comments, anonymous_inbox_notes, user_presence, etc.).
    const { error: deleteUserError } = await supabaseAdmin.auth.admin.deleteUser(
      targetUserId,
    );

    if (deleteUserError) {
      throw new Error(`Failed to delete auth user: ${deleteUserError.message}`);
    }

    return new Response(
      JSON.stringify({
        success: true,
        message: "Quest account and associated data permanently deleted.",
      }),
      {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  } catch (error: unknown) {
    const message =
      error instanceof Error ? error.message : "Internal Server Error";
    console.error("[delete-account] Error:", message);
    return new Response(
      JSON.stringify({ error: message }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  }
});
