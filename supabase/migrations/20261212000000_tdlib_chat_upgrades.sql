-- ============================================================================
-- TDLib-Inspired Chat Upgrades (2026-12-12)
-- 1. Participant roles ('creator', 'admin', 'member') & archive flag
-- 2. Backfill earliest participant of existing channels as 'creator'
-- 3. Enforce broadcast channel write permissions in chat_messages INSERT RLS
-- 4. Single-query get_user_chat_threads() RPC to eliminate N+1 cold-boot sync
-- ============================================================================

-- 1. Participant role & per-user archive flag
ALTER TABLE public.chat_participants
  ADD COLUMN IF NOT EXISTS role TEXT NOT NULL DEFAULT 'member',
  ADD COLUMN IF NOT EXISTS is_archived BOOLEAN NOT NULL DEFAULT false;

-- 2. Backfill earliest participant of each existing channel as 'creator'
WITH first_channel_members AS (
  SELECT DISTINCT ON (cp."roomId")
    cp."roomId",
    cp."userId"
  FROM public.chat_participants cp
  JOIN public.chat_rooms cr ON cr.id = cp."roomId"
  WHERE COALESCE(cr.room_type, 'dm') = 'channel'
  ORDER BY cp."roomId", cp."joinedAt" ASC
)
UPDATE public.chat_participants cp
SET role = 'creator'
FROM first_channel_members fcm
WHERE cp."roomId" = fcm."roomId"
  AND cp."userId" = fcm."userId"
  AND cp.role = 'member';

-- 3. Enforce broadcast channel write RLS (only 'creator' or 'admin' can post)
DROP POLICY IF EXISTS "Participants insert chat messages" ON public.chat_messages;
CREATE POLICY "Participants insert chat messages" ON public.chat_messages
  FOR INSERT TO authenticated
  WITH CHECK (
    NOT public.is_guest()
    AND auth.uid() = "senderId"
    AND EXISTS (
      SELECT 1
      FROM public.chat_participants cp
      JOIN public.chat_rooms cr ON cr.id = cp."roomId"
      WHERE cp."roomId" = "chat_messages"."roomId"
        AND cp."userId" = auth.uid()
        AND (
          COALESCE(cr.room_type, 'dm') <> 'channel'
          OR cp.role IN ('creator', 'admin')
        )
    )
  );

-- 4. Single-query inbox hydration RPC (replaces per-room N+1 queries)
CREATE OR REPLACE FUNCTION public.get_user_chat_threads()
RETURNS TABLE (
  room_id UUID,
  room_name TEXT,
  room_type TEXT,
  is_group BOOLEAN,
  avatar_url TEXT,
  handle TEXT,
  description TEXT,
  last_message_text TEXT,
  last_message_time TIMESTAMPTZ,
  unread_count INT,
  is_archived BOOLEAN,
  current_user_role TEXT,
  member_count INT,
  other_user_id UUID,
  other_user_name TEXT,
  other_user_username TEXT,
  other_user_avatar_url TEXT,
  peer_last_read_at TIMESTAMPTZ
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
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
  ORDER BY cr."lastMessageTime" DESC NULLS LAST;
$$;

REVOKE ALL ON FUNCTION public.get_user_chat_threads() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_user_chat_threads() TO authenticated;
