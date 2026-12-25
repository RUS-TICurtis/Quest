-- ============================================================================
-- Instant Chat Sign-In Bootstrap RPC (2026-12-25)
-- 1. Adds `is_pinned` to `chat_participants` so pinned threads follow users
--    across devices and fresh installs.
-- 2. Adds `get_chat_bootstrap(p_messages_per_room INT DEFAULT 20)` returning
--    all threads (with unread_count, is_pinned, is_muted, is_archived, peer
--    profile metadata) plus the last N messages per thread in ONE round-trip.
-- ============================================================================

ALTER TABLE public.chat_participants
  ADD COLUMN IF NOT EXISTS is_pinned BOOLEAN NOT NULL DEFAULT false;

DROP FUNCTION IF EXISTS public.get_chat_bootstrap(INT);
CREATE OR REPLACE FUNCTION public.get_chat_bootstrap(
  p_messages_per_room INT DEFAULT 20
)
RETURNS JSONB
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  WITH user_threads AS (
    SELECT
      cr.id AS room_id,
      cr.name AS room_name,
      COALESCE(cr.room_type, CASE WHEN COALESCE(cr."isGroup", false) THEN 'group' ELSE 'dm' END) AS room_type,
      COALESCE(cr."isGroup", false) AS is_group,
      cr."avatarUrl" AS avatar_url,
      cr.handle AS handle,
      cr.description AS description,
      cr."lastMessageText" AS last_message_text,
      cr."lastMessageTime" AS last_message_time,
      COALESCE(me.unread_count, 0) AS unread_count,
      COALESCE(me.is_pinned, false) AS is_pinned,
      COALESCE(me.is_muted, false) AS is_muted,
      COALESCE(me.is_archived, false) AS is_archived,
      me.role AS current_user_role,
      (
        SELECT COUNT(*)::INT
        FROM public.chat_participants cp_cnt
        WHERE cp_cnt."roomId" = cr.id
      ) AS member_count,
      peer."userId" AS other_user_id,
      peer_prof.name AS other_user_name,
      peer_prof.username AS other_user_username,
      peer_prof.avatar_url AS other_user_avatar_url,
      peer."lastReadAt" AS peer_last_read_at
    FROM public.chat_participants me
    JOIN public.chat_rooms cr ON cr.id = me."roomId"
    LEFT JOIN LATERAL (
      SELECT cp_p."userId", cp_p."lastReadAt"
      FROM public.chat_participants cp_p
      WHERE cp_p."roomId" = cr.id
        AND cp_p."userId" <> auth.uid()
        AND COALESCE(cr."isGroup", false) = false
        AND COALESCE(cr.room_type, 'dm') = 'dm'
      LIMIT 1
    ) peer ON true
    LEFT JOIN public.profiles peer_prof ON peer_prof.id = peer."userId"
    WHERE me."userId" = auth.uid()
    ORDER BY cr."lastMessageTime" DESC NULLS LAST
  ),
  recent_messages AS (
    SELECT
      m.id,
      m."roomId" AS room_id,
      m."senderId" AS sender_id,
      m.text,
      m."createdAt" AS created_at,
      m.type,
      m.media_url,
      m.file_name,
      m.file_size,
      m."linkTitle" AS link_title,
      m."linkSubtitle" AS link_subtitle,
      m."linkTargetRoute" AS link_target_route,
      m.metadata
    FROM user_threads ut
    CROSS JOIN LATERAL (
      SELECT cm.*
      FROM public.chat_messages cm
      WHERE cm."roomId" = ut.room_id
      ORDER BY cm."createdAt" DESC
      LIMIT GREATEST(1, LEAST(COALESCE(p_messages_per_room, 20), 50))
    ) m
  )
  SELECT jsonb_build_object(
    'threads', COALESCE((SELECT jsonb_agg(to_jsonb(ut)) FROM user_threads ut), '[]'::jsonb),
    'messages', COALESCE((SELECT jsonb_agg(to_jsonb(rm)) FROM recent_messages rm), '[]'::jsonb)
  );
$$;

REVOKE ALL ON FUNCTION public.get_chat_bootstrap(INT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_chat_bootstrap(INT) TO authenticated;
