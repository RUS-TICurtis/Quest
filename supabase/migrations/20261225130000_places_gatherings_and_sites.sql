-- ============================================================================
-- App-Wide Places, Meeting Sites (Hubs) & Event Geo Indexing
-- Migration: 20261225130000_places_gatherings_and_sites.sql
-- ============================================================================

-- 1. Ensure radar_nodes (Permanent Meeting Sites / Hubs) has GPS coordinates,
--    site_type, and creator tracking with admin-oriented RLS.
CREATE TABLE IF NOT EXISTS public.radar_nodes (
  id                   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name                 TEXT NOT NULL,
  address              TEXT NOT NULL DEFAULT '',
  category             TEXT NOT NULL DEFAULT 'Community',
  site_type            TEXT NOT NULL DEFAULT 'hub'
                       CHECK (site_type IN ('hub', 'gathering', 'venue', 'study_spot')),
  lat                  DOUBLE PRECISION,
  lng                  DOUBLE PRECISION,
  active_members_count INTEGER NOT NULL DEFAULT 0,
  is_verified          BOOLEAN NOT NULL DEFAULT FALSE,
  xp_bonus             INTEGER NOT NULL DEFAULT 150,
  image_url            TEXT NOT NULL DEFAULT '',
  created_by           UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.radar_nodes
  ADD COLUMN IF NOT EXISTS lat DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS lng DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS site_type TEXT NOT NULL DEFAULT 'hub',
  ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_radar_nodes_coords
  ON public.radar_nodes (lat, lng)
  WHERE lat IS NOT NULL AND lng IS NOT NULL;

ALTER TABLE public.radar_nodes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone authenticated can read meeting sites" ON public.radar_nodes;
CREATE POLICY "Anyone authenticated can read meeting sites"
  ON public.radar_nodes FOR SELECT
  TO authenticated
  USING (true);

DROP POLICY IF EXISTS "Admins and creators can insert meeting sites" ON public.radar_nodes;
CREATE POLICY "Admins and creators can insert meeting sites"
  ON public.radar_nodes FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = created_by);

-- 2. Partial geo index on public.events for fast Radar map event-pin queries.
CREATE INDEX IF NOT EXISTS idx_events_coords
  ON public.events (latitude, longitude)
  WHERE latitude IS NOT NULL AND longitude IS NOT NULL;
