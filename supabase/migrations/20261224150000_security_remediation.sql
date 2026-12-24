-- Quest security remediation: ownership, reward integrity, and abuse resistance.
-- Existing rows are retained; existing event records without created_by become
-- service-managed and cannot be modified by ordinary authenticated clients.

-- 1. Bind event creation to the authenticated creator and remove broad client updates.
ALTER TABLE public.events
  ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS events_created_by_idx
  ON public.events (created_by);

DROP POLICY IF EXISTS "Authenticated users can update events" ON public.events;
DROP POLICY IF EXISTS "Authenticated users can create events" ON public.events;

CREATE POLICY "Members create events as themselves"
  ON public.events
  FOR INSERT TO authenticated
  WITH CHECK (NOT public.is_guest() AND created_by = auth.uid());

-- Server-owned event fields must not be accepted from client-supplied JSON.
CREATE OR REPLACE FUNCTION public.guard_event_insert_fields()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  NEW.created_by := auth.uid();
  NEW."attendeesCount" := 0;
  NEW."isRsvpd" := false;
  NEW."createdAt" := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_event_insert_fields ON public.events;
CREATE TRIGGER trg_guard_event_insert_fields
  BEFORE INSERT ON public.events
  FOR EACH ROW EXECUTE FUNCTION public.guard_event_insert_fields();

-- Intentionally no authenticated UPDATE policy on events.
-- Server-side service_role workflows remain able to manage imported/approved events.

-- 2. Keep shared event attendance counts server-maintained.
CREATE OR REPLACE FUNCTION public.refresh_event_attendee_count()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_old_event_id UUID;
  v_new_event_id UUID;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    v_old_event_id := OLD.event_id;
  END IF;
  IF TG_OP <> 'DELETE' THEN
    v_new_event_id := NEW.event_id;
  END IF;

  IF v_old_event_id IS NOT NULL THEN
    UPDATE public.events e
    SET "attendeesCount" = (
      SELECT COUNT(*)::INT
      FROM public.event_rsvps r
      WHERE r.event_id = v_old_event_id
        AND r.status = 'going'
    )
    WHERE e.id = v_old_event_id;
  END IF;

  IF v_new_event_id IS NOT NULL
     AND v_new_event_id IS DISTINCT FROM v_old_event_id THEN
    UPDATE public.events e
    SET "attendeesCount" = (
      SELECT COUNT(*)::INT
      FROM public.event_rsvps r
      WHERE r.event_id = v_new_event_id
        AND r.status = 'going'
    )
    WHERE e.id = v_new_event_id;
  ELSIF v_new_event_id IS NOT NULL AND TG_OP = 'UPDATE' THEN
    UPDATE public.events e
    SET "attendeesCount" = (
      SELECT COUNT(*)::INT
      FROM public.event_rsvps r
      WHERE r.event_id = v_new_event_id
        AND r.status = 'going'
    )
    WHERE e.id = v_new_event_id;
  END IF;

  RETURN NULL; -- AFTER trigger; the return value is ignored.
END;
$$;

DROP TRIGGER IF EXISTS trg_refresh_event_attendee_count ON public.event_rsvps;
CREATE TRIGGER trg_refresh_event_attendee_count
  AFTER INSERT OR UPDATE OF status OR DELETE ON public.event_rsvps
  FOR EACH ROW EXECUTE FUNCTION public.refresh_event_attendee_count();

-- RSVP records are private to their owner; public event totals remain on events.
DROP POLICY IF EXISTS "Public read RSVPs" ON public.event_rsvps;
DROP POLICY IF EXISTS "Members manage own RSVP" ON public.event_rsvps;

CREATE POLICY "Users read own RSVPs"
  ON public.event_rsvps
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id AND NOT public.is_guest());

CREATE POLICY "Users create own RSVPs"
  ON public.event_rsvps
  FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id AND NOT public.is_guest());

CREATE POLICY "Users update own RSVPs"
  ON public.event_rsvps
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id AND NOT public.is_guest())
  WITH CHECK (auth.uid() = user_id AND NOT public.is_guest());

CREATE POLICY "Users delete own RSVPs"
  ON public.event_rsvps
  FOR DELETE TO authenticated
  USING (auth.uid() = user_id AND NOT public.is_guest());

-- 3. Replace client-selectable XP amounts with verified, one-time participation rewards.
CREATE TABLE IF NOT EXISTS public.participation_xp_awards (
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  action TEXT NOT NULL CHECK (
    action IN ('community_join', 'event_rsvp', 'beacon_create', 'beacon_join')
  ),
  reference_id UUID NOT NULL,
  amount INT NOT NULL CHECK (amount > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, action, reference_id)
);

ALTER TABLE public.participation_xp_awards ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.participation_xp_awards FROM PUBLIC, anon, authenticated;

-- Backfill prior participation so leaving/rejoining cannot re-claim historical rewards.
INSERT INTO public.participation_xp_awards (user_id, action, reference_id, amount)
SELECT user_id, 'community_join', community_id, 25
FROM public.community_members
ON CONFLICT DO NOTHING;

INSERT INTO public.participation_xp_awards (user_id, action, reference_id, amount)
SELECT user_id, 'event_rsvp', event_id, 30
FROM public.event_rsvps
WHERE status = 'going'
ON CONFLICT DO NOTHING;

INSERT INTO public.participation_xp_awards (user_id, action, reference_id, amount)
SELECT creator_id, 'beacon_create', id, 50
FROM public.beacons
ON CONFLICT DO NOTHING;

INSERT INTO public.participation_xp_awards (user_id, action, reference_id, amount)
SELECT attendee_id, 'beacon_join', b.id, 25
FROM public.beacons b
CROSS JOIN LATERAL unnest(b.attendee_ids) AS attendee_id
ON CONFLICT DO NOTHING;

-- The previous award_xp RPC accepted arbitrary amounts from the caller's own
-- account. Retain it only for trusted service-role workflows.
REVOKE ALL ON FUNCTION public.award_xp(UUID, INT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.award_xp(UUID, INT, TEXT) TO service_role;

-- The legacy creator UPDATE policy on beacons remains useful for editing text,
-- but must not permit forging attendee membership or reward state.
CREATE OR REPLACE FUNCTION public.guard_beacon_security_fields()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF auth.role() = 'authenticated'
     AND current_setting('app.beacon_attendance_update', true) IS DISTINCT FROM '1'
     AND (
    NEW.creator_id IS DISTINCT FROM OLD.creator_id OR
    NEW.attendee_ids IS DISTINCT FROM OLD.attendee_ids OR
    NEW.attendee_avatars IS DISTINCT FROM OLD.attendee_avatars OR
    NEW.xp_reward IS DISTINCT FROM OLD.xp_reward OR
    NEW.created_at IS DISTINCT FROM OLD.created_at
  ) THEN
    RAISE EXCEPTION 'Beacon ownership, attendance, and reward fields are server-managed';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_beacon_security_fields ON public.beacons;
CREATE TRIGGER trg_guard_beacon_security_fields
  BEFORE UPDATE ON public.beacons
  FOR EACH ROW EXECUTE FUNCTION public.guard_beacon_security_fields();

-- Preserve the atomic join path while allowing only this RPC to mutate attendee arrays.
CREATE OR REPLACE FUNCTION public.join_beacon(
  p_beacon_id UUID,
  p_user_avatar TEXT DEFAULT ''
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Authentication required to join beacon';
  END IF;

  PERFORM set_config('app.beacon_attendance_update', '1', true);
  UPDATE public.beacons
  SET
    attendee_ids = CASE
      WHEN v_uid = ANY(attendee_ids) THEN attendee_ids
      ELSE array_append(attendee_ids, v_uid)
    END,
    attendee_avatars = CASE
      WHEN v_uid = ANY(attendee_ids) THEN attendee_avatars
      ELSE array_append(attendee_avatars, COALESCE(p_user_avatar, ''))
    END
  WHERE id = p_beacon_id
    AND expires_at > now();
END;
$$;

REVOKE ALL ON FUNCTION public.join_beacon(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.join_beacon(UUID, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.award_participation_xp(
  p_reference_id UUID,
  p_action TEXT
)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_amount INT;
  v_awarded INT;
  v_current_xp INT;
  v_current_level INT;
  v_needed_xp INT;
BEGIN
  IF v_uid IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Authenticated membership required';
  END IF;

  CASE p_action
    WHEN 'community_join' THEN
      v_amount := 25;
      IF NOT EXISTS (
        SELECT 1 FROM public.community_members
        WHERE community_id = p_reference_id AND user_id = v_uid
      ) THEN
        RAISE EXCEPTION 'Community membership not found';
      END IF;
    WHEN 'event_rsvp' THEN
      v_amount := 30;
      IF NOT EXISTS (
        SELECT 1 FROM public.event_rsvps
        WHERE event_id = p_reference_id AND user_id = v_uid AND status = 'going'
      ) THEN
        RAISE EXCEPTION 'Active event RSVP not found';
      END IF;
    WHEN 'beacon_create' THEN
      v_amount := 50;
      IF NOT EXISTS (
        SELECT 1 FROM public.beacons
        WHERE id = p_reference_id AND creator_id = v_uid
      ) THEN
        RAISE EXCEPTION 'Beacon creator not found';
      END IF;
    WHEN 'beacon_join' THEN
      v_amount := 25;
      IF NOT EXISTS (
        SELECT 1 FROM public.beacons
        WHERE id = p_reference_id AND v_uid = ANY(attendee_ids)
          AND expires_at > now()
      ) THEN
        RAISE EXCEPTION 'Active beacon participation not found';
      END IF;
    ELSE
      RAISE EXCEPTION 'Unsupported participation reward';
  END CASE;

  INSERT INTO public.participation_xp_awards (user_id, action, reference_id, amount)
  VALUES (v_uid, p_action, p_reference_id, v_amount)
  ON CONFLICT DO NOTHING;

  IF NOT FOUND THEN
    RETURN 0;
  END IF;

  SELECT COALESCE("currentXp", 0), COALESCE("level", 1)
    INTO v_current_xp, v_current_level
  FROM public.profiles
  WHERE id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Profile not found';
  END IF;

  v_current_xp := v_current_xp + v_amount;
  LOOP
    v_needed_xp := (100 * power(1.25, v_current_level - 1))::INT;
    EXIT WHEN v_current_xp < v_needed_xp;
    v_current_xp := v_current_xp - v_needed_xp;
    v_current_level := v_current_level + 1;
  END LOOP;
  v_needed_xp := (100 * power(1.25, v_current_level - 1))::INT;

  -- Coordinate with protect_profile_columns(), which permits this scoped
  -- transaction-local flag for trusted server-side reward mutations.
  PERFORM set_config('app.xp_update', '1', true);
  UPDATE public.profiles
  SET "currentXp" = v_current_xp,
      "level" = v_current_level,
      "xpToNextLevel" = v_needed_xp
  WHERE id = v_uid;

  RETURN v_amount;
END;
$$;

REVOKE ALL ON FUNCTION public.award_participation_xp(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.award_participation_xp(UUID, TEXT) TO authenticated;

-- 4. Serialize per-recipient anonymous inbox rate checks to prevent concurrent bypass.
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

  -- A row lock on the recipient profile serializes all senders targeting this inbox.
  PERFORM 1 FROM public.profiles WHERE id = p_recipient_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Recipient not found';
  END IF;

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

REVOKE ALL ON FUNCTION public.send_anonymous_inbox_note(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_anonymous_inbox_note(UUID, TEXT) TO authenticated;
