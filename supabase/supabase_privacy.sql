-- =====================================================================
-- SATTAM AI - PRIVACY, RLS & CASCADE MIGRATION (DO NOT APPLY BLINDLY)
-- Test on a local or staging copy first with tests/rls_two_user_test.sql
-- =====================================================================

-- 1. Preflight check on existing rows BEFORE tightening constraints/policies.
--    Aborts cleanly without modifying data if invalid consultations exist.
DO $$
DECLARE
  bad_consultations int;
  bad_evidence int;
BEGIN
  SELECT count(*) INTO bad_consultations
  FROM public.consultations c
  WHERE c.lawyer_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.lawyers l
       WHERE l.id::text = c.lawyer_id
         AND l.status = 'verified'
     );
  IF bad_consultations > 0 THEN
    RAISE EXCEPTION
      'Preflight failed: % row(s) in public.consultations do not reference a verified lawyer in public.lawyers. Review and fix/delete those rows before applying this migration.',
      bad_consultations;
  END IF;

  SELECT count(*) INTO bad_evidence
  FROM public.evidence e
  WHERE e.file_url NOT LIKE (e.user_id::text || '/%')
     OR e.file_url LIKE '%..%';
  IF bad_evidence > 0 THEN
    RAISE NOTICE
      'Preflight notice: % legacy row(s) in public.evidence have file_url outside <user_id>/. New inserts will require <auth.uid()>/ prefix.',
      bad_evidence;
  END IF;
END;
$$;

-- 2. Keep evidence_files private (never public by default)
INSERT INTO storage.buckets (id, name, public)
VALUES ('evidence_files', 'evidence_files', false)
ON CONFLICT (id) DO UPDATE SET public = false;

-- 2. Fix missing ON DELETE CASCADE on evidence.user_id and notifications.user_id
--    so deleting an auth.users row removes all associated DB records cleanly.
ALTER TABLE public.evidence
  DROP CONSTRAINT IF EXISTS evidence_user_id_fkey;
ALTER TABLE public.evidence
  ADD CONSTRAINT evidence_user_id_fkey
  FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.notifications
  DROP CONSTRAINT IF EXISTS notifications_user_id_fkey;
ALTER TABLE public.notifications
  ADD CONSTRAINT notifications_user_id_fkey
  FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

-- 3. Prevent self-promotion on profiles.role while letting verified lawyers edit their own name.
CREATE OR REPLACE FUNCTION public.protect_profile_role()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF coalesce(auth.role(), '') IN ('anon', 'authenticated') THEN
    IF tg_op = 'INSERT' THEN
      new.role := 'citizen';
    ELSIF tg_op = 'UPDATE' THEN
      new.role := old.role;
    END IF;
  END IF;
  RETURN new;
END;
$$;

DROP TRIGGER IF EXISTS protect_profile_role ON public.profiles;
CREATE TRIGGER protect_profile_role
  BEFORE INSERT OR UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.protect_profile_role();

-- 4. Protect lawyer verification status, rating, AND reviews count from self-editing.
CREATE OR REPLACE FUNCTION public.protect_lawyer_fields()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF coalesce(auth.role(), '') IN ('anon', 'authenticated') THEN
    new.status := CASE WHEN tg_op = 'UPDATE' THEN old.status ELSE 'pending' END;
    new.rating := CASE WHEN tg_op = 'UPDATE' THEN old.rating ELSE 0 END;
    new.reviews := CASE WHEN tg_op = 'UPDATE' THEN old.reviews ELSE 0 END;
  END IF;
  RETURN new;
END;
$$;

DROP TRIGGER IF EXISTS protect_lawyer_fields ON public.lawyers;
CREATE TRIGGER protect_lawyer_fields
  BEFORE INSERT OR UPDATE ON public.lawyers
  FOR EACH ROW EXECUTE FUNCTION public.protect_lawyer_fields();

-- 5. Tighten all user-table RLS policies to TO authenticated with explicit WITH CHECK
--    and parent-owner / path-owner verification.

-- profiles
DROP POLICY IF EXISTS "own_profile" ON public.profiles;
DROP POLICY IF EXISTS "own_profile_select" ON public.profiles;
DROP POLICY IF EXISTS "own_profile_insert" ON public.profiles;
DROP POLICY IF EXISTS "own_profile_update" ON public.profiles;
DROP POLICY IF EXISTS "own_profile_delete" ON public.profiles;
CREATE POLICY "own_profile_select" ON public.profiles
  FOR SELECT TO authenticated
  USING (auth.uid() = id);
CREATE POLICY "own_profile_insert" ON public.profiles
  FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = id AND role = 'citizen');
CREATE POLICY "own_profile_update" ON public.profiles
  FOR UPDATE TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);
CREATE POLICY "own_profile_delete" ON public.profiles
  FOR DELETE TO authenticated
  USING (auth.uid() = id);

-- cases
DROP POLICY IF EXISTS "Users can view their own cases" ON public.cases;
DROP POLICY IF EXISTS "Users can insert their own cases" ON public.cases;
DROP POLICY IF EXISTS "Users can update their own cases" ON public.cases;
DROP POLICY IF EXISTS "Users can delete their own cases" ON public.cases;
CREATE POLICY "Users can view their own cases" ON public.cases
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id);
CREATE POLICY "Users can insert their own cases" ON public.cases
  FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Users can update their own cases" ON public.cases
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Users can delete their own cases" ON public.cases
  FOR DELETE TO authenticated
  USING (auth.uid() = user_id);

-- chat_sessions
DROP POLICY IF EXISTS "own_sessions" ON public.chat_sessions;
CREATE POLICY "own_sessions" ON public.chat_sessions
  FOR ALL TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- messages (enforces parent chat_sessions.user_id = auth.uid())
DROP POLICY IF EXISTS "own_messages" ON public.messages;
CREATE POLICY "own_messages" ON public.messages
  FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.chat_sessions s
      WHERE s.id = messages.session_id AND s.user_id = auth.uid()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.chat_sessions s
      WHERE s.id = messages.session_id AND s.user_id = auth.uid()
    )
  );

-- evidence (prevents metadata from pointing to another user's storage prefix)
DROP POLICY IF EXISTS "Users can view their own evidence" ON public.evidence;
DROP POLICY IF EXISTS "Users can insert their own evidence" ON public.evidence;
DROP POLICY IF EXISTS "Users can delete their own evidence" ON public.evidence;
CREATE POLICY "Users can view their own evidence" ON public.evidence
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id);
CREATE POLICY "Users can insert their own evidence" ON public.evidence
  FOR INSERT TO authenticated
  WITH CHECK (
    auth.uid() = user_id
    AND file_url LIKE (auth.uid()::text || '/%')
    AND file_url NOT LIKE '%..%'
  );
CREATE POLICY "Users can delete their own evidence" ON public.evidence
  FOR DELETE TO authenticated
  USING (auth.uid() = user_id);

-- consultations (strictly requires lawyer_id to match a verified lawyer in public.lawyers)
DROP POLICY IF EXISTS "read_bookings" ON public.consultations;
DROP POLICY IF EXISTS "make_booking" ON public.consultations;
DROP POLICY IF EXISTS "delete_bookings" ON public.consultations;
CREATE POLICY "read_bookings" ON public.consultations
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id);
CREATE POLICY "make_booking" ON public.consultations
  FOR INSERT TO authenticated
  WITH CHECK (
    auth.uid() = user_id
    AND status = 'requested'
    AND lawyer_id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.lawyers l
      WHERE l.id::text = consultations.lawyer_id AND l.status = 'verified'
    )
  );
CREATE POLICY "delete_bookings" ON public.consultations
  FOR DELETE TO authenticated
  USING (auth.uid() = user_id);

-- notifications
DROP POLICY IF EXISTS "Users can view own notifications" ON public.notifications;
DROP POLICY IF EXISTS "Users can insert own notifications" ON public.notifications;
DROP POLICY IF EXISTS "Users can update own notifications" ON public.notifications;
DROP POLICY IF EXISTS "Users can delete own notifications" ON public.notifications;
CREATE POLICY "Users can view own notifications" ON public.notifications
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id);
CREATE POLICY "Users can insert own notifications" ON public.notifications
  FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Users can update own notifications" ON public.notifications
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Users can delete own notifications" ON public.notifications
  FOR DELETE TO authenticated
  USING (auth.uid() = user_id);

-- lawyers (verified profiles visible to signed-in users; pending/rejected only to owner)
DROP POLICY IF EXISTS "read_lawyers" ON public.lawyers;
DROP POLICY IF EXISTS "apply_lawyer" ON public.lawyers;
DROP POLICY IF EXISTS "edit_lawyer" ON public.lawyers;
CREATE POLICY "read_lawyers" ON public.lawyers
  FOR SELECT TO authenticated
  USING (status = 'verified' OR auth.uid() = id);
CREATE POLICY "apply_lawyer" ON public.lawyers
  FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = id);
CREATE POLICY "edit_lawyer" ON public.lawyers
  FOR UPDATE TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- 6. Storage policies for private bucket evidence_files (no UPDATE / no public SELECT)
DROP POLICY IF EXISTS "Public can view evidence files" ON storage.objects;
DROP POLICY IF EXISTS "Users can view their own evidence files" ON storage.objects;
DROP POLICY IF EXISTS "Users can upload evidence files" ON storage.objects;
DROP POLICY IF EXISTS "Users can delete their own evidence files" ON storage.objects;
CREATE POLICY "Users can view their own evidence files" ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'evidence_files'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );
CREATE POLICY "Users can upload evidence files" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'evidence_files'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );
CREATE POLICY "Users can delete their own evidence files" ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'evidence_files'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );
