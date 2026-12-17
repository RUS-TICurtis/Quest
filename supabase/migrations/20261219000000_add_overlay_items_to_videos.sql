-- ============================================================================
-- Add Non-Destructive Video Overlay Items JSONB to public.videos
-- Migration: 20261219000000_add_overlay_items_to_videos.sql
-- ============================================================================

ALTER TABLE public.videos
  ADD COLUMN IF NOT EXISTS overlay_items JSONB NOT NULL DEFAULT '[]'::jsonb;
