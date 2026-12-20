-- ============================================================================
-- Group & Channel In-Room Atomic RPCs & Extended Thread Hydration (2026-12-20)
-- Additive migration extending 20261220000000_chat_rbac_and_governance.sql
-- ============================================================================

-- 1. Upgrade get_user_chat_threads() to return governance & RBAC metadata
DROP FUNCTION IF EXISTS public.get_user_chat_threads();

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
  peer_last_read_at TIMESTAMPTZ,
  is_public BOOLEAN,
  owner_id UUID,
  default_member_permissions BIGINT,
  slow_mode_seconds INT,
  auto_delete_seconds INT,
  require_admin_approval BOOLEAN,
  restrict_saving_content BOOLEAN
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
    COALESCE(
      cr.member_count,
      (SELECT COUNT(*)::INT FROM public.chat_participants cp_cnt WHERE cp_cnt."roomId" = cr.id)
    ) AS member_count,
    peer."userId" AS other_user_id,
    peer_prof.name AS other_user_name,
    peer_prof.username AS other_user_username,
    peer_prof.avatar_url AS other_user_avatar_url,
    peer."lastReadAt" AS peer_last_read_at,
    COALESCE(cr.is_public, false) AS is_public,
    cr.owner_id AS owner_id,
    COALESCE(cr.default_member_permissions, 63) AS default_member_permissions,
    COALESCE(cr.slow_mode_seconds, 0) AS slow_mode_seconds,
    cr.auto_delete_seconds AS auto_delete_seconds,
    COALESCE(cr.require_admin_approval, false) AS require_admin_approval,
    COALESCE(cr.restrict_saving_content, false) AS restrict_saving_content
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

-- 2. Atomic Join via Invite Link (respects revocation, expiry, max_uses & approval gates)
CREATE OR REPLACE FUNCTION public.join_chat_via_link(p_invite_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_link public.chat_invite_links%ROWTYPE;
  v_room_approval BOOLEAN;
  v_existing_role TEXT;
BEGIN
  IF v_user_id IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Authentication required to join';
  END IF;

  SELECT * INTO v_link
  FROM public.chat_invite_links
  WHERE invite_code = TRIM(COALESCE(p_invite_code, ''))
  FOR UPDATE;

  IF NOT FOUND OR v_link.is_revoked THEN
    RAISE EXCEPTION 'Invite link is invalid or revoked';
  END IF;

  IF v_link.expires_at IS NOT NULL AND v_link.expires_at < NOW() THEN
    RAISE EXCEPTION 'Invite link has expired';
  END IF;

  IF v_link.max_uses IS NOT NULL AND v_link.use_count >= v_link.max_uses THEN
    RAISE EXCEPTION 'Invite link has reached its maximum uses';
  END IF;

  SELECT role INTO v_existing_role
  FROM public.chat_participants
  WHERE "roomId" = v_link.room_id AND "userId" = v_user_id;

  IF v_existing_role = 'banned' THEN
    RAISE EXCEPTION 'You are banned from this room';
  END IF;

  IF v_existing_role IS NOT NULL THEN
    RETURN jsonb_build_object('status', 'already_member', 'room_id', v_link.room_id);
  END IF;

  SELECT COALESCE(require_admin_approval, FALSE) INTO v_room_approval
  FROM public.chat_rooms
  WHERE id = v_link.room_id;

  IF v_link.requires_approval OR v_room_approval THEN
    INSERT INTO public.chat_join_requests (room_id, user_id, invite_link_id, status)
    VALUES (v_link.room_id, v_user_id, v_link.id, 'pending')
    ON CONFLICT (room_id, user_id) DO UPDATE
      SET status = 'pending', invite_link_id = v_link.id, requested_at = NOW();

    RETURN jsonb_build_object('status', 'pending_approval', 'room_id', v_link.room_id);
  END IF;

  INSERT INTO public.chat_participants ("roomId", "userId", role)
  VALUES (v_link.room_id, v_user_id, 'member')
  ON CONFLICT ("roomId", "userId") DO NOTHING;

  UPDATE public.chat_invite_links
  SET use_count = use_count + 1
  WHERE id = v_link.id;

  UPDATE public.chat_rooms
  SET member_count = (
    SELECT COUNT(*)::INT FROM public.chat_participants WHERE "roomId" = v_link.room_id
  )
  WHERE id = v_link.room_id;

  RETURN jsonb_build_object('status', 'joined', 'room_id', v_link.room_id);
END;
$$;

REVOKE ALL ON FUNCTION public.join_chat_via_link(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.join_chat_via_link(TEXT) TO authenticated;

-- 3. Atomic Join-Request Review (Approve / Reject + member_count refresh)
CREATE OR REPLACE FUNCTION public.review_join_request(
  p_request_id UUID,
  p_approve BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_reviewer_id UUID := auth.uid();
  v_req public.chat_join_requests%ROWTYPE;
  v_caller_role TEXT;
BEGIN
  IF v_reviewer_id IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT * INTO v_req
  FROM public.chat_join_requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Join request not found';
  END IF;

  SELECT role INTO v_caller_role
  FROM public.chat_participants
  WHERE "roomId" = v_req.room_id AND "userId" = v_reviewer_id;

  IF v_caller_role IS NULL OR v_caller_role NOT IN ('creator', 'admin') THEN
    RAISE EXCEPTION 'Only creators and admins can review join requests';
  END IF;

  UPDATE public.chat_join_requests
  SET
    status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
    reviewed_by = v_reviewer_id,
    reviewed_at = NOW()
  WHERE id = p_request_id;

  IF p_approve THEN
    INSERT INTO public.chat_participants ("roomId", "userId", role)
    VALUES (v_req.room_id, v_req.user_id, 'member')
    ON CONFLICT ("roomId", "userId") DO UPDATE SET role = 'member';

    IF v_req.invite_link_id IS NOT NULL THEN
      UPDATE public.chat_invite_links
      SET use_count = use_count + 1
      WHERE id = v_req.invite_link_id;
    END IF;

    UPDATE public.chat_rooms
    SET member_count = (
      SELECT COUNT(*)::INT FROM public.chat_participants WHERE "roomId" = v_req.room_id
    )
    WHERE id = v_req.room_id;
  END IF;

  RETURN jsonb_build_object(
    'status', CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
    'room_id', v_req.room_id,
    'user_id', v_req.user_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.review_join_request(UUID, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.review_join_request(UUID, BOOLEAN) TO authenticated;

-- 4. Atomic Member Role & Bitmask Override Update (protects creator role)
CREATE OR REPLACE FUNCTION public.update_member_role(
  p_room_id UUID,
  p_target_user_id UUID,
  p_role TEXT,
  p_custom_title TEXT DEFAULT NULL,
  p_allow BIGINT DEFAULT 0,
  p_deny BIGINT DEFAULT 0
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_caller_id UUID := auth.uid();
  v_caller_role TEXT;
  v_target_role TEXT;
BEGIN
  IF v_caller_id IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF p_role NOT IN ('admin', 'member', 'banned') THEN
    RAISE EXCEPTION 'Invalid target role: %', p_role;
  END IF;

  SELECT role INTO v_caller_role
  FROM public.chat_participants
  WHERE "roomId" = p_room_id AND "userId" = v_caller_id;

  IF v_caller_role IS NULL OR v_caller_role NOT IN ('creator', 'admin') THEN
    RAISE EXCEPTION 'Only creators and admins can update member roles';
  END IF;

  SELECT role INTO v_target_role
  FROM public.chat_participants
  WHERE "roomId" = p_room_id AND "userId" = p_target_user_id;

  IF v_target_role = 'creator' THEN
    RAISE EXCEPTION 'Cannot modify the room creator role';
  END IF;

  UPDATE public.chat_participants
  SET
    role = p_role,
    custom_admin_title = NULLIF(TRIM(COALESCE(p_custom_title, '')), ''),
    allow_permissions = COALESCE(p_allow, 0),
    deny_permissions = COALESCE(p_deny, 0)
  WHERE "roomId" = p_room_id AND "userId" = p_target_user_id;

  UPDATE public.chat_rooms
  SET member_count = (
    SELECT COUNT(*)::INT
    FROM public.chat_participants
    WHERE "roomId" = p_room_id AND role <> 'banned'
  )
  WHERE id = p_room_id;
END;
$$;

REVOKE ALL ON FUNCTION public.update_member_role(UUID, UUID, TEXT, TEXT, BIGINT, BIGINT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_member_role(UUID, UUID, TEXT, TEXT, BIGINT, BIGINT) TO authenticated;
