-- ============================================================================
-- Unified Two-Tier Comment System (Videos + Community Posts)
-- Migration: 20261218000000_unified_comments_system.sql
-- ============================================================================

-- ── 1. Tables ────────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.comments (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  target_type       TEXT NOT NULL CHECK (target_type IN ('video', 'community_post')),
  video_id          UUID REFERENCES public.videos(id) ON DELETE CASCADE,
  community_post_id UUID REFERENCES public.community_posts(id) ON DELETE CASCADE,
  target_id         UUID GENERATED ALWAYS AS (COALESCE(video_id, community_post_id)) STORED,
  author_id         UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  parent_id         UUID REFERENCES public.comments(id) ON DELETE CASCADE,
  reply_to_user_id  UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  body              TEXT NOT NULL CHECK (char_length(trim(body)) > 0 AND char_length(body) <= 2200),
  media_attachment  JSONB,
  status            TEXT NOT NULL DEFAULT 'published'
                    CHECK (status IN ('published', 'pending_approval', 'hidden', 'deleted')),
  is_pinned         BOOLEAN NOT NULL DEFAULT FALSE,
  is_creator_liked  BOOLEAN NOT NULL DEFAULT FALSE,
  like_count        INT NOT NULL DEFAULT 0 CHECK (like_count >= 0),
  reply_count       INT NOT NULL DEFAULT 0 CHECK (reply_count >= 0),
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT comments_target_xor_check CHECK (
    (target_type = 'video' AND video_id IS NOT NULL AND community_post_id IS NULL)
    OR
    (target_type = 'community_post' AND community_post_id IS NOT NULL AND video_id IS NULL)
  )
);

CREATE TABLE IF NOT EXISTS public.comment_likes (
  comment_id UUID NOT NULL REFERENCES public.comments(id) ON DELETE CASCADE,
  user_id    UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (comment_id, user_id)
);

-- ── 2. Indexes & Single-Pin Uniqueness ───────────────────────────────────────

CREATE UNIQUE INDEX IF NOT EXISTS idx_comments_single_pin
  ON public.comments (target_type, target_id)
  WHERE is_pinned = TRUE AND parent_id IS NULL AND status = 'published';

CREATE INDEX IF NOT EXISTS idx_comments_top_sort
  ON public.comments (target_type, target_id, is_pinned DESC, like_count DESC, created_at DESC, id DESC)
  WHERE parent_id IS NULL AND status = 'published';

CREATE INDEX IF NOT EXISTS idx_comments_newest_sort
  ON public.comments (target_type, target_id, is_pinned DESC, created_at DESC, id DESC)
  WHERE parent_id IS NULL AND status = 'published';

CREATE INDEX IF NOT EXISTS idx_comments_replies_chrono
  ON public.comments (parent_id, created_at ASC, id ASC)
  WHERE parent_id IS NOT NULL AND status = 'published';

CREATE INDEX IF NOT EXISTS idx_comments_author
  ON public.comments (author_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_comment_likes_user
  ON public.comment_likes (user_id, comment_id);

-- ── 3. Helper: Target Creator Resolution ─────────────────────────────────────

CREATE OR REPLACE FUNCTION public.get_comment_target_creator_id(
  p_target_type TEXT,
  p_target_id UUID
)
RETURNS UUID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_creator_id UUID;
BEGIN
  IF p_target_type = 'video' THEN
    SELECT user_id INTO v_creator_id FROM public.videos WHERE id = p_target_id;
  ELSIF p_target_type = 'community_post' THEN
    SELECT author_id INTO v_creator_id FROM public.community_posts WHERE id = p_target_id;
  END IF;
  RETURN v_creator_id;
END;
$$;

-- ── 4. Integrity, Security & Counter Triggers ────────────────────────────────

CREATE OR REPLACE FUNCTION public.enforce_two_tier_comment_nesting()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_parent RECORD;
BEGIN
  IF NEW.parent_id IS NOT NULL THEN
    SELECT id, parent_id, target_type, target_id
      INTO v_parent
      FROM public.comments
     WHERE id = NEW.parent_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Parent comment % does not exist', NEW.parent_id;
    END IF;

    IF v_parent.parent_id IS NOT NULL THEN
      RAISE EXCEPTION 'Comments support at most 2 tiers of nesting';
    END IF;

    IF v_parent.target_type <> NEW.target_type
       OR v_parent.target_id <> COALESCE(NEW.video_id, NEW.community_post_id) THEN
      RAISE EXCEPTION 'Reply target must match parent comment target';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_two_tier_comment_nesting ON public.comments;
CREATE TRIGGER trg_enforce_two_tier_comment_nesting
  BEFORE INSERT ON public.comments
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_two_tier_comment_nesting();

CREATE OR REPLACE FUNCTION public.protect_comment_privileged_columns()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_bypass TEXT;
  v_role TEXT;
BEGIN
  v_bypass := current_setting('app.bypass_comment_guard', true);
  v_role := current_setting('request.jwt.claim.role', true);

  -- Allow internal nested triggers, explicit RPC bypasses, and service_role/migrations
  IF pg_trigger_depth() > 1
     OR v_bypass = 'true'
     OR v_role = 'service_role'
     OR current_user IN ('postgres', 'supabase_admin') THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    NEW.is_pinned := FALSE;
    NEW.is_creator_liked := FALSE;
    NEW.like_count := 0;
    NEW.reply_count := 0;
    NEW.status := 'published';
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF NEW.is_pinned IS DISTINCT FROM OLD.is_pinned
       OR NEW.is_creator_liked IS DISTINCT FROM OLD.is_creator_liked
       OR NEW.like_count IS DISTINCT FROM OLD.like_count
       OR NEW.reply_count IS DISTINCT FROM OLD.reply_count
       OR NEW.status IS DISTINCT FROM OLD.status THEN
      RAISE EXCEPTION 'Privileged comment columns cannot be modified directly';
    END IF;
    NEW.updated_at := now();
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_comment_privileged_columns ON public.comments;
CREATE TRIGGER trg_protect_comment_privileged_columns
  BEFORE INSERT OR UPDATE ON public.comments
  FOR EACH ROW
  EXECUTE FUNCTION public.protect_comment_privileged_columns();

CREATE OR REPLACE FUNCTION public.sync_comment_counts()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_delta INT := 0;
  v_target_type TEXT;
  v_video_id UUID;
  v_post_id UUID;
  v_parent_id UUID;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.status = 'published' THEN
      v_delta := 1;
    END IF;
    v_target_type := NEW.target_type;
    v_video_id := NEW.video_id;
    v_post_id := NEW.community_post_id;
    v_parent_id := NEW.parent_id;
  ELSIF TG_OP = 'DELETE' THEN
    IF OLD.status = 'published' THEN
      v_delta := -1;
    END IF;
    v_target_type := OLD.target_type;
    v_video_id := OLD.video_id;
    v_post_id := OLD.community_post_id;
    v_parent_id := OLD.parent_id;
  ELSIF TG_OP = 'UPDATE' THEN
    IF OLD.status <> 'published' AND NEW.status = 'published' THEN
      v_delta := 1;
    ELSIF OLD.status = 'published' AND NEW.status <> 'published' THEN
      v_delta := -1;
    ELSE
      RETURN NEW;
    END IF;
    v_target_type := NEW.target_type;
    v_video_id := NEW.video_id;
    v_post_id := NEW.community_post_id;
    v_parent_id := NEW.parent_id;
  END IF;

  IF v_delta = 0 THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  -- Maintain parent reply_count for 2nd-tier replies
  IF v_parent_id IS NOT NULL THEN
    PERFORM set_config('app.bypass_comment_guard', 'true', true);
    UPDATE public.comments
       SET reply_count = GREATEST(reply_count + v_delta, 0)
     WHERE id = v_parent_id;
  END IF;

  -- Maintain total published comment_count (top-level + replies) on target
  IF v_target_type = 'video' AND v_video_id IS NOT NULL THEN
    UPDATE public.videos
       SET comment_count = GREATEST(COALESCE(comment_count, 0) + v_delta, 0)
     WHERE id = v_video_id;
  ELSIF v_target_type = 'community_post' AND v_post_id IS NOT NULL THEN
    UPDATE public.community_posts
       SET comment_count = GREATEST(COALESCE(comment_count, 0) + v_delta, 0),
           last_activity_at = CASE WHEN v_delta > 0 THEN now() ELSE last_activity_at END
     WHERE id = v_post_id;
  END IF;

  RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_comment_counts ON public.comments;
CREATE TRIGGER trg_sync_comment_counts
  AFTER INSERT OR DELETE OR UPDATE OF status ON public.comments
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_comment_counts();

CREATE OR REPLACE FUNCTION public.sync_comment_like_state()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_comment RECORD;
  v_creator_id UUID;
BEGIN
  PERFORM set_config('app.bypass_comment_guard', 'true', true);

  IF TG_OP = 'INSERT' THEN
    SELECT id, target_type, target_id
      INTO v_comment
      FROM public.comments
     WHERE id = NEW.comment_id;

    IF FOUND THEN
      v_creator_id := public.get_comment_target_creator_id(v_comment.target_type, v_comment.target_id);
      UPDATE public.comments
         SET like_count = like_count + 1,
             is_creator_liked = CASE WHEN v_creator_id IS NOT NULL AND NEW.user_id = v_creator_id THEN TRUE ELSE is_creator_liked END
       WHERE id = NEW.comment_id;
    END IF;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    SELECT id, target_type, target_id
      INTO v_comment
      FROM public.comments
     WHERE id = OLD.comment_id;

    IF FOUND THEN
      v_creator_id := public.get_comment_target_creator_id(v_comment.target_type, v_comment.target_id);
      UPDATE public.comments
         SET like_count = GREATEST(like_count - 1, 0),
             is_creator_liked = CASE WHEN v_creator_id IS NOT NULL AND OLD.user_id = v_creator_id THEN FALSE ELSE is_creator_liked END
       WHERE id = OLD.comment_id;
    END IF;
    RETURN OLD;
  END IF;

  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_comment_like_state ON public.comment_likes;
CREATE TRIGGER trg_sync_comment_like_state
  AFTER INSERT OR DELETE ON public.comment_likes
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_comment_like_state();

-- ── 5. Row-Level Security (RLS) ──────────────────────────────────────────────

ALTER TABLE public.comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.comment_likes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read published comments" ON public.comments;
CREATE POLICY "Public read published comments" ON public.comments
  FOR SELECT USING (
    status = 'published'
    OR auth.uid() = public.get_comment_target_creator_id(target_type, target_id)
    OR public.is_admin_or_reviewer()
  );

DROP POLICY IF EXISTS "Users post comments on unlocked targets" ON public.comments;
CREATE POLICY "Users post comments on unlocked targets" ON public.comments
  FOR INSERT WITH CHECK (
    auth.uid() = author_id
    AND (
      target_type = 'video'
      OR (
        target_type = 'community_post'
        AND EXISTS (
          SELECT 1
            FROM public.community_posts cp
           WHERE cp.id = community_post_id
             AND cp.deleted_at IS NULL
             AND COALESCE(cp.is_locked, FALSE) = FALSE
        )
      )
    )
  );

DROP POLICY IF EXISTS "Authors creators or mods delete comments" ON public.comments;
CREATE POLICY "Authors creators or mods delete comments" ON public.comments
  FOR DELETE USING (
    auth.uid() = author_id
    OR auth.uid() = public.get_comment_target_creator_id(target_type, target_id)
    OR public.is_admin_or_reviewer()
  );

DROP POLICY IF EXISTS "Public read comment likes" ON public.comment_likes;
CREATE POLICY "Public read comment likes" ON public.comment_likes
  FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users like comments" ON public.comment_likes;
CREATE POLICY "Users like comments" ON public.comment_likes
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users unlike comments" ON public.comment_likes;
CREATE POLICY "Users unlike comments" ON public.comment_likes
  FOR DELETE USING (auth.uid() = user_id);

-- ── 6. RPCs (SECURITY DEFINER with explicit auth & visibility checks) ────────

CREATE OR REPLACE FUNCTION public.get_comments_page(
  p_target_type TEXT,
  p_target_id UUID,
  p_sort TEXT DEFAULT 'top',
  p_limit INT DEFAULT 20,
  p_cursor_is_pinned BOOLEAN DEFAULT NULL,
  p_cursor_like_count INT DEFAULT NULL,
  p_cursor_created_at TIMESTAMPTZ DEFAULT NULL,
  p_cursor_id UUID DEFAULT NULL,
  p_include_hidden BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_viewer_id UUID := auth.uid();
  v_creator_id UUID := public.get_comment_target_creator_id(p_target_type, p_target_id);
  v_is_moderator BOOLEAN := (
    (v_viewer_id IS NOT NULL AND v_viewer_id = v_creator_id)
    OR public.is_admin_or_reviewer()
  );
  v_show_hidden BOOLEAN := p_include_hidden AND v_is_moderator;
  v_limit INT := LEAST(GREATEST(COALESCE(p_limit, 20), 1), 50);
  v_total_count INT := 0;
  v_hidden_count INT := 0;
  v_comments JSONB := '[]'::JSONB;
  v_next_cursor JSONB := NULL;
BEGIN
  SELECT COUNT(*) INTO v_total_count
    FROM public.comments
   WHERE target_type = p_target_type
     AND target_id = p_target_id
     AND status = 'published';

  IF v_is_moderator THEN
    SELECT COUNT(*) INTO v_hidden_count
      FROM public.comments
     WHERE target_type = p_target_type
       AND target_id = p_target_id
       AND status = 'hidden';
  END IF;

  WITH filtered AS (
    SELECT c.*
      FROM public.comments c
     WHERE c.target_type = p_target_type
       AND c.target_id = p_target_id
       AND c.parent_id IS NULL
       AND (
         c.status = 'published'
         OR (v_show_hidden AND c.status = 'hidden')
       )
       AND (
         p_cursor_id IS NULL
         OR (
           p_sort = 'newest'
           AND (c.is_pinned, c.created_at, c.id) < (p_cursor_is_pinned, p_cursor_created_at, p_cursor_id)
         )
         OR (
           p_sort <> 'newest'
           AND (c.is_pinned, c.like_count, c.created_at, c.id) <
               (p_cursor_is_pinned, p_cursor_like_count, p_cursor_created_at, p_cursor_id)
         )
       )
     ORDER BY
       c.is_pinned DESC,
       CASE WHEN p_sort = 'newest' THEN 0 ELSE c.like_count END DESC,
       c.created_at DESC,
       c.id DESC
     LIMIT v_limit + 1
  ),
  page_rows AS (
    SELECT * FROM filtered LIMIT v_limit
  ),
  has_more AS (
    SELECT (SELECT COUNT(*) FROM filtered) > v_limit AS more
  ),
  enriched AS (
    SELECT
      r.id,
      r.parent_id,
      r.body,
      r.status,
      r.created_at,
      r.author_id,
      COALESCE(ap.name, ap.username, 'Explorer') AS author_name,
      ap.username AS author_username,
      ap.avatar_url AS author_avatar_url,
      (v_creator_id IS NOT NULL AND r.author_id = v_creator_id) AS is_author_creator,
      r.reply_to_user_id,
      rp.username AS reply_to_username,
      r.is_pinned,
      r.is_creator_liked,
      r.like_count,
      r.reply_count,
      (v_viewer_id IS NOT NULL AND EXISTS (
        SELECT 1 FROM public.comment_likes cl
         WHERE cl.comment_id = r.id AND cl.user_id = v_viewer_id
      )) AS has_liked,
      (v_viewer_id IS NOT NULL AND (r.author_id = v_viewer_id OR v_is_moderator)) AS can_delete,
      (v_viewer_id IS NOT NULL AND v_viewer_id = v_creator_id) AS can_pin,
      v_is_moderator AS can_hide,
      COALESCE((
        SELECT jsonb_agg(reply_obj ORDER BY rep_created_at ASC, rep_id ASC)
          FROM (
            SELECT
              rep.created_at AS rep_created_at,
              rep.id AS rep_id,
              jsonb_build_object(
                'id', rep.id,
                'parent_id', rep.parent_id,
                'body', rep.body,
                'status', rep.status,
                'created_at', rep.created_at,
                'author_id', rep.author_id,
                'author_name', COALESCE(rap.name, rap.username, 'Explorer'),
                'author_username', rap.username,
                'author_avatar_url', rap.avatar_url,
                'is_author_creator', (v_creator_id IS NOT NULL AND rep.author_id = v_creator_id),
                'reply_to_user_id', rep.reply_to_user_id,
                'reply_to_username', rrp.username,
                'is_pinned', FALSE,
                'is_creator_liked', rep.is_creator_liked,
                'like_count', rep.like_count,
                'reply_count', 0,
                'has_liked', (v_viewer_id IS NOT NULL AND EXISTS (
                  SELECT 1 FROM public.comment_likes rcl
                   WHERE rcl.comment_id = rep.id AND rcl.user_id = v_viewer_id
                )),
                'can_delete', (v_viewer_id IS NOT NULL AND (rep.author_id = v_viewer_id OR v_is_moderator)),
                'can_pin', FALSE,
                'can_hide', v_is_moderator
              ) AS reply_obj
              FROM public.comments rep
              LEFT JOIN public.profiles rap ON rap.id = rep.author_id
              LEFT JOIN public.profiles rrp ON rrp.id = rep.reply_to_user_id
             WHERE rep.parent_id = r.id
               AND (
                 rep.status = 'published'
                 OR (v_show_hidden AND rep.status = 'hidden')
               )
             ORDER BY rep.created_at ASC, rep.id ASC
             LIMIT 2
          ) sub
      ), '[]'::JSONB) AS preview_replies
      FROM page_rows r
      LEFT JOIN public.profiles ap ON ap.id = r.author_id
      LEFT JOIN public.profiles rp ON rp.id = r.reply_to_user_id
  )
  SELECT
    COALESCE(jsonb_agg(
      jsonb_build_object(
        'id', e.id,
        'parent_id', e.parent_id,
        'body', e.body,
        'status', e.status,
        'created_at', e.created_at,
        'author_id', e.author_id,
        'author_name', e.author_name,
        'author_username', e.author_username,
        'author_avatar_url', e.author_avatar_url,
        'is_author_creator', e.is_author_creator,
        'reply_to_user_id', e.reply_to_user_id,
        'reply_to_username', e.reply_to_username,
        'is_pinned', e.is_pinned,
        'is_creator_liked', e.is_creator_liked,
        'like_count', e.like_count,
        'reply_count', e.reply_count,
        'has_liked', e.has_liked,
        'can_delete', e.can_delete,
        'can_pin', e.can_pin,
        'can_hide', e.can_hide,
        'preview_replies', e.preview_replies
      )
      ORDER BY
        e.is_pinned DESC,
        CASE WHEN p_sort = 'newest' THEN 0 ELSE e.like_count END DESC,
        e.created_at DESC,
        e.id DESC
    ), '[]'::JSONB),
    CASE
      WHEN (SELECT more FROM has_more) THEN (
        SELECT jsonb_build_object(
          'is_pinned', last_row.is_pinned,
          'like_count', last_row.like_count,
          'created_at', last_row.created_at,
          'id', last_row.id
        )
        FROM (
          SELECT is_pinned, like_count, created_at, id
            FROM page_rows
           ORDER BY
             is_pinned ASC,
             CASE WHEN p_sort = 'newest' THEN 0 ELSE like_count END ASC,
             created_at ASC,
             id ASC
           LIMIT 1
        ) last_row
      )
      ELSE NULL
    END
  INTO v_comments, v_next_cursor
  FROM enriched e;

  RETURN jsonb_build_object(
    'total_comment_count', v_total_count,
    'hidden_comment_count', v_hidden_count,
    'can_view_hidden', v_is_moderator,
    'next_cursor', v_next_cursor,
    'comments', v_comments
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_comment_replies(
  p_parent_id UUID,
  p_limit INT DEFAULT 15,
  p_cursor_created_at TIMESTAMPTZ DEFAULT NULL,
  p_cursor_id UUID DEFAULT NULL,
  p_include_hidden BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_viewer_id UUID := auth.uid();
  v_parent RECORD;
  v_creator_id UUID;
  v_is_moderator BOOLEAN;
  v_show_hidden BOOLEAN;
  v_limit INT := LEAST(GREATEST(COALESCE(p_limit, 15), 1), 50);
  v_replies JSONB := '[]'::JSONB;
  v_next_cursor JSONB := NULL;
BEGIN
  SELECT id, target_type, target_id
    INTO v_parent
    FROM public.comments
   WHERE id = p_parent_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('replies', '[]'::JSONB, 'next_cursor', NULL);
  END IF;

  v_creator_id := public.get_comment_target_creator_id(v_parent.target_type, v_parent.target_id);
  v_is_moderator := (
    (v_viewer_id IS NOT NULL AND v_viewer_id = v_creator_id)
    OR public.is_admin_or_reviewer()
  );
  v_show_hidden := p_include_hidden AND v_is_moderator;

  WITH filtered AS (
    SELECT r.*
      FROM public.comments r
     WHERE r.parent_id = p_parent_id
       AND (
         r.status = 'published'
         OR (v_show_hidden AND r.status = 'hidden')
       )
       AND (
         p_cursor_id IS NULL
         OR (r.created_at, r.id) > (p_cursor_created_at, p_cursor_id)
       )
     ORDER BY r.created_at ASC, r.id ASC
     LIMIT v_limit + 1
  ),
  page_rows AS (
    SELECT * FROM filtered LIMIT v_limit
  ),
  has_more AS (
    SELECT (SELECT COUNT(*) FROM filtered) > v_limit AS more
  )
  SELECT
    COALESCE(jsonb_agg(
      jsonb_build_object(
        'id', r.id,
        'parent_id', r.parent_id,
        'body', r.body,
        'status', r.status,
        'created_at', r.created_at,
        'author_id', r.author_id,
        'author_name', COALESCE(ap.name, ap.username, 'Explorer'),
        'author_username', ap.username,
        'author_avatar_url', ap.avatar_url,
        'is_author_creator', (v_creator_id IS NOT NULL AND r.author_id = v_creator_id),
        'reply_to_user_id', r.reply_to_user_id,
        'reply_to_username', rp.username,
        'is_pinned', FALSE,
        'is_creator_liked', r.is_creator_liked,
        'like_count', r.like_count,
        'reply_count', 0,
        'has_liked', (v_viewer_id IS NOT NULL AND EXISTS (
          SELECT 1 FROM public.comment_likes cl
           WHERE cl.comment_id = r.id AND cl.user_id = v_viewer_id
        )),
        'can_delete', (v_viewer_id IS NOT NULL AND (r.author_id = v_viewer_id OR v_is_moderator)),
        'can_pin', FALSE,
        'can_hide', v_is_moderator
      )
      ORDER BY r.created_at ASC, r.id ASC
    ), '[]'::JSONB),
    CASE
      WHEN (SELECT more FROM has_more) THEN (
        SELECT jsonb_build_object('created_at', lr.created_at, 'id', lr.id)
          FROM (
            SELECT created_at, id FROM page_rows ORDER BY created_at DESC, id DESC LIMIT 1
          ) lr
      )
      ELSE NULL
    END
  INTO v_replies, v_next_cursor
  FROM page_rows r
  LEFT JOIN public.profiles ap ON ap.id = r.author_id
  LEFT JOIN public.profiles rp ON rp.id = r.reply_to_user_id;

  RETURN jsonb_build_object(
    'replies', v_replies,
    'next_cursor', v_next_cursor
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.toggle_comment_pin(p_comment_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_viewer_id UUID := auth.uid();
  v_comment RECORD;
  v_creator_id UUID;
  v_new_pinned BOOLEAN;
BEGIN
  IF v_viewer_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT id, target_type, target_id, parent_id, is_pinned, status
    INTO v_comment
    FROM public.comments
   WHERE id = p_comment_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Comment not found';
  END IF;

  IF v_comment.parent_id IS NOT NULL THEN
    RAISE EXCEPTION 'Only top-level comments can be pinned';
  END IF;

  IF v_comment.status <> 'published' THEN
    RAISE EXCEPTION 'Only published comments can be pinned';
  END IF;

  v_creator_id := public.get_comment_target_creator_id(v_comment.target_type, v_comment.target_id);
  IF v_creator_id IS NULL OR v_viewer_id <> v_creator_id THEN
    RAISE EXCEPTION 'Only the creator can pin comments';
  END IF;

  v_new_pinned := NOT v_comment.is_pinned;
  PERFORM set_config('app.bypass_comment_guard', 'true', true);

  IF v_new_pinned THEN
    UPDATE public.comments
       SET is_pinned = FALSE
     WHERE target_type = v_comment.target_type
       AND target_id = v_comment.target_id
       AND is_pinned = TRUE
       AND id <> p_comment_id;
  END IF;

  UPDATE public.comments
     SET is_pinned = v_new_pinned
   WHERE id = p_comment_id;

  RETURN jsonb_build_object('comment_id', p_comment_id, 'is_pinned', v_new_pinned);
END;
$$;

CREATE OR REPLACE FUNCTION public.set_comment_hidden(
  p_comment_id UUID,
  p_hidden BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_viewer_id UUID := auth.uid();
  v_comment RECORD;
  v_creator_id UUID;
  v_new_status TEXT;
BEGIN
  IF v_viewer_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT id, target_type, target_id
    INTO v_comment
    FROM public.comments
   WHERE id = p_comment_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Comment not found';
  END IF;

  v_creator_id := public.get_comment_target_creator_id(v_comment.target_type, v_comment.target_id);
  IF NOT ((v_creator_id IS NOT NULL AND v_viewer_id = v_creator_id) OR public.is_admin_or_reviewer()) THEN
    RAISE EXCEPTION 'Not authorized to hide or unhide this comment';
  END IF;

  v_new_status := CASE WHEN p_hidden THEN 'hidden' ELSE 'published' END;
  PERFORM set_config('app.bypass_comment_guard', 'true', true);

  UPDATE public.comments
     SET status = v_new_status,
         is_pinned = CASE WHEN p_hidden THEN FALSE ELSE is_pinned END
   WHERE id = p_comment_id;

  RETURN jsonb_build_object('comment_id', p_comment_id, 'status', v_new_status);
END;
$$;

-- ── 7. Safe 2-Pass Idempotent Backfill ───────────────────────────────────────

DO $$
BEGIN
  PERFORM set_config('app.bypass_comment_guard', 'true', true);

  -- Pass 1: Top-level video comments
  IF to_regclass('public.video_comments') IS NOT NULL THEN
    INSERT INTO public.comments (
      id, target_type, video_id, author_id, parent_id, body, status, created_at, updated_at
    )
    SELECT
      vc.id,
      'video',
      vc.video_id,
      vc.author_id,
      NULL,
      left(trim(vc.content), 2200),
      'published',
      COALESCE(vc.created_at, now()),
      COALESCE(vc.updated_at, COALESCE(vc.created_at, now()))
    FROM public.video_comments vc
    INNER JOIN public.videos v ON v.id = vc.video_id
    INNER JOIN public.profiles p ON p.id = vc.author_id
    WHERE vc.deleted_at IS NULL
      AND vc.parent_id IS NULL
      AND vc.content IS NOT NULL
      AND char_length(trim(vc.content)) > 0
    ON CONFLICT (id) DO NOTHING;

    -- Pass 2: Video comment replies (flattened to top-level parent)
    INSERT INTO public.comments (
      id, target_type, video_id, author_id, parent_id, body, status, created_at, updated_at
    )
    SELECT
      vc.id,
      'video',
      vc.video_id,
      vc.author_id,
      CASE
        WHEN p1.parent_id IS NULL THEN p1.id
        ELSE p1.parent_id
      END,
      left(trim(vc.content), 2200),
      'published',
      COALESCE(vc.created_at, now()),
      COALESCE(vc.updated_at, COALESCE(vc.created_at, now()))
    FROM public.video_comments vc
    INNER JOIN public.videos v ON v.id = vc.video_id
    INNER JOIN public.profiles p ON p.id = vc.author_id
    INNER JOIN public.comments p1 ON p1.id = vc.parent_id
    WHERE vc.deleted_at IS NULL
      AND vc.parent_id IS NOT NULL
      AND vc.content IS NOT NULL
      AND char_length(trim(vc.content)) > 0
    ON CONFLICT (id) DO NOTHING;
  END IF;

  -- Pass 1: Top-level community comments
  IF to_regclass('public.community_comments') IS NOT NULL THEN
    INSERT INTO public.comments (
      id, target_type, community_post_id, author_id, parent_id, body, status, created_at, updated_at
    )
    SELECT
      cc.id,
      'community_post',
      cc.post_id,
      cc.author_id,
      NULL,
      left(trim(cc.content), 2200),
      CASE WHEN COALESCE(cc.is_hidden, FALSE) THEN 'hidden' ELSE 'published' END,
      COALESCE(cc.created_at, now()),
      COALESCE(cc.updated_at, COALESCE(cc.created_at, now()))
    FROM public.community_comments cc
    INNER JOIN public.community_posts cp ON cp.id = cc.post_id
    INNER JOIN public.profiles p ON p.id = cc.author_id
    WHERE cc.deleted_at IS NULL
      AND cc.parent_id IS NULL
      AND cc.author_id IS NOT NULL
      AND cc.content IS NOT NULL
      AND char_length(trim(cc.content)) > 0
    ON CONFLICT (id) DO NOTHING;

    -- Pass 2: Community comment replies (flattened to tier 2)
    INSERT INTO public.comments (
      id, target_type, community_post_id, author_id, parent_id, body, status, created_at, updated_at
    )
    SELECT
      cc.id,
      'community_post',
      cc.post_id,
      cc.author_id,
      CASE
        WHEN p1.parent_id IS NULL THEN p1.id
        ELSE p1.parent_id
      END,
      left(trim(cc.content), 2200),
      CASE WHEN COALESCE(cc.is_hidden, FALSE) THEN 'hidden' ELSE 'published' END,
      COALESCE(cc.created_at, now()),
      COALESCE(cc.updated_at, COALESCE(cc.created_at, now()))
    FROM public.community_comments cc
    INNER JOIN public.community_posts cp ON cp.id = cc.post_id
    INNER JOIN public.profiles p ON p.id = cc.author_id
    INNER JOIN public.comments p1 ON p1.id = cc.parent_id
    WHERE cc.deleted_at IS NULL
      AND cc.parent_id IS NOT NULL
      AND cc.author_id IS NOT NULL
      AND cc.content IS NOT NULL
      AND char_length(trim(cc.content)) > 0
    ON CONFLICT (id) DO NOTHING;
  END IF;

  -- Recalculate reply_count and target comment_count accurately
  UPDATE public.comments parent_c
     SET reply_count = (
       SELECT COUNT(*)
         FROM public.comments child_c
        WHERE child_c.parent_id = parent_c.id
          AND child_c.status = 'published'
     )
   WHERE parent_c.parent_id IS NULL;

  UPDATE public.videos v
     SET comment_count = (
       SELECT COUNT(*)
         FROM public.comments c
        WHERE c.target_type = 'video'
          AND c.video_id = v.id
          AND c.status = 'published'
     );

  UPDATE public.community_posts cp
     SET comment_count = (
       SELECT COUNT(*)
         FROM public.comments c
        WHERE c.target_type = 'community_post'
          AND c.community_post_id = cp.id
          AND c.status = 'published'
     );
END $$;
