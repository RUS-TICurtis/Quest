-- Phase 1A: Call reliability, staleness TTL, atomic multi-device accept, heartbeat, and cancel push trigger

-- 1. Add liveness heartbeat column to call_sessions
ALTER TABLE public.call_sessions
  ADD COLUMN IF NOT EXISTS last_heartbeat_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_call_sessions_active_status_heartbeat
  ON public.call_sessions (status, created_at DESC)
  WHERE status IN ('ringing', 'accepted');

-- 2. Replace busy-check RPC with staleness TTL + automatic sweep of abandoned sessions
CREATE OR REPLACE FUNCTION public.is_user_busy_in_call(p_user_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR public.is_guest() OR p_user_id IS NULL THEN
    RETURN false;
  END IF;

  -- Reap stale ringing sessions older than 75 seconds so crashed callers never lock users
  UPDATE public.call_sessions
  SET
    status = 'missed',
    discard_reason = COALESCE(discard_reason, 'missed'),
    ended_at = COALESCE(ended_at, now())
  WHERE (caller_id = p_user_id OR callee_id = p_user_id)
    AND status = 'ringing'
    AND created_at < now() - interval '75 seconds';

  -- Reap stale accepted sessions with no heartbeat for over 2 minutes
  UPDATE public.call_sessions
  SET
    status = 'ended',
    discard_reason = COALESCE(discard_reason, 'disconnect'),
    ended_at = COALESCE(ended_at, now())
  WHERE (caller_id = p_user_id OR callee_id = p_user_id)
    AND status = 'accepted'
    AND COALESCE(last_heartbeat_at, answered_at, created_at) < now() - interval '2 minutes';

  RETURN EXISTS (
    SELECT 1
    FROM public.call_sessions cs
    WHERE (cs.caller_id = p_user_id OR cs.callee_id = p_user_id)
      AND (
        (cs.status = 'ringing' AND cs.created_at >= now() - interval '75 seconds')
        OR (
          cs.status = 'accepted'
          AND COALESCE(cs.last_heartbeat_at, cs.answered_at, cs.created_at) >= now() - interval '2 minutes'
        )
      )
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.is_user_busy_in_call(UUID) TO authenticated;

-- 3. Atomic CAS accept RPC to prevent multi-device g_b overwrite races
CREATE OR REPLACE FUNCTION public.accept_call_atomic(
  p_call_id UUID,
  p_g_b TEXT DEFAULT NULL,
  p_protocol JSONB DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_row public.call_sessions%ROWTYPE;
BEGIN
  IF v_uid IS NULL OR public.is_guest() OR p_call_id IS NULL THEN
    RETURN jsonb_build_object('outcome', 'unauthorized');
  END IF;

  UPDATE public.call_sessions
  SET
    status = 'accepted',
    answered_at = now(),
    last_heartbeat_at = now(),
    g_b = COALESCE(p_g_b, g_b),
    protocol = COALESCE(p_protocol, protocol)
  WHERE id = p_call_id
    AND callee_id = v_uid
    AND status = 'ringing'
  RETURNING * INTO v_row;

  IF FOUND THEN
    RETURN jsonb_build_object(
      'outcome', 'accepted',
      'session', to_jsonb(v_row)
    );
  END IF;

  SELECT *
  INTO v_row
  FROM public.call_sessions
  WHERE id = p_call_id
    AND (callee_id = v_uid OR caller_id = v_uid);

  IF NOT FOUND THEN
    RETURN jsonb_build_object('outcome', 'not_found');
  END IF;

  IF v_row.status = 'accepted' THEN
    RETURN jsonb_build_object(
      'outcome', 'already_answered',
      'session', to_jsonb(v_row)
    );
  END IF;

  RETURN jsonb_build_object(
    'outcome', 'already_ended',
    'session', to_jsonb(v_row)
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.accept_call_atomic(UUID, TEXT, JSONB) TO authenticated;

-- 4. Active call liveness heartbeat RPC
CREATE OR REPLACE FUNCTION public.touch_call_heartbeat(p_call_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL OR public.is_guest() OR p_call_id IS NULL THEN
    RETURN;
  END IF;

  UPDATE public.call_sessions
  SET last_heartbeat_at = now()
  WHERE id = p_call_id
    AND status = 'accepted'
    AND (caller_id = v_uid OR callee_id = v_uid);
END;
$$;

GRANT EXECUTE ON FUNCTION public.touch_call_heartbeat(UUID) TO authenticated;

-- 5. Fire push webhook when a ringing call is answered, declined, missed, or ended
--    so background notifications and secondary ringing devices dismiss immediately.
DROP TRIGGER IF EXISTS trg_push_call_session_updates ON public.call_sessions;
CREATE TRIGGER trg_push_call_session_updates
  AFTER UPDATE OF status ON public.call_sessions
  FOR EACH ROW
  WHEN (OLD.status = 'ringing' AND NEW.status IS DISTINCT FROM OLD.status)
  EXECUTE FUNCTION public.dispatch_push_webhook();
