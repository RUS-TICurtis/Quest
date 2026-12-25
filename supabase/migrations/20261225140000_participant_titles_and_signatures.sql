-- ============================================================================
-- Group & Channel Participant Titles (Self-Assigned + Admin Override)
-- Migration: 20261225140000_participant_titles_and_signatures.sql
-- ============================================================================

ALTER TABLE public.chat_participants
  ADD COLUMN IF NOT EXISTS custom_title TEXT,
  ADD COLUMN IF NOT EXISTS admin_title TEXT;
