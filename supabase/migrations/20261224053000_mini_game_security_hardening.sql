-- Mini-Game Security & Anti-Spam Hardening
-- 1. Allow recipients to delete abusive/unwanted anonymous inbox notes.
-- 2. Rate-limit anonymous inbox notes per recipient (max 10 per hour) without storing sender identity.
-- 3. Deduplicate active pending game invites per (room_id, sender_id, game_slug) to prevent invite/push spam.

GRANT DELETE ON TABLE public.anonymous_inbox_notes TO authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'anonymous_inbox_notes'
      AND policyname = 'Recipients delete their anonymous notes'
  ) THEN
    CREATE POLICY "Recipients delete their anonymous notes"
      ON public.anonymous_inbox_notes
      FOR DELETE TO authenticated
      USING (recipient_id = auth.uid() AND NOT public.is_guest());
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.send_anonymous_inbox_note(
  p_recipient_id UUID,
  p_body TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_sender_id UUID := auth.uid();
  v_body TEXT := btrim(COALESCE(p_body, ''));
  v_recent_count INTEGER;
  v_note_id UUID;
BEGIN
  IF v_sender_id IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Sign in to send an anonymous note';
  END IF;

  IF p_recipient_id IS NULL OR p_recipient_id = v_sender_id THEN
    RAISE EXCEPTION 'Choose another person';
  END IF;

  IF char_length(v_body) NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'Note must be between 1 and 500 characters';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.chat_participants sender
    JOIN public.chat_participants recipient
      ON recipient."roomId" = sender."roomId"
    JOIN public.chat_rooms room ON room.id = sender."roomId"
    WHERE sender."userId" = v_sender_id
      AND recipient."userId" = p_recipient_id
      AND COALESCE(room."isGroup", false) = false
      AND COALESCE(room.room_type, 'dm') = 'dm'
  ) THEN
    RAISE EXCEPTION 'Choose someone from your chats';
  END IF;

  -- Privacy-preserving rate limit (no sender_id stored): max 10 notes/hour per recipient
  SELECT COUNT(*) INTO v_recent_count
  FROM public.anonymous_inbox_notes
  WHERE recipient_id = p_recipient_id
    AND created_at > now() - INTERVAL '1 hour';

  IF v_recent_count >= 10 THEN
    RAISE EXCEPTION 'This inbox is receiving too many notes right now. Try again later.';
  END IF;

  INSERT INTO public.anonymous_inbox_notes (recipient_id, body)
  VALUES (p_recipient_id, v_body)
  RETURNING id INTO v_note_id;

  RETURN v_note_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_game_invite(
  p_room_id UUID,
  p_recipient_id UUID,
  p_game_slug TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_sender_id UUID := auth.uid();
  v_existing public.game_invites%ROWTYPE;
  v_invite public.game_invites%ROWTYPE;
  v_sender_name TEXT;
  v_game_title TEXT;
  v_route TEXT;
BEGIN
  IF v_sender_id IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Sign in to invite a friend';
  END IF;
  IF p_game_slug NOT IN ('tictactoe', 'truth-or-dare') THEN
    RAISE EXCEPTION 'Unsupported game';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM public.chat_participants sender
    JOIN public.chat_participants recipient
      ON recipient."roomId" = sender."roomId"
    JOIN public.chat_rooms room ON room.id = sender."roomId"
    WHERE sender."roomId" = p_room_id
      AND sender."userId" = v_sender_id
      AND recipient."userId" = p_recipient_id
      AND COALESCE(room."isGroup", false) = false
      AND COALESCE(room.room_type, 'dm') = 'dm'
  ) THEN
    RAISE EXCEPTION 'Choose a friend from your direct chats';
  END IF;

  -- Deduplicate active pending invite in the same room for the same game
  SELECT * INTO v_existing
  FROM public.game_invites
  WHERE room_id = p_room_id
    AND sender_id = v_sender_id
    AND game_slug = p_game_slug
    AND status = 'pending'
    AND expires_at > now()
  ORDER BY created_at DESC
  LIMIT 1;

  IF FOUND THEN
    RETURN jsonb_build_object(
      'invite_id', v_existing.id,
      'session_id', v_existing.session_id
    );
  END IF;

  INSERT INTO public.game_invites (
    room_id, sender_id, recipient_id, game_slug
  )
  VALUES (p_room_id, v_sender_id, p_recipient_id, p_game_slug)
  RETURNING * INTO v_invite;

  SELECT COALESCE(NULLIF(btrim(name), ''), NULLIF(username, ''), 'A friend')
    INTO v_sender_name
  FROM public.profiles
  WHERE id = v_sender_id;
  v_game_title := CASE p_game_slug
    WHEN 'tictactoe' THEN 'Tic-Tac-Toe'
    ELSE 'Truth or Dare'
  END;
  v_route := format(
    '/explore/games/%s?session=%s&role=O&peerUid=%s&inviteId=%s',
    p_game_slug, v_invite.session_id, v_sender_id, v_invite.id
  );

  INSERT INTO public.chat_messages (
    "roomId", "senderId", text, time, type,
    "linkTitle", "linkSubtitle", "linkTargetRoute", metadata
  )
  VALUES (
    p_room_id, v_sender_id,
    format('🎮 %s invited you to play %s.', v_sender_name, v_game_title),
    to_char(now() AT TIME ZONE 'UTC', 'HH24:MI'),
    'linkPreview',
    v_game_title || ' invite',
    'Invite expires in 24 hours',
    v_route,
    jsonb_build_object('game_invite_id', v_invite.id, 'is_silent', true)
  );

  RETURN jsonb_build_object(
    'invite_id', v_invite.id,
    'session_id', v_invite.session_id
  );
END;
$$;
