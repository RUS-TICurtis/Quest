CREATE TABLE public.anonymous_inbox_notes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  body TEXT NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 500),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX anonymous_inbox_notes_recipient_created_idx
  ON public.anonymous_inbox_notes (recipient_id, created_at DESC);

ALTER TABLE public.anonymous_inbox_notes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.anonymous_inbox_notes REPLICA IDENTITY FULL;

REVOKE ALL ON TABLE public.anonymous_inbox_notes FROM anon, authenticated;
GRANT SELECT ON TABLE public.anonymous_inbox_notes TO authenticated;

CREATE POLICY "Recipients read their anonymous notes"
  ON public.anonymous_inbox_notes
  FOR SELECT TO authenticated
  USING (recipient_id = auth.uid() AND NOT public.is_guest());

CREATE OR REPLACE FUNCTION public.send_anonymous_inbox_note(
  p_recipient_id UUID,
  p_body TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_sender_id UUID := auth.uid();
  v_body TEXT := btrim(COALESCE(p_body, ''));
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

  INSERT INTO public.anonymous_inbox_notes (recipient_id, body)
  VALUES (p_recipient_id, v_body)
  RETURNING id INTO v_note_id;

  RETURN v_note_id;
END;
$$;

REVOKE ALL ON FUNCTION public.send_anonymous_inbox_note(UUID, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_anonymous_inbox_note(UUID, TEXT)
  TO authenticated;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'anonymous_inbox_notes'
  ) THEN
    ALTER PUBLICATION supabase_realtime
      ADD TABLE public.anonymous_inbox_notes;
  END IF;
END $$;
