CREATE TABLE public.user_presence (
  user_id UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  status TEXT NOT NULL CHECK (status IN ('online', 'away')),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.user_presence ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_presence REPLICA IDENTITY FULL;
REVOKE ALL ON TABLE public.user_presence FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.user_presence TO authenticated;

CREATE POLICY "Users read direct chat contacts presence"
  ON public.user_presence
  FOR SELECT TO authenticated
  USING (
    NOT public.is_guest()
    AND (
      user_id = auth.uid()
      OR EXISTS (
        SELECT 1
        FROM public.chat_participants viewer
        JOIN public.chat_participants peer
          ON peer."roomId" = viewer."roomId"
        JOIN public.chat_rooms room ON room.id = viewer."roomId"
        WHERE viewer."userId" = auth.uid()
          AND peer."userId" = user_presence.user_id
          AND COALESCE(room."isGroup", false) = false
          AND COALESCE(room.room_type, 'dm') = 'dm'
      )
    )
  );

CREATE OR REPLACE FUNCTION public.set_user_presence(p_status TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL OR public.is_guest() THEN
    RETURN;
  END IF;
  IF p_status NOT IN ('online', 'away') THEN
    RAISE EXCEPTION 'Invalid presence status';
  END IF;

  INSERT INTO public.user_presence (user_id, status, updated_at)
  VALUES (v_uid, p_status, now())
  ON CONFLICT (user_id) DO UPDATE
  SET status = EXCLUDED.status,
      updated_at = EXCLUDED.updated_at;
END;
$$;

REVOKE ALL ON FUNCTION public.set_user_presence(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_user_presence(TEXT) TO authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'user_presence'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.user_presence;
  END IF;
END $$;
