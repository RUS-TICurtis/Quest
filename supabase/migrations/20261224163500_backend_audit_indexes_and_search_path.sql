-- Step 3 Backend & Database Audit Remediation:
-- 1. Lock search_path on SECURITY DEFINER function public.get_edge_feed.
-- 2. Add missing hot-path indexes on event_rsvps, community_members, and stories.

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'get_edge_feed'
      AND pg_get_function_identity_arguments(p.oid) =
          'p_user_id uuid, p_limit integer, p_cursor_rank integer, p_cursor_id uuid, p_session_seed text, p_seen_ids uuid[], p_recent_genres text[], p_local_blocked_ids uuid[]'
  ) THEN
    EXECUTE 'ALTER FUNCTION public.get_edge_feed(UUID, INT, INT, UUID, TEXT, UUID[], TEXT[], UUID[]) SET search_path = public, pg_temp';
  END IF;
END;
$$;

-- Hot-path composite indexes for event_rsvps (used by attendee count trigger & XP RPC)
CREATE INDEX IF NOT EXISTS idx_event_rsvps_event_status
  ON public.event_rsvps (event_id, status);

CREATE INDEX IF NOT EXISTS idx_event_rsvps_user_event
  ON public.event_rsvps (user_id, event_id);

-- Hot-path composite indexes for community_members (used by membership & XP RPC)
CREATE INDEX IF NOT EXISTS idx_community_members_user_comm
  ON public.community_members (user_id, community_id);

CREATE INDEX IF NOT EXISTS idx_community_members_comm_user
  ON public.community_members (community_id, user_id);

-- Hot-path index on stories (handles both camelCase and snake_case timestamp columns)
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'stories' AND column_name = 'createdAt'
  ) THEN
    EXECUTE 'CREATE INDEX IF NOT EXISTS idx_stories_created_at_desc ON public.stories ("createdAt" DESC)';
  ELSIF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'stories' AND column_name = 'created_at'
  ) THEN
    EXECUTE 'CREATE INDEX IF NOT EXISTS idx_stories_created_at_desc ON public.stories (created_at DESC)';
  END IF;
END;
$$;
