-- ============================================================================
-- Push Devices, Thread Mute Sync & Event-Driven Notification Hooks (2026-12-12)
-- Milestone M1:
-- 1. public.user_push_devices table, indexes, grants & strict owner RLS
-- 2. register_push_device & unregister_push_device SECURITY DEFINER RPCs
-- 3. public.chat_participants.is_muted column, indexes, tightened RLS &
--    updated get_user_chat_threads() RPC returning is_muted
-- 4. Server-side increment_chat_unread_on_message() trigger & opt-in
--    exception-safe dispatch_push_webhook() pg_net triggers
-- ============================================================================

-- 1. Push device registry table
CREATE TABLE IF NOT EXISTS public.user_push_devices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  token_type TEXT NOT NULL CHECK (token_type IN ('fcm', 'apns', 'webpush')),
  token TEXT NOT NULL CHECK (char_length(btrim(token)) > 0),
  device_model TEXT,
  app_version TEXT,
  is_active BOOLEAN NOT NULL DEFAULT true,
  last_registered_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT user_push_devices_token_unique UNIQUE (token_type, token)
);

CREATE INDEX IF NOT EXISTS idx_user_push_devices_user_active
  ON public.user_push_devices (user_id, is_active)
  WHERE is_active = true;

ALTER TABLE public.user_push_devices ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.user_push_devices FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.user_push_devices TO authenticated;
GRANT ALL ON TABLE public.user_push_devices TO service_role;

DROP POLICY IF EXISTS "Users read own push devices" ON public.user_push_devices;
CREATE POLICY "Users read own push devices" ON public.user_push_devices
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id AND NOT public.is_guest());

DROP POLICY IF EXISTS "Users insert own push devices" ON public.user_push_devices;
CREATE POLICY "Users insert own push devices" ON public.user_push_devices
  FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id AND NOT public.is_guest());

DROP POLICY IF EXISTS "Users update own push devices" ON public.user_push_devices;
CREATE POLICY "Users update own push devices" ON public.user_push_devices
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id AND NOT public.is_guest())
  WITH CHECK (auth.uid() = user_id AND NOT public.is_guest());

DROP POLICY IF EXISTS "Users delete own push devices" ON public.user_push_devices;
CREATE POLICY "Users delete own push devices" ON public.user_push_devices
  FOR DELETE TO authenticated
  USING (auth.uid() = user_id AND NOT public.is_guest());

-- 2. Push device registration & unregistration RPCs
CREATE OR REPLACE FUNCTION public.register_push_device(
  p_token_type TEXT,
  p_token TEXT,
  p_device_model TEXT DEFAULT NULL,
  p_app_version TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_token TEXT := btrim(COALESCE(p_token, ''));
  v_device_id UUID;
BEGIN
  IF v_uid IS NULL OR public.is_guest() THEN
    RAISE EXCEPTION 'Authentication required to register push device';
  END IF;

  IF p_token_type IS NULL OR p_token_type NOT IN ('fcm', 'apns', 'webpush') THEN
    RAISE EXCEPTION 'Invalid token_type: %', p_token_type;
  END IF;

  IF v_token = '' THEN
    RAISE EXCEPTION 'Push token cannot be empty';
  END IF;

  -- Guard against pre-onboarding auth sessions without a profiles row yet
  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = v_uid) THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.user_push_devices (
    user_id,
    token_type,
    token,
    device_model,
    app_version,
    is_active,
    last_registered_at
  )
  VALUES (
    v_uid,
    p_token_type,
    v_token,
    NULLIF(btrim(p_device_model), ''),
    NULLIF(btrim(p_app_version), ''),
    true,
    now()
  )
  ON CONFLICT (token_type, token) DO UPDATE
  SET user_id = EXCLUDED.user_id,
      device_model = COALESCE(EXCLUDED.device_model, public.user_push_devices.device_model),
      app_version = COALESCE(EXCLUDED.app_version, public.user_push_devices.app_version),
      is_active = true,
      last_registered_at = now()
  RETURNING id INTO v_device_id;

  RETURN v_device_id;
END;
$$;

REVOKE ALL ON FUNCTION public.register_push_device(TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.register_push_device(TEXT, TEXT, TEXT, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.unregister_push_device(
  p_token_type TEXT,
  p_token TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_token TEXT := btrim(COALESCE(p_token, ''));
BEGIN
  IF v_uid IS NULL OR public.is_guest() THEN
    RETURN false;
  END IF;

  IF p_token_type IS NULL OR p_token_type NOT IN ('fcm', 'apns', 'webpush') OR v_token = '' THEN
    RETURN false;
  END IF;

  UPDATE public.user_push_devices
  SET is_active = false
  WHERE user_id = v_uid
    AND token_type = p_token_type
    AND token = v_token;

  RETURN FOUND;
END;
$$;

REVOKE ALL ON FUNCTION public.unregister_push_device(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unregister_push_device(TEXT, TEXT) TO authenticated;

-- 3. Chat participant mute state, indexes, tightened RLS & thread hydration RPC
ALTER TABLE public.chat_participants
  ADD COLUMN IF NOT EXISTS is_muted BOOLEAN NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS idx_chat_participants_user_id
  ON public.chat_participants ("userId");

CREATE INDEX IF NOT EXISTS idx_chat_participants_room_unmuted
  ON public.chat_participants ("roomId", "userId")
  WHERE is_muted = false;

DROP POLICY IF EXISTS "Users can update their participant record" ON public.chat_participants;
CREATE POLICY "Users can update their participant record" ON public.chat_participants
  FOR UPDATE TO authenticated
  USING ("userId" = auth.uid() AND NOT public.is_guest())
  WITH CHECK ("userId" = auth.uid() AND NOT public.is_guest());

DROP FUNCTION IF EXISTS public.get_user_chat_threads();
CREATE OR REPLACE FUNCTION public.get_user_chat_threads()
RETURNS TABLE (
  room_id UUID,
  room_name TEXT,
  room_type TEXT,
  is_group BOOLEAN,
  avatar_url TEXT,
  handle TEXT,
  description TEXT,
  last_message_text TEXT,
  last_message_time TIMESTAMPTZ,
  unread_count INT,
  is_archived BOOLEAN,
  current_user_role TEXT,
  member_count INT,
  other_user_id UUID,
  other_user_name TEXT,
  other_user_username TEXT,
  other_user_avatar_url TEXT,
  peer_last_read_at TIMESTAMPTZ,
  is_muted BOOLEAN
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    cr.id AS room_id,
    cr.name AS room_name,
    COALESCE(cr.room_type, CASE WHEN COALESCE(cr."isGroup", false) THEN 'group' ELSE 'dm' END) AS room_type,
    COALESCE(cr."isGroup", false) AS is_group,
    cr."avatarUrl" AS avatar_url,
    cr.handle AS handle,
    cr.description AS description,
    cr."lastMessageText" AS last_message_text,
    cr."lastMessageTime" AS last_message_time,
    COALESCE(me.unread_count, 0) AS unread_count,
    COALESCE(me.is_archived, false) AS is_archived,
    me.role AS current_user_role,
    (
      SELECT COUNT(*)::INT
      FROM public.chat_participants cp_cnt
      WHERE cp_cnt."roomId" = cr.id
    ) AS member_count,
    peer."userId" AS other_user_id,
    peer_prof.name AS other_user_name,
    peer_prof.username AS other_user_username,
    peer_prof.avatar_url AS other_user_avatar_url,
    peer."lastReadAt" AS peer_last_read_at,
    COALESCE(me.is_muted, false) AS is_muted
  FROM public.chat_participants me
  JOIN public.chat_rooms cr ON cr.id = me."roomId"
  LEFT JOIN LATERAL (
    SELECT cp_p."userId", cp_p."lastReadAt"
    FROM public.chat_participants cp_p
    WHERE cp_p."roomId" = cr.id
      AND cp_p."userId" <> auth.uid()
      AND COALESCE(cr."isGroup", false) = false
      AND COALESCE(cr.room_type, 'dm') = 'dm'
    LIMIT 1
  ) peer ON true
  LEFT JOIN public.profiles peer_prof ON peer_prof.id = peer."userId"
  WHERE me."userId" = auth.uid()
  ORDER BY cr."lastMessageTime" DESC NULLS LAST;
$$;

REVOKE ALL ON FUNCTION public.get_user_chat_threads() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_user_chat_threads() TO authenticated;

-- 4. Server-side unread count maintenance & opt-in push webhook triggers
CREATE OR REPLACE FUNCTION public.increment_chat_unread_on_message()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.chat_participants
  SET unread_count = COALESCE(unread_count, 0) + 1
  WHERE "roomId" = NEW."roomId"
    AND (NEW."senderId" IS NULL OR "userId" <> NEW."senderId");

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_increment_chat_unread_on_message ON public.chat_messages;
CREATE TRIGGER trg_increment_chat_unread_on_message
  AFTER INSERT ON public.chat_messages
  FOR EACH ROW
  EXECUTE FUNCTION public.increment_chat_unread_on_message();

CREATE OR REPLACE FUNCTION public.dispatch_push_webhook()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_url TEXT;
  v_secret TEXT;
  v_service_key TEXT;
  v_headers JSONB;
  v_record JSONB;
  v_old_record JSONB;
  v_payload JSONB;
BEGIN
  IF to_regnamespace('net') IS NULL THEN
    RETURN NULL;
  END IF;

  BEGIN
    v_url := NULLIF(current_setting('app.settings.push_webhook_url', true), '');
    v_secret := NULLIF(current_setting('app.settings.cron_secret', true), '');
    v_service_key := COALESCE(
      NULLIF(current_setting('app.settings.service_role_key', true), ''),
      NULLIF(current_setting('app.settings.supabase_service_role_key', true), '')
    );

    IF to_regclass('vault.decrypted_secrets') IS NOT NULL THEN
      IF v_url IS NULL THEN
        SELECT NULLIF(decrypted_secret, '')
        INTO v_url
        FROM vault.decrypted_secrets
        WHERE name = 'push_webhook_url'
        LIMIT 1;
      END IF;

      IF v_secret IS NULL THEN
        SELECT NULLIF(decrypted_secret, '')
        INTO v_secret
        FROM vault.decrypted_secrets
        WHERE name = 'cron_secret'
        LIMIT 1;
      END IF;

      IF v_service_key IS NULL THEN
        SELECT NULLIF(decrypted_secret, '')
        INTO v_service_key
        FROM vault.decrypted_secrets
        WHERE name IN ('service_role_key', 'supabase_service_role_key')
        ORDER BY CASE name WHEN 'service_role_key' THEN 0 ELSE 1 END
        LIMIT 1;
      END IF;
    END IF;

    IF v_url IS NULL OR (v_secret IS NULL AND v_service_key IS NULL) THEN
      RETURN NULL;
    END IF;

    v_headers := jsonb_build_object('Content-Type', 'application/json');
    IF v_secret IS NOT NULL THEN
      v_headers := v_headers || jsonb_build_object('x-cron-secret', v_secret);
    END IF;
    IF v_service_key IS NOT NULL THEN
      v_headers := v_headers || jsonb_build_object('Authorization', 'Bearer ' || v_service_key);
    END IF;

    IF TG_OP = 'INSERT' THEN
      v_record := to_jsonb(NEW);
      v_old_record := NULL;
    ELSIF TG_OP = 'UPDATE' THEN
      v_record := to_jsonb(NEW);
      v_old_record := to_jsonb(OLD);
    ELSIF TG_OP = 'DELETE' THEN
      v_record := NULL;
      v_old_record := to_jsonb(OLD);
    END IF;

    v_payload := jsonb_build_object(
      'type', TG_OP,
      'table', TG_TABLE_NAME,
      'schema', TG_TABLE_SCHEMA,
      'record', v_record,
      'old_record', v_old_record
    );

    PERFORM net.http_post(
      url := v_url,
      headers := v_headers,
      body := v_payload
    );
  EXCEPTION
    WHEN OTHERS THEN
      -- Never fail core chat/call DML if push webhook delivery or Vault lookup fails
      NULL;
  END;

  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_push_chat_messages ON public.chat_messages;
CREATE TRIGGER trg_push_chat_messages
  AFTER INSERT OR DELETE ON public.chat_messages
  FOR EACH ROW
  EXECUTE FUNCTION public.dispatch_push_webhook();

DROP TRIGGER IF EXISTS trg_push_chat_participants ON public.chat_participants;
CREATE TRIGGER trg_push_chat_participants
  AFTER UPDATE ON public.chat_participants
  FOR EACH ROW
  WHEN (
    (OLD.unread_count IS DISTINCT FROM NEW.unread_count AND NEW.unread_count = 0)
    OR (OLD.is_muted IS DISTINCT FROM NEW.is_muted)
  )
  EXECUTE FUNCTION public.dispatch_push_webhook();

DROP TRIGGER IF EXISTS trg_push_call_sessions ON public.call_sessions;
CREATE TRIGGER trg_push_call_sessions
  AFTER INSERT ON public.call_sessions
  FOR EACH ROW
  EXECUTE FUNCTION public.dispatch_push_webhook();
