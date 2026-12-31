-- Phase 1A & 2: Harden stage_rooms, add stage_participants, server-enforced moderation RPCs,
-- host handover, heartbeat reaper, and support for group_call & persistent community_voice rooms.

-- 1. Extend public.stage_rooms (additive, preserving existing camelCase columns)
ALTER TABLE public.stage_rooms
  ADD COLUMN IF NOT EXISTS kind TEXT NOT NULL DEFAULT 'stage'
    CHECK (kind IN ('stage', 'group_call', 'community_voice')),
  ADD COLUMN IF NOT EXISTS community_id UUID REFERENCES public.communities(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS chat_room_id UUID REFERENCES public.chat_rooms(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS topic TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS max_speakers INT NOT NULL DEFAULT 12,
  ADD COLUMN IF NOT EXISTS last_heartbeat_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS ended_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_stage_rooms_active_kind
  ON public.stage_rooms ("isActive", kind, "createdAt" DESC);

CREATE INDEX IF NOT EXISTS idx_stage_rooms_community
  ON public.stage_rooms (community_id, "isActive")
  WHERE community_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_stage_rooms_chat_room
  ON public.stage_rooms (chat_room_id, "isActive")
  WHERE chat_room_id IS NOT NULL;

DROP POLICY IF EXISTS "Host can delete own stage room" ON public.stage_rooms;
CREATE POLICY "Host can delete own stage room" ON public.stage_rooms
  FOR DELETE TO authenticated
  USING (NOT public.is_guest() AND auth.uid() = "hostId");

-- 2. Create public.stage_participants (authoritative speaker/mod/kick table)
CREATE TABLE IF NOT EXISTS public.stage_participants (
  stage_id UUID NOT NULL REFERENCES public.stage_rooms(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'listener'
    CHECK (role IN ('host', 'co_host', 'speaker', 'listener')),
  hand_raised BOOLEAN NOT NULL DEFAULT false,
  is_muted_by_mod BOOLEAN NOT NULL DEFAULT false,
  kicked_at TIMESTAMPTZ,
  joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  left_at TIMESTAMPTZ,
  PRIMARY KEY (stage_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_stage_participants_active
  ON public.stage_participants (stage_id, role)
  WHERE left_at IS NULL AND kicked_at IS NULL;

ALTER TABLE public.stage_participants ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated read stage participants" ON public.stage_participants;
CREATE POLICY "Authenticated read stage participants" ON public.stage_participants
  FOR SELECT TO authenticated
  USING (NOT public.is_guest());

-- Users may only toggle their own hand_raised flag; role elevation / mod-mute / kick
-- are exclusively mutated via SECURITY DEFINER RPCs below.
DROP POLICY IF EXISTS "Users update own hand_raised" ON public.stage_participants;
CREATE POLICY "Users update own hand_raised" ON public.stage_participants
  FOR UPDATE TO authenticated
  USING (
    NOT public.is_guest()
    AND auth.uid() = user_id
    AND kicked_at IS NULL
  )
  WITH CHECK (
    NOT public.is_guest()
    AND auth.uid() = user_id
    AND kicked_at IS NULL
    AND role = (
      SELECT sp.role FROM public.stage_participants sp
      WHERE sp.stage_id = stage_participants.stage_id AND sp.user_id = auth.uid()
    )
    AND is_muted_by_mod = (
      SELECT sp.is_muted_by_mod FROM public.stage_participants sp
      WHERE sp.stage_id = stage_participants.stage_id AND sp.user_id = auth.uid()
    )
  );

-- Enable realtime on stage_rooms and stage_participants
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'stage_rooms'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.stage_rooms;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'stage_participants'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.stage_participants;
  END IF;
END $$;

-- 3. Authorization helper: Host, Co-Host, or Community Owner/Admin/Moderator
CREATE OR REPLACE FUNCTION public.can_moderate_stage(p_stage_id UUID, p_user_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_room public.stage_rooms%ROWTYPE;
BEGIN
  IF p_stage_id IS NULL OR p_user_id IS NULL THEN
    RETURN false;
  END IF;

  SELECT * INTO v_room FROM public.stage_rooms WHERE id = p_stage_id;
  IF NOT FOUND THEN
    RETURN false;
  END IF;

  IF v_room."hostId" = p_user_id THEN
    RETURN true;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.stage_participants sp
    WHERE sp.stage_id = p_stage_id
      AND sp.user_id = p_user_id
      AND sp.role = 'co_host'
      AND sp.left_at IS NULL
      AND sp.kicked_at IS NULL
  ) THEN
    RETURN true;
  END IF;

  IF v_room.community_id IS NOT NULL THEN
    IF EXISTS (
      SELECT 1 FROM public.community_members cm
      WHERE cm.community_id = v_room.community_id
        AND cm.user_id = p_user_id
        AND cm.role IN ('owner', 'admin', 'moderator')
    ) THEN
      RETURN true;
    END IF;
  END IF;

  RETURN false;
END;
$$;

GRANT EXECUTE ON FUNCTION public.can_moderate_stage(UUID, UUID) TO authenticated;

-- 4. Join stage / group_call / community_voice participant RPC
CREATE OR REPLACE FUNCTION public.join_stage_participant(p_stage_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_room public.stage_rooms%ROWTYPE;
  v_existing public.stage_participants%ROWTYPE;
  v_role TEXT;
BEGIN
  IF v_uid IS NULL OR public.is_guest() OR p_stage_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'unauthorized');
  END IF;

  SELECT * INTO v_room FROM public.stage_rooms WHERE id = p_stage_id;
  IF NOT FOUND OR v_room."isActive" = false THEN
    RETURN jsonb_build_object('ok', false, 'error', 'stage_not_active');
  END IF;

  -- Gate community-scoped rooms to community members
  IF v_room.community_id IS NOT NULL AND v_room."hostId" <> v_uid THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.community_members cm
      WHERE cm.community_id = v_room.community_id AND cm.user_id = v_uid
    ) THEN
      RETURN jsonb_build_object('ok', false, 'error', 'not_community_member');
    END IF;
  END IF;

  -- Gate group_call rooms to chat participants
  IF v_room.chat_room_id IS NOT NULL THEN
    IF NOT public.is_chat_participant(v_room.chat_room_id) THEN
      RETURN jsonb_build_object('ok', false, 'error', 'not_chat_participant');
    END IF;
  END IF;

  SELECT * INTO v_existing
  FROM public.stage_participants
  WHERE stage_id = p_stage_id AND user_id = v_uid;

  IF FOUND AND v_existing.kicked_at IS NOT NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'kicked');
  END IF;

  v_role := CASE
    WHEN v_room."hostId" = v_uid THEN 'host'
    WHEN FOUND AND v_existing.role IN ('co_host', 'speaker') THEN v_existing.role
    WHEN v_room.kind IN ('group_call', 'community_voice') THEN 'speaker'
    ELSE 'listener'
  END;

  INSERT INTO public.stage_participants (stage_id, user_id, role, hand_raised, left_at, joined_at)
  VALUES (p_stage_id, v_uid, v_role, false, NULL, now())
  ON CONFLICT (stage_id, user_id) DO UPDATE
  SET role = EXCLUDED.role,
      left_at = NULL,
      joined_at = now();

  UPDATE public.stage_rooms SET last_heartbeat_at = now() WHERE id = p_stage_id;

  RETURN jsonb_build_object('ok', true, 'role', v_role);
END;
$$;

GRANT EXECUTE ON FUNCTION public.join_stage_participant(UUID) TO authenticated;

-- 5. Server-enforced moderation RPC: promote | demote | make_co_host | mute | kick
CREATE OR REPLACE FUNCTION public.moderate_stage_participant(
  p_stage_id UUID,
  p_target_user_id UUID,
  p_action TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_room public.stage_rooms%ROWTYPE;
  v_speaker_count INT;
BEGIN
  IF v_uid IS NULL OR public.is_guest() OR NOT public.can_moderate_stage(p_stage_id, v_uid) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'forbidden');
  END IF;

  SELECT * INTO v_room FROM public.stage_rooms WHERE id = p_stage_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_found');
  END IF;

  IF p_target_user_id = v_room."hostId" AND p_action IN ('demote', 'kick') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'cannot_moderate_host');
  END IF;

  IF p_action IN ('promote', 'make_co_host') THEN
    SELECT count(*) INTO v_speaker_count
    FROM public.stage_participants
    WHERE stage_id = p_stage_id
      AND role IN ('host', 'co_host', 'speaker')
      AND left_at IS NULL
      AND kicked_at IS NULL;
    IF v_speaker_count >= v_room.max_speakers THEN
      RETURN jsonb_build_object('ok', false, 'error', 'speaker_limit_reached');
    END IF;
    UPDATE public.stage_participants
    SET role = CASE WHEN p_action = 'make_co_host' THEN 'co_host' ELSE 'speaker' END,
        hand_raised = false,
        is_muted_by_mod = false
    WHERE stage_id = p_stage_id AND user_id = p_target_user_id AND kicked_at IS NULL;
  ELSIF p_action = 'demote' THEN
    UPDATE public.stage_participants
    SET role = 'listener', hand_raised = false
    WHERE stage_id = p_stage_id AND user_id = p_target_user_id;
  ELSIF p_action = 'mute' THEN
    UPDATE public.stage_participants
    SET is_muted_by_mod = true
    WHERE stage_id = p_stage_id AND user_id = p_target_user_id;
  ELSIF p_action = 'kick' THEN
    UPDATE public.stage_participants
    SET role = 'listener', hand_raised = false, kicked_at = now(), left_at = now()
    WHERE stage_id = p_stage_id AND user_id = p_target_user_id;
  ELSE
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_action');
  END IF;

  RETURN jsonb_build_object('ok', true, 'action', p_action);
END;
$$;

GRANT EXECUTE ON FUNCTION public.moderate_stage_participant(UUID, UUID, TEXT) TO authenticated;

-- 6. Heartbeat & stale non-persistent room reaper
CREATE OR REPLACE FUNCTION public.touch_stage_heartbeat(p_stage_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR public.is_guest() OR p_stage_id IS NULL THEN
    RETURN;
  END IF;

  UPDATE public.stage_rooms
  SET last_heartbeat_at = now()
  WHERE id = p_stage_id AND "isActive" = true;

  -- Reap stale non-persistent stages / group_calls with no heartbeat for > 2 minutes
  UPDATE public.stage_rooms
  SET "isActive" = false, ended_at = COALESCE(ended_at, now())
  WHERE kind IN ('stage', 'group_call')
    AND "isActive" = true
    AND last_heartbeat_at < now() - interval '2 minutes';
END;
$$;

GRANT EXECUTE ON FUNCTION public.touch_stage_heartbeat(UUID) TO authenticated;

-- 7. Leave or handover stage host cleanly
CREATE OR REPLACE FUNCTION public.leave_or_handover_stage(p_stage_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_room public.stage_rooms%ROWTYPE;
  v_next_host UUID;
BEGIN
  IF v_uid IS NULL OR p_stage_id IS NULL THEN
    RETURN jsonb_build_object('ok', false);
  END IF;

  UPDATE public.stage_participants
  SET left_at = now(), hand_raised = false
  WHERE stage_id = p_stage_id AND user_id = v_uid;

  SELECT * INTO v_room FROM public.stage_rooms WHERE id = p_stage_id;
  IF NOT FOUND OR v_room.kind = 'community_voice' THEN
    RETURN jsonb_build_object('ok', true, 'ended', false);
  END IF;

  IF v_room."hostId" = v_uid THEN
    SELECT user_id INTO v_next_host
    FROM public.stage_participants
    WHERE stage_id = p_stage_id
      AND user_id <> v_uid
      AND left_at IS NULL
      AND kicked_at IS NULL
      AND role IN ('co_host', 'speaker')
    ORDER BY CASE role WHEN 'co_host' THEN 0 ELSE 1 END, joined_at ASC
    LIMIT 1;

    IF v_next_host IS NOT NULL THEN
      UPDATE public.stage_rooms SET "hostId" = v_next_host WHERE id = p_stage_id;
      UPDATE public.stage_participants SET role = 'host'
      WHERE stage_id = p_stage_id AND user_id = v_next_host;
      RETURN jsonb_build_object('ok', true, 'ended', false, 'new_host_id', v_next_host);
    ELSE
      UPDATE public.stage_rooms
      SET "isActive" = false, ended_at = now()
      WHERE id = p_stage_id;
      RETURN jsonb_build_object('ok', true, 'ended', true);
    END IF;
  END IF;

  RETURN jsonb_build_object('ok', true, 'ended', false);
END;
$$;

GRANT EXECUTE ON FUNCTION public.leave_or_handover_stage(UUID) TO authenticated;
