-- ============================================================================
-- Radar Privacy RLS Tightening, Timed Ghost Auto-Expiry & Beacon GPS Coords
-- Migration: 20261225120000_radar_rls_ghost_and_beacon_coords.sql
-- ============================================================================

-- 1. Tighten user_locations SELECT RLS so 'guilds' visibility enforces
--    shared community membership even on direct table queries.
DROP POLICY IF EXISTS "Read visible non-expired locations" ON public.user_locations;
CREATE POLICY "Read visible non-expired locations" ON public.user_locations
  FOR SELECT USING (
    auth.uid() = user_id
    OR (
      expires_at > now()
      AND (
        (visibility_mode = 'public' AND (ghost_until IS NULL OR ghost_until <= now()))
        OR (
          visibility_mode = 'guilds'
          AND (ghost_until IS NULL OR ghost_until <= now())
          AND EXISTS (
            SELECT 1
              FROM public.community_members cm1
              INNER JOIN public.community_members cm2
                ON cm1.community_id = cm2.community_id
             WHERE cm1.user_id = auth.uid()
               AND cm2.user_id = public.user_locations.user_id
          )
        )
      )
    )
  );

-- 2. Update get_radar_viewport so timed Ghost Mode (ghost_until <= now())
--    auto-unhides cleanly without waiting for the client to re-upsert.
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
    AND (
      ul.visibility_mode <> 'ghost'
      OR (ul.ghost_until IS NOT NULL AND ul.ghost_until <= now())
    )
    AND (ul.ghost_until IS NULL OR ul.ghost_until <= now())
    AND (v_viewer_id IS NULL OR ul.user_id <> v_viewer_id)
    AND ST_Intersects(ul.geom, v_bbox)
    AND (
      ul.visibility_mode = 'public'
      OR (
        ul.visibility_mode IN ('guilds', 'ghost')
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

-- 3. Add optional GPS coordinates to beacons table if provisioned.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'beacons'
  ) THEN
    ALTER TABLE public.beacons ADD COLUMN IF NOT EXISTS lat DOUBLE PRECISION;
    ALTER TABLE public.beacons ADD COLUMN IF NOT EXISTS lng DOUBLE PRECISION;
  END IF;
END $$;
