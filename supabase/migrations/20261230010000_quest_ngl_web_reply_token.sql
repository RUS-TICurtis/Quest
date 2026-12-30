-- Add server-generated secret reply_token for non-Quest web senders
-- so they can check "Opened" status and private replies anonymously.
ALTER TABLE public.anonymous_inbox_notes
  ADD COLUMN IF NOT EXISTS reply_token TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS anonymous_inbox_notes_reply_token_idx
  ON public.anonymous_inbox_notes (reply_token)
  WHERE reply_token IS NOT NULL;
