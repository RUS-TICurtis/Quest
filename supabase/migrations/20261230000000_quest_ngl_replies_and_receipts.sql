-- Quest NGL: server-only sender_id (for anonymous read receipts & reply-backs),
-- read_at, reply_text, replied_at, and source ('app' | 'web').

ALTER TABLE public.anonymous_inbox_notes
  ADD COLUMN IF NOT EXISTS sender_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS read_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS reply_text TEXT,
  ADD COLUMN IF NOT EXISTS replied_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS source TEXT NOT NULL DEFAULT 'app';

-- Update in-app send RPC to store server-only sender_id (never exposed to recipient)
-- and insert a new-NGL notification for the recipient.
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
  v_sender UUID := auth.uid();
  v_clean TEXT := trim(coalesce(p_body, ''));
  v_note_id UUID;
BEGIN
  IF v_sender IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;
  IF char_length(v_clean) < 1 OR char_length(v_clean) > 500 THEN
    RAISE EXCEPTION 'Message must be between 1 and 500 characters';
  END IF;

  INSERT INTO public.anonymous_inbox_notes (recipient_id, sender_id, body, source)
  VALUES (p_recipient_id, v_sender, v_clean, 'app')
  RETURNING id INTO v_note_id;

  IF p_recipient_id <> v_sender THEN
    INSERT INTO public.notifications (user_id, type, title, body, data)
    VALUES (
      p_recipient_id,
      'quest_ngl_new',
      'New Quest NGL',
      'Someone sent you an anonymous message.',
      jsonb_build_object('note_id', v_note_id)
    );
  END IF;

  RETURN v_note_id;
END;
$$;

-- Mark a received NGL as opened/read and notify the anonymous in-app sender
-- without ever exposing sender_id to the recipient.
CREATE OR REPLACE FUNCTION public.mark_anonymous_note_read(p_note_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_sender UUID;
  v_recipient UUID;
  v_already_read TIMESTAMPTZ;
BEGIN
  SELECT sender_id, recipient_id, read_at
    INTO v_sender, v_recipient, v_already_read
  FROM public.anonymous_inbox_notes
  WHERE id = p_note_id;

  IF v_recipient IS NULL OR v_recipient <> auth.uid() THEN
    RAISE EXCEPTION 'Forbidden';
  END IF;

  IF v_already_read IS NULL THEN
    UPDATE public.anonymous_inbox_notes
      SET read_at = timezone('utc'::text, now())
    WHERE id = p_note_id;

    IF v_sender IS NOT NULL AND v_sender <> v_recipient THEN
      INSERT INTO public.notifications (user_id, type, title, body, data)
      VALUES (
        v_sender,
        'quest_ngl_read',
        'Quest NGL Opened',
        'Someone just opened your anonymous message.',
        jsonb_build_object('note_id', p_note_id)
      );
    END IF;
  END IF;
END;
$$;

-- Save a reply to a received NGL and notify the anonymous in-app sender.
CREATE OR REPLACE FUNCTION public.reply_anonymous_note(
  p_note_id UUID,
  p_reply_text TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_sender UUID;
  v_recipient UUID;
  v_clean TEXT := trim(coalesce(p_reply_text, ''));
BEGIN
  IF char_length(v_clean) < 1 OR char_length(v_clean) > 500 THEN
    RAISE EXCEPTION 'Reply must be between 1 and 500 characters';
  END IF;

  SELECT sender_id, recipient_id
    INTO v_sender, v_recipient
  FROM public.anonymous_inbox_notes
  WHERE id = p_note_id;

  IF v_recipient IS NULL OR v_recipient <> auth.uid() THEN
    RAISE EXCEPTION 'Forbidden';
  END IF;

  UPDATE public.anonymous_inbox_notes
    SET reply_text = v_clean,
        replied_at = timezone('utc'::text, now()),
        read_at = coalesce(read_at, timezone('utc'::text, now()))
  WHERE id = p_note_id;

  IF v_sender IS NOT NULL AND v_sender <> v_recipient THEN
    INSERT INTO public.notifications (user_id, type, title, body, data)
    VALUES (
      v_sender,
      'quest_ngl_reply',
      'New Quest NGL Reply',
      v_clean,
      jsonb_build_object('note_id', p_note_id)
    );
  END IF;
END;
$$;

GRANT EXECUTE ON FUNCTION public.mark_anonymous_note_read(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reply_anonymous_note(UUID, TEXT) TO authenticated;
