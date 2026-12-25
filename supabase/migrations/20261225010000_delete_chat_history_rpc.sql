-- ============================================================================
-- Telegram-Grade Chat History Deletion RPC (2026-12-25)
-- Supports unilateral two-way DM wipe (`p_revoke_for_both = true`) and
-- single-user leave / history removal (`p_revoke_for_both = false`).
-- ============================================================================

DROP FUNCTION IF EXISTS public.delete_chat_history(UUID, BOOLEAN);
CREATE OR REPLACE FUNCTION public.delete_chat_history(
  p_room_id UUID,
  p_revoke_for_both BOOLEAN DEFAULT false
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_is_member BOOLEAN;
  v_is_group BOOLEAN;
  v_room_type TEXT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM public.chat_participants
    WHERE "roomId" = p_room_id AND "userId" = v_uid
  ) INTO v_is_member;

  IF NOT v_is_member THEN
    RETURN false;
  END IF;

  SELECT COALESCE("isGroup", false), COALESCE(room_type, 'dm')
  INTO v_is_group, v_room_type
  FROM public.chat_rooms
  WHERE id = p_room_id;

  IF p_revoke_for_both AND NOT COALESCE(v_is_group, false) AND COALESCE(v_room_type, 'dm') = 'dm' THEN
    DELETE FROM public.chat_messages WHERE "roomId" = p_room_id;
    DELETE FROM public.chat_participants WHERE "roomId" = p_room_id;
    DELETE FROM public.chat_rooms WHERE id = p_room_id;
  ELSE
    DELETE FROM public.chat_participants
    WHERE "roomId" = p_room_id AND "userId" = v_uid;
  END IF;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_chat_history(UUID, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_chat_history(UUID, BOOLEAN) TO authenticated;
