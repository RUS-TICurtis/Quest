-- Chat-anchored Game Session sub-rooms (DMs + Group Chats)
-- Stores joined players, spectators, live status, notification preferences,
-- and an optional persistent LiveKit room call (active_call_id) under room_id.

CREATE TABLE IF NOT EXISTS public.game_sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id UUID NOT NULL REFERENCES public.chat_rooms(id) ON DELETE CASCADE,
  game_slug TEXT NOT NULL CHECK (game_slug IN (
    'tictactoe',
    'truth-or-dare',
    'connect-four',
    'rps',
    'word-duel',
    'quick-draw',
    'would-you-rather',
    'mini-crossword'
  )),
  mode TEXT NOT NULL DEFAULT 'duel' CHECK (mode IN ('duel', 'party')),
  max_players INTEGER NOT NULL DEFAULT 2 CHECK (max_players >= 2),
  status TEXT NOT NULL DEFAULT 'waiting'
    CHECK (status IN ('waiting', 'active', 'finished', 'expired')),
  host_user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  active_call_id TEXT,
  state_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  result_summary TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT now() + INTERVAL '24 hours',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.game_session_participants (
  session_id UUID NOT NULL REFERENCES public.game_sessions(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'player' CHECK (role IN ('player', 'spectator')),
  seat TEXT,
  in_call BOOLEAN NOT NULL DEFAULT false,
  muted_notifications BOOLEAN NOT NULL DEFAULT false,
  joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (session_id, user_id)
);

CREATE INDEX IF NOT EXISTS game_sessions_room_status_idx
  ON public.game_sessions (room_id, status, updated_at DESC);

CREATE INDEX IF NOT EXISTS game_session_participants_user_idx
  ON public.game_session_participants (user_id, session_id);

ALTER TABLE public.game_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_sessions REPLICA IDENTITY FULL;
ALTER TABLE public.game_session_participants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_session_participants REPLICA IDENTITY FULL;

REVOKE ALL ON TABLE public.game_sessions FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.game_sessions TO authenticated;

REVOKE ALL ON TABLE public.game_session_participants FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.game_session_participants TO authenticated;

CREATE POLICY "Chat members read game sessions"
  ON public.game_sessions
  FOR SELECT TO authenticated
  USING (
    NOT public.is_guest()
    AND EXISTS (
      SELECT 1
      FROM public.chat_participants cp
      WHERE cp."roomId" = game_sessions.room_id
        AND cp."userId" = auth.uid()
    )
  );

CREATE POLICY "Chat members read game session participants"
  ON public.game_session_participants
  FOR SELECT TO authenticated
  USING (
    NOT public.is_guest()
    AND EXISTS (
      SELECT 1
      FROM public.game_sessions gs
      JOIN public.chat_participants cp ON cp."roomId" = gs.room_id
      WHERE gs.id = game_session_participants.session_id
        AND cp."userId" = auth.uid()
    )
  );

CREATE OR REPLACE FUNCTION public.create_game_session(
  p_room_id UUID,
  p_game_slug TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_mode TEXT;
  v_max_players INTEGER;
  v_title TEXT;
  v_sender_name TEXT;
  v_session public.game_sessions%ROWTYPE;
BEGIN
  IF v_user_id IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Sign in to start a game';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.chat_participants cp
    WHERE cp."roomId" = p_room_id AND cp."userId" = v_user_id
  ) THEN
    RAISE EXCEPTION 'You are not a member of this chat';
  END IF;

  v_mode := CASE p_game_slug
    WHEN 'truth-or-dare' THEN 'party'
    WHEN 'quick-draw' THEN 'party'
    WHEN 'would-you-rather' THEN 'party'
    WHEN 'mini-crossword' THEN 'party'
    ELSE 'duel'
  END;

  v_max_players := CASE WHEN v_mode = 'party' THEN 12 ELSE 2 END;

  v_title := CASE p_game_slug
    WHEN 'tictactoe' THEN 'Tic-Tac-Toe'
    WHEN 'truth-or-dare' THEN 'Truth or Dare'
    WHEN 'connect-four' THEN 'Connect 4'
    WHEN 'rps' THEN 'Rock Paper Scissors'
    WHEN 'word-duel' THEN 'Word Duel'
    WHEN 'quick-draw' THEN 'Quick Draw'
    WHEN 'would-you-rather' THEN 'Would You Rather'
    WHEN 'mini-crossword' THEN 'Mini Crossword'
    ELSE 'Mini-game'
  END;

  INSERT INTO public.game_sessions (
    room_id, game_slug, mode, max_players, status, host_user_id
  )
  VALUES (p_room_id, p_game_slug, v_mode, v_max_players, 'waiting', v_user_id)
  RETURNING * INTO v_session;

  INSERT INTO public.game_session_participants (session_id, user_id, role, seat)
  VALUES (v_session.id, v_user_id, 'player', CASE WHEN v_mode = 'duel' THEN 'X' ELSE 'host' END);

  SELECT COALESCE(NULLIF(btrim(name), ''), NULLIF(username, ''), 'Someone')
    INTO v_sender_name
  FROM public.profiles
  WHERE id = v_user_id;

  INSERT INTO public.chat_messages (
    "roomId", "senderId", text, time, type,
    "linkTitle", "linkSubtitle", "linkTargetRoute", metadata
  )
  VALUES (
    p_room_id,
    v_user_id,
    format('🎮 %s started %s', v_sender_name, v_title),
    to_char(now() AT TIME ZONE 'UTC', 'HH24:MI'),
    'linkPreview',
    v_title,
    'Tap to join game room',
    format('/explore/games/%s?session=%s', p_game_slug, v_session.id),
    jsonb_build_object('game_session_id', v_session.id)
  );

  RETURN jsonb_build_object(
    'session_id', v_session.id,
    'room_id', v_session.room_id,
    'game_slug', v_session.game_slug,
    'mode', v_session.mode,
    'status', v_session.status
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.join_game_session(
  p_session_id UUID,
  p_prefer_spectator BOOLEAN DEFAULT false
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_session public.game_sessions%ROWTYPE;
  v_player_count INTEGER;
  v_role TEXT;
  v_seat TEXT;
BEGIN
  IF v_user_id IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Sign in to join a game';
  END IF;

  SELECT * INTO v_session FROM public.game_sessions WHERE id = p_session_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Game session not found';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.chat_participants cp
    WHERE cp."roomId" = v_session.room_id AND cp."userId" = v_user_id
  ) THEN
    RAISE EXCEPTION 'Not a member of this chat';
  END IF;

  SELECT COUNT(*) INTO v_player_count
  FROM public.game_session_participants
  WHERE session_id = p_session_id AND role = 'player' AND user_id <> v_user_id;

  IF p_prefer_spectator OR v_player_count >= v_session.max_players THEN
    v_role := 'spectator';
    v_seat := NULL;
  ELSE
    v_role := 'player';
    v_seat := CASE
      WHEN v_session.mode = 'duel' AND v_player_count = 0 THEN 'X'
      WHEN v_session.mode = 'duel' THEN 'O'
      ELSE format('seat_%s', v_player_count + 1)
    END;
  END IF;

  INSERT INTO public.game_session_participants (session_id, user_id, role, seat)
  VALUES (p_session_id, v_user_id, v_role, v_seat)
  ON CONFLICT (session_id, user_id) DO UPDATE
    SET role = EXCLUDED.role, seat = COALESCE(game_session_participants.seat, EXCLUDED.seat);

  IF v_role = 'player' AND v_session.status = 'waiting' AND (v_player_count + 1) >= 2 THEN
    UPDATE public.game_sessions
    SET status = 'active', updated_at = now()
    WHERE id = p_session_id;
  END IF;

  RETURN jsonb_build_object(
    'session_id', p_session_id,
    'role', v_role,
    'seat', v_seat
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.set_game_call_presence(
  p_session_id UUID,
  p_call_id TEXT,
  p_in_call BOOLEAN
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_remaining INTEGER;
BEGIN
  IF v_user_id IS NULL OR public.is_guest() THEN RETURN; END IF;

  UPDATE public.game_session_participants
  SET in_call = p_in_call
  WHERE session_id = p_session_id AND user_id = v_user_id;

  IF p_in_call AND p_call_id IS NOT NULL AND btrim(p_call_id) <> '' THEN
    UPDATE public.game_sessions
    SET active_call_id = COALESCE(active_call_id, p_call_id), updated_at = now()
    WHERE id = p_session_id;
  ELSIF NOT p_in_call THEN
    SELECT COUNT(*) INTO v_remaining
    FROM public.game_session_participants
    WHERE session_id = p_session_id AND in_call = true;

    IF v_remaining = 0 THEN
      UPDATE public.game_sessions
      SET active_call_id = NULL, updated_at = now()
      WHERE id = p_session_id;
    END IF;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.finish_game_session(
  p_session_id UUID,
  p_result_summary TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_user_id UUID := auth.uid();
BEGIN
  IF v_user_id IS NULL OR public.is_guest() THEN RETURN; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.game_session_participants
    WHERE session_id = p_session_id AND user_id = v_user_id AND role = 'player'
  ) THEN
    RETURN;
  END IF;

  UPDATE public.game_sessions
  SET status = 'finished',
      active_call_id = NULL,
      result_summary = COALESCE(NULLIF(btrim(p_result_summary), ''), result_summary),
      updated_at = now()
  WHERE id = p_session_id;

  UPDATE public.game_session_participants
  SET in_call = false
  WHERE session_id = p_session_id;
END;
$$;

GRANT EXECUTE ON FUNCTION public.create_game_session(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.join_game_session(UUID, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_game_call_presence(UUID, TEXT, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.finish_game_session(UUID, TEXT) TO authenticated;
