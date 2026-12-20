-- ============================================================================
-- Chat RBAC Bitmask Engine, Governance, Invite Links, Join Requests & Topics
-- Additive migration extending existing public.chat_rooms & chat_participants
-- Date: 2026-12-20
-- ============================================================================
-- Permission Flag Constants (Application-Level Reference, BIGINT bitmask)
--   1 << 0  (1)    : SEND_TEXT
--   1 << 1  (2)    : SEND_MEDIA (Photos, Videos, Files, Voice)
--   1 << 2  (4)    : SEND_STICKERS_GIFS
--   1 << 3  (8)    : EMBED_LINKS
--   1 << 4  (16)   : SEND_POLLS
--   1 << 5  (32)   : ADD_MEMBERS
--   1 << 6  (64)   : PIN_MESSAGES
--   1 << 7  (128)  : MANAGE_TOPICS (Create/Close/Pin Forum Topics)
--   1 << 8  (256)  : CHANGE_INFO (Edit Title, Avatar, Description)
--   1 << 9  (512)  : DELETE_OTHERS_MESSAGES
--   1 << 10 (1024) : BAN_AND_APPROVE_MEMBERS
--   1 << 11 (2048) : PROMOTE_ADMINS
--
-- Default Member Mask: 63 (0b00111111)
-- Full Creator Mask:   4095 (0b111111111111)
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 1. Extend public.chat_rooms with governance & visibility columns
ALTER TABLE public.chat_rooms
  ADD COLUMN IF NOT EXISTS owner_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS is_public BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS default_member_permissions BIGINT NOT NULL DEFAULT 63,
  ADD COLUMN IF NOT EXISTS slow_mode_seconds INT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS auto_delete_seconds INT,
  ADD COLUMN IF NOT EXISTS history_visible_to_new_members BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS require_admin_approval BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS restrict_saving_content BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS member_count INT NOT NULL DEFAULT 1;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chat_rooms_slow_mode_non_negative'
  ) THEN
    ALTER TABLE public.chat_rooms
      ADD CONSTRAINT chat_rooms_slow_mode_non_negative
      CHECK (slow_mode_seconds >= 0);
  END IF;
END $$;

-- Backfill owner_id from earliest 'creator' participant
WITH creators AS (
  SELECT DISTINCT ON ("roomId")
    "roomId",
    "userId"
  FROM public.chat_participants
  WHERE role = 'creator'
  ORDER BY "roomId", "joinedAt" ASC
)
UPDATE public.chat_rooms cr
SET owner_id = c."userId"
FROM creators c
WHERE cr.id = c."roomId"
  AND cr.owner_id IS NULL;

-- Backfill member_count accurately
UPDATE public.chat_rooms cr
SET member_count = sub.cnt
FROM (
  SELECT "roomId", COUNT(*)::INT AS cnt
  FROM public.chat_participants
  GROUP BY "roomId"
) sub
WHERE cr.id = sub."roomId";

-- Case-insensitive unique handle index for public/handle lookup
CREATE UNIQUE INDEX IF NOT EXISTS idx_chat_rooms_handle_lower_unique
  ON public.chat_rooms (LOWER(handle))
  WHERE handle IS NOT NULL AND handle <> '';

-- 2. Extend public.chat_participants with RBAC override columns
UPDATE public.chat_participants
SET role = 'member'
WHERE role IS NULL OR role NOT IN ('creator', 'admin', 'member', 'banned');

ALTER TABLE public.chat_participants
  ADD COLUMN IF NOT EXISTS custom_admin_title VARCHAR(32),
  ADD COLUMN IF NOT EXISTS allow_permissions BIGINT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS deny_permissions BIGINT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS is_muted BOOLEAN NOT NULL DEFAULT false;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chat_participants_role_check'
  ) THEN
    ALTER TABLE public.chat_participants
      ADD CONSTRAINT chat_participants_role_check
      CHECK (role IN ('creator', 'admin', 'member', 'banned'));
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_chat_participants_user_role
  ON public.chat_participants ("userId", role);

-- 3. Forum Topics (used when room_type = 'forum')
CREATE TABLE IF NOT EXISTS public.chat_topics (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id UUID NOT NULL REFERENCES public.chat_rooms(id) ON DELETE CASCADE,
  creator_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  title VARCHAR(100) NOT NULL,
  icon_color INT NOT NULL DEFAULT 3379436,
  icon_emoji VARCHAR(16),
  is_closed BOOLEAN NOT NULL DEFAULT false,
  is_pinned BOOLEAN NOT NULL DEFAULT false,
  is_general BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_chat_topics_room
  ON public.chat_topics (room_id, is_pinned DESC, created_at ASC);

ALTER TABLE public.chat_topics ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Members view chat topics" ON public.chat_topics;
CREATE POLICY "Members view chat topics" ON public.chat_topics
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.chat_participants cp
      WHERE cp."roomId" = chat_topics.room_id
        AND cp."userId" = auth.uid()
        AND cp.role <> 'banned'
    )
  );

DROP POLICY IF EXISTS "Admins manage chat topics" ON public.chat_topics;
CREATE POLICY "Admins manage chat topics" ON public.chat_topics
  FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.chat_participants cp
      WHERE cp."roomId" = chat_topics.room_id
        AND cp."userId" = auth.uid()
        AND cp.role IN ('creator', 'admin')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.chat_participants cp
      WHERE cp."roomId" = chat_topics.room_id
        AND cp."userId" = auth.uid()
        AND cp.role IN ('creator', 'admin')
    )
  );

-- Optional topic_id column on chat_messages for forum thread filtering
ALTER TABLE public.chat_messages
  ADD COLUMN IF NOT EXISTS topic_id UUID REFERENCES public.chat_topics(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_chat_messages_topic
  ON public.chat_messages (topic_id)
  WHERE topic_id IS NOT NULL;

-- 4. Revocable & Expirable Invite Links
CREATE TABLE IF NOT EXISTS public.chat_invite_links (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id UUID NOT NULL REFERENCES public.chat_rooms(id) ON DELETE CASCADE,
  creator_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  invite_code VARCHAR(32) NOT NULL UNIQUE,
  label VARCHAR(64),
  requires_approval BOOLEAN NOT NULL DEFAULT false,
  max_uses INT CHECK (max_uses IS NULL OR max_uses > 0),
  use_count INT NOT NULL DEFAULT 0,
  expires_at TIMESTAMPTZ,
  is_revoked BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_chat_invite_links_room
  ON public.chat_invite_links (room_id, is_revoked, created_at DESC);

ALTER TABLE public.chat_invite_links ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admins manage invite links" ON public.chat_invite_links;
CREATE POLICY "Admins manage invite links" ON public.chat_invite_links
  FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.chat_participants cp
      WHERE cp."roomId" = chat_invite_links.room_id
        AND cp."userId" = auth.uid()
        AND cp.role IN ('creator', 'admin')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.chat_participants cp
      WHERE cp."roomId" = chat_invite_links.room_id
        AND cp."userId" = auth.uid()
        AND cp.role IN ('creator', 'admin')
    )
  );

-- 5. Pending Join-Approval Queue
CREATE TABLE IF NOT EXISTS public.chat_join_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id UUID NOT NULL REFERENCES public.chat_rooms(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  invite_link_id UUID REFERENCES public.chat_invite_links(id) ON DELETE SET NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'approved', 'rejected')),
  reviewed_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  requested_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  reviewed_at TIMESTAMPTZ,
  UNIQUE (room_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_chat_join_requests_room_status
  ON public.chat_join_requests (room_id, status, requested_at ASC);

ALTER TABLE public.chat_join_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admins view and review join requests" ON public.chat_join_requests;
CREATE POLICY "Admins view and review join requests" ON public.chat_join_requests
  FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.chat_participants cp
      WHERE cp."roomId" = chat_join_requests.room_id
        AND cp."userId" = auth.uid()
        AND cp.role IN ('creator', 'admin')
    )
    OR user_id = auth.uid()
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.chat_participants cp
      WHERE cp."roomId" = chat_join_requests.room_id
        AND cp."userId" = auth.uid()
        AND cp.role IN ('creator', 'admin')
    )
    OR user_id = auth.uid()
  );

-- 6. Effective Permissions Calculator (Single lookup, bitmask algebra)
CREATE OR REPLACE FUNCTION public.get_effective_permissions(
  p_room_id UUID,
  p_user_id UUID
)
RETURNS BIGINT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_default BIGINT;
  v_role TEXT;
  v_allow BIGINT;
  v_deny BIGINT;
BEGIN
  SELECT default_member_permissions INTO v_default
  FROM public.chat_rooms
  WHERE id = p_room_id;

  SELECT role, allow_permissions, deny_permissions
    INTO v_role, v_allow, v_deny
  FROM public.chat_participants
  WHERE "roomId" = p_room_id
    AND "userId" = p_user_id;

  IF v_role IS NULL OR v_role = 'banned' THEN
    RETURN 0;
  ELSIF v_role = 'creator' THEN
    RETURN 4095;
  ELSE
    RETURN (COALESCE(v_default, 63) | COALESCE(v_allow, 0)) & (~COALESCE(v_deny, 0));
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.get_effective_permissions(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_effective_permissions(UUID, UUID) TO authenticated;

-- 7. Debounced Public Handle Availability Checker
CREATE OR REPLACE FUNCTION public.is_chat_handle_available(p_handle TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clean TEXT := LOWER(TRIM(COALESCE(p_handle, '')));
BEGIN
  IF v_clean !~ '^[a-z0-9_]{5,32}$' THEN
    RETURN FALSE;
  END IF;

  RETURN NOT EXISTS (
    SELECT 1
    FROM public.chat_rooms
    WHERE LOWER(handle) = v_clean
  );
END;
$$;

REVOKE ALL ON FUNCTION public.is_chat_handle_available(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_chat_handle_available(TEXT) TO authenticated;

-- 8. Atomic Container Creation RPC (Room + Members + Default Invite + #General Topic)
CREATE OR REPLACE FUNCTION public.create_chat_container(
  p_room_type TEXT,
  p_title TEXT,
  p_description TEXT DEFAULT NULL,
  p_avatar_url TEXT DEFAULT NULL,
  p_is_public BOOLEAN DEFAULT FALSE,
  p_handle TEXT DEFAULT NULL,
  p_default_member_permissions BIGINT DEFAULT 63,
  p_slow_mode_seconds INT DEFAULT 0,
  p_auto_delete_seconds INT DEFAULT NULL,
  p_history_visible_to_new_members BOOLEAN DEFAULT TRUE,
  p_require_admin_approval BOOLEAN DEFAULT FALSE,
  p_restrict_saving_content BOOLEAN DEFAULT FALSE,
  p_initial_member_ids UUID[] DEFAULT '{}'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_creator_id UUID := auth.uid();
  v_room_type TEXT := LOWER(COALESCE(p_room_type, 'group'));
  v_clean_handle TEXT := NULL;
  v_room_id UUID;
  v_invite_code TEXT;
  v_default_topic_id UUID;
  v_member_count INT;
  v_now TIMESTAMPTZ := NOW();
  v_last_msg TEXT;
BEGIN
  IF v_creator_id IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Authentication required to create a group or channel';
  END IF;

  IF v_room_type NOT IN ('group', 'forum', 'channel') THEN
    RAISE EXCEPTION 'Invalid container type: %', v_room_type;
  END IF;

  IF TRIM(COALESCE(p_title, '')) = '' THEN
    RAISE EXCEPTION 'Title cannot be empty';
  END IF;

  IF p_is_public THEN
    v_clean_handle := LOWER(TRIM(COALESCE(p_handle, '')));
    IF v_clean_handle !~ '^[a-z0-9_]{5,32}$' THEN
      RAISE EXCEPTION 'Handle must be 5-32 letters, numbers, or underscores';
    END IF;
    IF EXISTS (SELECT 1 FROM public.chat_rooms WHERE LOWER(handle) = v_clean_handle) THEN
      RAISE EXCEPTION 'Handle is already taken';
    END IF;
  END IF;

  v_last_msg := CASE v_room_type
    WHEN 'channel' THEN 'Channel created'
    WHEN 'forum' THEN 'Forum created'
    ELSE 'Group created'
  END;

  INSERT INTO public.chat_rooms (
    name,
    description,
    "avatarUrl",
    "isGroup",
    room_type,
    owner_id,
    is_public,
    handle,
    default_member_permissions,
    slow_mode_seconds,
    auto_delete_seconds,
    history_visible_to_new_members,
    require_admin_approval,
    restrict_saving_content,
    member_count,
    "lastMessageText",
    "lastMessageTime"
  )
  VALUES (
    TRIM(p_title),
    NULLIF(TRIM(COALESCE(p_description, '')), ''),
    NULLIF(TRIM(COALESCE(p_avatar_url, '')), ''),
    v_room_type IN ('group', 'forum'),
    v_room_type,
    v_creator_id,
    p_is_public,
    v_clean_handle,
    COALESCE(p_default_member_permissions, 63),
    GREATEST(COALESCE(p_slow_mode_seconds, 0), 0),
    p_auto_delete_seconds,
    COALESCE(p_history_visible_to_new_members, TRUE),
    COALESCE(p_require_admin_approval, FALSE),
    COALESCE(p_restrict_saving_content, FALSE),
    1,
    v_last_msg,
    v_now
  )
  RETURNING id INTO v_room_id;

  -- Insert creator + deduplicated initial members
  INSERT INTO public.chat_participants ("roomId", "userId", role)
  VALUES (v_room_id, v_creator_id, 'creator')
  ON CONFLICT ("roomId", "userId") DO UPDATE SET role = 'creator';

  IF p_initial_member_ids IS NOT NULL AND array_length(p_initial_member_ids, 1) > 0 THEN
    INSERT INTO public.chat_participants ("roomId", "userId", role)
    SELECT v_room_id, uid, 'member'
    FROM UNNEST(p_initial_member_ids) AS uid
    WHERE uid IS NOT NULL AND uid <> v_creator_id
    ON CONFLICT ("roomId", "userId") DO NOTHING;
  END IF;

  SELECT COUNT(*)::INT INTO v_member_count
  FROM public.chat_participants
  WHERE "roomId" = v_room_id;

  UPDATE public.chat_rooms
  SET member_count = v_member_count
  WHERE id = v_room_id;

  -- Create default revocable invite link
  v_invite_code := '+' || encode(gen_random_bytes(9), 'base64');
  v_invite_code := replace(replace(replace(v_invite_code, '/', '_'), '+', '+'), '=', '');

  INSERT INTO public.chat_invite_links (
    room_id,
    creator_id,
    invite_code,
    label,
    requires_approval
  )
  VALUES (
    v_room_id,
    v_creator_id,
    v_invite_code,
    'Default Invite Link',
    COALESCE(p_require_admin_approval, FALSE)
  );

  -- Create default #General topic when room_type = 'forum'
  IF v_room_type = 'forum' THEN
    INSERT INTO public.chat_topics (
      room_id,
      creator_id,
      title,
      icon_color,
      icon_emoji,
      is_pinned,
      is_general
    )
    VALUES (
      v_room_id,
      v_creator_id,
      'General',
      3379436,
      '#',
      TRUE,
      TRUE
    )
    RETURNING id INTO v_default_topic_id;
  END IF;

  RETURN jsonb_build_object(
    'room_id', v_room_id,
    'invite_code', v_invite_code,
    'default_topic_id', v_default_topic_id,
    'member_count', v_member_count
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_chat_container(
  TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT, BIGINT, INT, INT, BOOLEAN, BOOLEAN, BOOLEAN, UUID[]
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_chat_container(
  TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT, BIGINT, INT, INT, BOOLEAN, BOOLEAN, BOOLEAN, UUID[]
) TO authenticated;
