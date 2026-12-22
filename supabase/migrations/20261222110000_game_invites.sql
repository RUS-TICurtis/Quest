CREATE TABLE public.game_invites (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id UUID NOT NULL REFERENCES public.chat_rooms(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  recipient_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  game_slug TEXT NOT NULL CHECK (game_slug IN ('tictactoe', 'truth-or-dare')),
  session_id UUID NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  status TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'declined', 'completed', 'expired')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT now() + INTERVAL '24 hours',
  accepted_at TIMESTAMPTZ,
  completed_at TIMESTAMPTZ,
  CHECK (sender_id <> recipient_id)
);

CREATE INDEX game_invites_recipient_status_idx
  ON public.game_invites (recipient_id, status, expires_at);

ALTER TABLE public.game_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_invites REPLICA IDENTITY FULL;
REVOKE ALL ON TABLE public.game_invites FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.game_invites TO authenticated;

CREATE POLICY "Participants read game invites"
  ON public.game_invites
  FOR SELECT TO authenticated
  USING (auth.uid() IN (sender_id, recipient_id) AND NOT public.is_guest());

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

CREATE OR REPLACE FUNCTION public.respond_game_invite(
  p_invite_id UUID,
  p_response TEXT
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_invite public.game_invites%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Sign in to respond to an invite';
  END IF;
  IF p_response NOT IN ('accepted', 'declined') THEN
    RAISE EXCEPTION 'Invalid invite response';
  END IF;

  SELECT * INTO v_invite
  FROM public.game_invites
  WHERE id = p_invite_id AND recipient_id = auth.uid()
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invite not found';
  END IF;
  IF v_invite.status <> 'pending' THEN
    RETURN v_invite.status;
  END IF;
  IF v_invite.expires_at <= now() THEN
    UPDATE public.game_invites SET status = 'expired' WHERE id = p_invite_id;
    RETURN 'expired';
  END IF;

  UPDATE public.game_invites
  SET status = p_response,
      accepted_at = CASE WHEN p_response = 'accepted' THEN now() ELSE NULL END
  WHERE id = p_invite_id;
  RETURN p_response;
END;
$$;

CREATE OR REPLACE FUNCTION public.expire_game_invite(p_invite_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_status TEXT;
BEGIN
  UPDATE public.game_invites
  SET status = 'expired'
  WHERE id = p_invite_id
    AND auth.uid() IN (sender_id, recipient_id)
    AND status = 'pending'
    AND expires_at <= now()
  RETURNING status INTO v_status;

  IF v_status IS NOT NULL THEN
    RETURN v_status;
  END IF;
  SELECT status INTO v_status
  FROM public.game_invites
  WHERE id = p_invite_id AND auth.uid() IN (sender_id, recipient_id);
  IF v_status IS NULL THEN
    RAISE EXCEPTION 'Invite not found';
  END IF;
  RETURN v_status;
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_game_invite(p_invite_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  UPDATE public.game_invites
  SET status = 'completed', completed_at = now()
  WHERE id = p_invite_id
    AND auth.uid() IN (sender_id, recipient_id)
    AND status = 'accepted';
  RETURN FOUND;
END;
$$;

REVOKE ALL ON FUNCTION public.create_game_invite(UUID, UUID, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.respond_game_invite(UUID, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.expire_game_invite(UUID)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.complete_game_invite(UUID)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_game_invite(UUID, UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.respond_game_invite(UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.expire_game_invite(UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_game_invite(UUID)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.notify_game_invite_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_target UUID;
  v_title TEXT;
  v_body TEXT;
  v_route TEXT;
  v_game_title TEXT;
  v_actor_name TEXT;
BEGIN
  v_game_title := CASE NEW.game_slug
    WHEN 'tictactoe' THEN 'Tic-Tac-Toe'
    ELSE 'Truth or Dare'
  END;

  IF TG_OP = 'INSERT' THEN
    v_target := NEW.recipient_id;
    v_title := 'Game invite';
    SELECT COALESCE(NULLIF(btrim(name), ''), NULLIF(username, ''), 'A friend')
      INTO v_actor_name
    FROM public.profiles WHERE id = NEW.sender_id;
    v_body := format('%s invited you to play %s', v_actor_name, v_game_title);
    v_route := format('/connect/%s', NEW.room_id);
  ELSIF NEW.status IS DISTINCT FROM OLD.status
      AND NEW.status IN ('accepted', 'declined') THEN
    v_target := NEW.sender_id;
    v_title := CASE NEW.status
      WHEN 'accepted' THEN 'Invite accepted'
      ELSE 'Invite declined'
    END;
    SELECT COALESCE(NULLIF(btrim(name), ''), NULLIF(username, ''), 'Your friend')
      INTO v_actor_name
    FROM public.profiles WHERE id = NEW.recipient_id;
    v_body := CASE NEW.status
      WHEN 'accepted' THEN format('%s is ready to play %s', v_actor_name, v_game_title)
      ELSE format('%s declined your game invite', v_actor_name)
    END;
    v_route := CASE NEW.status
      WHEN 'accepted' THEN format(
        '/explore/games/%s?session=%s&role=X&peerUid=%s&inviteId=%s',
        NEW.game_slug, NEW.session_id, NEW.recipient_id, NEW.id
      )
      ELSE format('/connect/%s', NEW.room_id)
    END;
  ELSE
    RETURN NEW;
  END IF;

  INSERT INTO public.notifications (user_id, type, title, body, data)
  VALUES (
    v_target,
    'game_invite',
    v_title,
    v_body,
    jsonb_build_object(
      'route', v_route,
      'invite_id', NEW.id,
      'game_slug', NEW.game_slug,
      'session_id', NEW.session_id
    )
  );
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_game_invite_change ON public.game_invites;
CREATE TRIGGER trg_notify_game_invite_change
  AFTER INSERT OR UPDATE OF status ON public.game_invites
  FOR EACH ROW EXECUTE FUNCTION public.notify_game_invite_change();

DROP TRIGGER IF EXISTS trg_push_game_invites ON public.game_invites;
CREATE TRIGGER trg_push_game_invites
  AFTER INSERT OR UPDATE OF status ON public.game_invites
  FOR EACH ROW EXECUTE FUNCTION public.dispatch_push_webhook();

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'game_invites'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.game_invites;
  END IF;
END $$;
