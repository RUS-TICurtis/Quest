-- ============================================================================
-- Snapchat-Style Radar: PostGIS User Locations & Viewport RPC
-- Migration: 20261218010000_radar_postgis_locations.sql
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS postgis;

CREATE TABLE IF NOT EXISTS public.user_locations (
  user_id         UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  geom            GEOGRAPHY(Point, 4326) NOT NULL,
  accuracy_meters FLOAT,
  heading         FLOAT,
  speed_mps       FLOAT,
  status_text     VARCHAR(60),
  status_emoji    VARCHAR(16),
  visibility_mode TEXT NOT NULL DEFAULT 'ghost'
                  CHECK (visibility_mode IN ('ghost', 'guilds', 'public')),
  ghost_until     TIMESTAMPTZ,
  is_fuzzy        BOOLEAN NOT NULL DEFAULT TRUE,
  expires_at      TIMESTAMPTZ NOT NULL DEFAULT (now() + interval '8 hours'),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_user_locations_geom
  ON public.user_locations USING GIST (geom);

CREATE INDEX IF NOT EXISTS idx_user_locations_visibility_expires
  ON public.user_locations (visibility_mode, expires_at);

ALTER TABLE public.user_locations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users upsert own location" ON public.user_locations;
CREATE POLICY "Users upsert own location" ON public.user_locations
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users update own location" ON public.user_locations;
CREATE POLICY "Users update own location" ON public.user_locations
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users delete own location" ON public.user_locations;
CREATE POLICY "Users delete own location" ON public.user_locations
  FOR DELETE USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Read visible non-expired locations" ON public.user_locations;
CREATE POLICY "Read visible non-expired locations" ON public.user_locations
  FOR SELECT USING (
    auth.uid() = user_id
    OR (
      expires_at > now()
      AND visibility_mode <> 'ghost'
      AND (ghost_until IS NULL OR ghost_until <= now())
    )
  );

-- Viewport bounding-box RPC returning visible users inside the current map bounds
CREATE OR REPLACE FUNCTION public.get_radar_viewport(
  p_sw_lat DOUBLE PRECISION,
  p_sw_lng DOUBLE PRECISION,
  p_ne_lat DOUBLE PRECISION,
  p_ne_lng DOUBLE PRECISION,
  p_limit  INT DEFAULT 120
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_viewer_id UUID := auth.uid();
  v_bbox GEOGRAPHY := ST_MakeEnvelope(p_sw_lng, p_sw_lat, p_ne_lng, p_ne_lat, 4326)::geography;
  v_limit INT := LEAST(GREATEST(COALESCE(p_limit, 120), 1), 300);
  v_users JSONB := '[]'::JSONB;
BEGIN
  SELECT COALESCE(jsonb_agg(
    jsonb_build_object(
      'user_id', ul.user_id,
      'lat', ST_Y(ul.geom::geometry),
      'lng', ST_X(ul.geom::geometry),
      'speed_mps', ul.speed_mps,
      'status_text', ul.status_text,
      'status_emoji', ul.status_emoji,
      'is_fuzzy', ul.is_fuzzy,
      'updated_at', ul.updated_at,
      'username', p.username,
      'name', COALESCE(p.name, p.username, 'Explorer'),
      'avatar_url', p.avatar_url
    )
    ORDER BY ul.updated_at DESC
  ), '[]'::JSONB)
  INTO v_users
  FROM public.user_locations ul
  INNER JOIN public.profiles p ON p.id = ul.user_id
  WHERE ul.expires_at > now()
    AND ul.visibility_mode <> 'ghost'
    AND (ul.ghost_until IS NULL OR ul.ghost_until <= now())
    AND (v_viewer_id IS NULL OR ul.user_id <> v_viewer_id)
    AND ST_Intersects(ul.geom, v_bbox)
    AND (
      ul.visibility_mode = 'public'
      OR (
        ul.visibility_mode = 'guilds'
        AND v_viewer_id IS NOT NULL
        AND EXISTS (
          SELECT 1
            FROM public.community_members cm1
            INNER JOIN public.community_members cm2
              ON cm1.community_id = cm2.community_id
           WHERE cm1.user_id = v_viewer_id
             AND cm2.user_id = ul.user_id
        )
      )
    )
  LIMIT v_limit;

  RETURN jsonb_build_object('users', v_users);
END;
$$;
