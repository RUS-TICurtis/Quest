-- ============================================================================
-- Telegram-Style Call Enhancements Schema (2026-12-12)
-- Extends public.call_sessions with received ACK, discard reasons, duration,
-- post-call rating/debug flags, and 2048-bit DH key exchange fields; adds
-- public.call_signals, public.call_ratings, public.call_debug_logs, and
-- is_user_busy_in_call RPC.
-- ============================================================================

-- 1. Extend public.call_sessions (idempotent)
ALTER TABLE public.call_sessions
  ADD COLUMN IF NOT EXISTS received_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS discard_reason TEXT,
  ADD COLUMN IF NOT EXISTS duration_seconds INT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS need_rating BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS need_debug BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS g_a_hash TEXT,
  ADD COLUMN IF NOT EXISTS g_a TEXT,
  ADD COLUMN IF NOT EXISTS g_b TEXT,
  ADD COLUMN IF NOT EXISTS key_fingerprint TEXT,
  ADD COLUMN IF NOT EXISTS protocol JSONB;

ALTER TABLE public.call_sessions
  DROP CONSTRAINT IF EXISTS call_sessions_discard_reason_check;
ALTER TABLE public.call_sessions
  ADD CONSTRAINT call_sessions_discard_reason_check
  CHECK (
    discard_reason IS NULL
    OR discard_reason IN ('busy', 'missed', 'hangup', 'disconnect')
  );

ALTER TABLE public.call_sessions
  DROP CONSTRAINT IF EXISTS call_sessions_duration_seconds_check;
ALTER TABLE public.call_sessions
  ADD CONSTRAINT call_sessions_duration_seconds_check
  CHECK (duration_seconds >= 0);

ALTER TABLE public.call_sessions REPLICA IDENTITY FULL;

-- 2. Custom Call Signaling Data (call_signals)
CREATE TABLE IF NOT EXISTS public.call_signals (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  call_id UUID NOT NULL REFERENCES public.call_sessions(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  payload TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_call_signals_call_created
  ON public.call_signals (call_id, created_at ASC);

ALTER TABLE public.call_signals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.call_signals REPLICA IDENTITY FULL;

DROP POLICY IF EXISTS "Participants read call signals" ON public.call_signals;
CREATE POLICY "Participants read call signals" ON public.call_signals
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.call_sessions cs
      WHERE cs.id = call_signals.call_id
        AND (cs.caller_id = auth.uid() OR cs.callee_id = auth.uid())
    )
  );

DROP POLICY IF EXISTS "Participants insert call signals" ON public.call_signals;
CREATE POLICY "Participants insert call signals" ON public.call_signals
  FOR INSERT TO authenticated
  WITH CHECK (
    NOT public.is_guest()
    AND auth.uid() = sender_id
    AND EXISTS (
      SELECT 1
      FROM public.call_sessions cs
      WHERE cs.id = call_signals.call_id
        AND (cs.caller_id = auth.uid() OR cs.callee_id = auth.uid())
    )
  );

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'call_signals'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.call_signals;
  END IF;
END $$;

-- 3. Post-Call Quality Ratings (call_ratings)
CREATE TABLE IF NOT EXISTS public.call_ratings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  call_id UUID NOT NULL REFERENCES public.call_sessions(id) ON DELETE CASCADE,
  rater_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  rating INT NOT NULL CHECK (rating BETWEEN 1 AND 5),
  problem_tags TEXT[] NOT NULL DEFAULT '{}',
  comment TEXT,
  user_initiative BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (call_id, rater_id)
);

CREATE INDEX IF NOT EXISTS idx_call_ratings_call_id
  ON public.call_ratings (call_id);

ALTER TABLE public.call_ratings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Raters read own call ratings" ON public.call_ratings;
CREATE POLICY "Raters read own call ratings" ON public.call_ratings
  FOR SELECT TO authenticated
  USING (
    auth.uid() = rater_id
    AND EXISTS (
      SELECT 1
      FROM public.call_sessions cs
      WHERE cs.id = call_ratings.call_id
        AND (cs.caller_id = auth.uid() OR cs.callee_id = auth.uid())
    )
  );

DROP POLICY IF EXISTS "Participants insert own call ratings" ON public.call_ratings;
CREATE POLICY "Participants insert own call ratings" ON public.call_ratings
  FOR INSERT TO authenticated
  WITH CHECK (
    NOT public.is_guest()
    AND auth.uid() = rater_id
    AND EXISTS (
      SELECT 1
      FROM public.call_sessions cs
      WHERE cs.id = call_ratings.call_id
        AND (cs.caller_id = auth.uid() OR cs.callee_id = auth.uid())
    )
  );

DROP POLICY IF EXISTS "Participants update own call ratings" ON public.call_ratings;
CREATE POLICY "Participants update own call ratings" ON public.call_ratings
  FOR UPDATE TO authenticated
  USING (
    NOT public.is_guest()
    AND auth.uid() = rater_id
    AND EXISTS (
      SELECT 1
      FROM public.call_sessions cs
      WHERE cs.id = call_ratings.call_id
        AND (cs.caller_id = auth.uid() OR cs.callee_id = auth.uid())
    )
  )
  WITH CHECK (
    NOT public.is_guest()
    AND auth.uid() = rater_id
    AND EXISTS (
      SELECT 1
      FROM public.call_sessions cs
      WHERE cs.id = call_ratings.call_id
        AND (cs.caller_id = auth.uid() OR cs.callee_id = auth.uid())
    )
  );

-- 4. Redacted Call Debug Logs (call_debug_logs)
CREATE TABLE IF NOT EXISTS public.call_debug_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  call_id UUID NOT NULL REFERENCES public.call_sessions(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  debug_data JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (call_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_call_debug_logs_call_id
  ON public.call_debug_logs (call_id);

ALTER TABLE public.call_debug_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users read own call debug logs" ON public.call_debug_logs;
CREATE POLICY "Users read own call debug logs" ON public.call_debug_logs
  FOR SELECT TO authenticated
  USING (
    auth.uid() = user_id
    AND EXISTS (
      SELECT 1
      FROM public.call_sessions cs
      WHERE cs.id = call_debug_logs.call_id
        AND (cs.caller_id = auth.uid() OR cs.callee_id = auth.uid())
    )
  );

DROP POLICY IF EXISTS "Participants insert own call debug logs" ON public.call_debug_logs;
CREATE POLICY "Participants insert own call debug logs" ON public.call_debug_logs
  FOR INSERT TO authenticated
  WITH CHECK (
    NOT public.is_guest()
    AND auth.uid() = user_id
    AND EXISTS (
      SELECT 1
      FROM public.call_sessions cs
      WHERE cs.id = call_debug_logs.call_id
        AND (cs.caller_id = auth.uid() OR cs.callee_id = auth.uid())
    )
  );

DROP POLICY IF EXISTS "Participants update own call debug logs" ON public.call_debug_logs;
CREATE POLICY "Participants update own call debug logs" ON public.call_debug_logs
  FOR UPDATE TO authenticated
  USING (
    NOT public.is_guest()
    AND auth.uid() = user_id
    AND EXISTS (
      SELECT 1
      FROM public.call_sessions cs
      WHERE cs.id = call_debug_logs.call_id
        AND (cs.caller_id = auth.uid() OR cs.callee_id = auth.uid())
    )
  )
  WITH CHECK (
    NOT public.is_guest()
    AND auth.uid() = user_id
    AND EXISTS (
      SELECT 1
      FROM public.call_sessions cs
      WHERE cs.id = call_debug_logs.call_id
        AND (cs.caller_id = auth.uid() OR cs.callee_id = auth.uid())
    )
  );

-- 5. Busy-check RPC across RLS boundary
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

  RETURN EXISTS (
    SELECT 1
    FROM public.call_sessions cs
    WHERE (cs.caller_id = p_user_id OR cs.callee_id = p_user_id)
      AND cs.status IN ('ringing', 'accepted')
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.is_user_busy_in_call(UUID) TO authenticated;
