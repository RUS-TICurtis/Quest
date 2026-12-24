-- Fix create_chat_container RPC:
-- 1. Add `extensions` to search_path so gen_random_bytes() resolves on Supabase.
-- 2. Make generated invite codes strictly URL-safe (+ followed by base64url chars).
-- 3. Filter p_initial_member_ids against existing profiles so a stale UUID never rolls back creation.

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
SET search_path = public, extensions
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

  -- Insert creator + deduplicated existing initial members
  INSERT INTO public.chat_participants ("roomId", "userId", role)
  VALUES (v_room_id, v_creator_id, 'creator')
  ON CONFLICT ("roomId", "userId") DO UPDATE SET role = 'creator';

  IF p_initial_member_ids IS NOT NULL AND array_length(p_initial_member_ids, 1) > 0 THEN
    INSERT INTO public.chat_participants ("roomId", "userId", role)
    SELECT v_room_id, uid, 'member'
    FROM UNNEST(p_initial_member_ids) AS uid
    WHERE uid IS NOT NULL
      AND uid <> v_creator_id
      AND EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = uid)
    ON CONFLICT ("roomId", "userId") DO NOTHING;
  END IF;

  SELECT COUNT(*)::INT INTO v_member_count
  FROM public.chat_participants
  WHERE "roomId" = v_room_id;

  UPDATE public.chat_rooms
  SET member_count = v_member_count
  WHERE id = v_room_id;

  -- Create URL-safe default revocable invite link
  v_invite_code := '+' || replace(
    replace(
      replace(encode(gen_random_bytes(9), 'base64'), '/', '_'),
      '+',
      '-'
    ),
    '=',
    ''
  );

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
    'room_type', v_room_type,
    'handle', v_clean_handle,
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

-- Restrict chat_rooms UPDATE policy:
-- DMs remain updatable by either participant; groups/forums/channels require creator/admin role.
DROP POLICY IF EXISTS "Users can update their chat rooms" ON public.chat_rooms;
CREATE POLICY "Users can update their chat rooms" ON public.chat_rooms
  FOR UPDATE USING (
    CASE
      WHEN COALESCE(room_type, 'dm') IN ('group', 'forum', 'channel') THEN
        EXISTS (
          SELECT 1
          FROM public.chat_participants cp
          WHERE cp."roomId" = chat_rooms.id
            AND cp."userId" = auth.uid()
            AND cp.role IN ('creator', 'admin')
        )
      ELSE
        public.is_chat_participant(id)
    END
  );
