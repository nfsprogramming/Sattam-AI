-- =====================================================================
-- SATTAM AI - OPT-IN CASE SHARING & ADMIN LAWYER VERIFICATION ONLY
-- Apply only after running supabase/tests/case_sharing_admin_rls_test.sql
--
-- Privacy guarantees enforced in PostgreSQL RLS:
--   1. Verified lawyers get SELECT-only access to public.cases ONLY when
--      the case owner creates a case_shares row with allow_case_details=true.
--      Unshared cases, chats, messages, evidence, and judgments stay private.
--   2. In-app 'admin' role (profiles.role = 'admin') can ONLY read and
--      verify/reject public.lawyers applications. Admins get ZERO extra
--      access to any user's cases, chats, messages, evidence, or judgments.
-- =====================================================================

-- 1. Allow 'admin' in profiles.role (still locked by protect_profile_role trigger)
ALTER TABLE public.profiles DROP CONSTRAINT IF EXISTS profiles_role_check;
ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_role_check
  CHECK (role IN ('citizen', 'lawyer', 'admin'));

-- 2. SECURITY DEFINER helpers (prevent RLS recursion and lock search_path)
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND role = 'admin'
  );
$$;
REVOKE ALL ON FUNCTION public.is_admin() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;

CREATE OR REPLACE FUNCTION public.is_verified_lawyer(uid uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.lawyers
    WHERE id = uid AND status = 'verified'
  );
$$;
REVOKE ALL ON FUNCTION public.is_verified_lawyer(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.is_verified_lawyer(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.owns_case(cid uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.cases
    WHERE id = cid AND user_id = auth.uid()
  );
$$;
REVOKE ALL ON FUNCTION public.owns_case(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.owns_case(uuid) TO authenticated;

-- 3. Update triggers so ONLY the guarded admin_review_lawyer RPC can flip lawyer status
--    (and set profile role to 'lawyer' on verify). Non-admins remain fully blocked.
CREATE OR REPLACE FUNCTION public.protect_profile_role()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF coalesce(auth.role(), '') IN ('anon', 'authenticated')
     AND NOT (current_setting('app.admin_review', true) = 'on' AND public.is_admin()) THEN
    IF tg_op = 'INSERT' THEN
      new.role := 'citizen';
    ELSE
      new.role := old.role;
    END IF;
  END IF;
  RETURN new;
END;
$$;

CREATE OR REPLACE FUNCTION public.protect_lawyer_fields()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF coalesce(auth.role(), '') IN ('anon', 'authenticated')
     AND NOT (current_setting('app.admin_review', true) = 'on' AND public.is_admin()) THEN
    new.status := CASE WHEN tg_op = 'UPDATE' THEN old.status ELSE 'pending' END;
    new.rating := CASE WHEN tg_op = 'UPDATE' THEN old.rating ELSE 0 END;
    new.reviews := CASE WHEN tg_op = 'UPDATE' THEN old.reviews ELSE 0 END;
  END IF;
  RETURN new;
END;
$$;

-- 4. Guarded RPC for in-app admins to verify/reject lawyer applications (nothing else)
CREATE OR REPLACE FUNCTION public.admin_review_lawyer(
  target_lawyer_id uuid,
  new_status text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'Only administrators can review lawyer applications.'
      USING ERRCODE = '42501';
  END IF;
  IF new_status NOT IN ('verified', 'rejected', 'pending') THEN
    RAISE EXCEPTION 'Invalid status: %', new_status
      USING ERRCODE = '22023';
  END IF;

  PERFORM set_config('app.admin_review', 'on', true);

  UPDATE public.lawyers
  SET status = new_status
  WHERE id = target_lawyer_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Lawyer application not found.'
      USING ERRCODE = 'P0002';
  END IF;

  -- Never overwrite an existing 'admin' role; only grant/restore 'lawyer' or 'citizen'
  IF new_status = 'verified' THEN
    UPDATE public.profiles
    SET role = 'lawyer'
    WHERE id = target_lawyer_id AND role <> 'admin';
  ELSIF new_status = 'rejected' THEN
    UPDATE public.profiles
    SET role = 'citizen'
    WHERE id = target_lawyer_id AND role = 'lawyer';
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.admin_review_lawyer(uuid, text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_review_lawyer(uuid, text) TO authenticated;

-- 5. Allow in-app admins to read all lawyer applications (read-only on non-status fields)
DROP POLICY IF EXISTS "read_lawyers" ON public.lawyers;
CREATE POLICY "read_lawyers" ON public.lawyers
  FOR SELECT TO authenticated
  USING (status = 'verified' OR auth.uid() = id OR public.is_admin());

-- 6. Opt-in per-case sharing table (off by default, case details only)
CREATE TABLE IF NOT EXISTS public.case_shares (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  case_id uuid NOT NULL REFERENCES public.cases(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  lawyer_id uuid NOT NULL REFERENCES public.lawyers(id) ON DELETE CASCADE,
  allow_case_details boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now()),
  UNIQUE (case_id, lawyer_id)
);
ALTER TABLE public.case_shares ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "owner_manage_case_shares" ON public.case_shares;
CREATE POLICY "owner_manage_case_shares" ON public.case_shares
  FOR ALL TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (
    auth.uid() = user_id
    AND public.owns_case(case_id)
    AND public.is_verified_lawyer(lawyer_id)
  );

DROP POLICY IF EXISTS "lawyer_read_own_case_shares" ON public.case_shares;
CREATE POLICY "lawyer_read_own_case_shares" ON public.case_shares
  FOR SELECT TO authenticated
  USING (
    lawyer_id = auth.uid()
    AND allow_case_details = true
    AND public.is_verified_lawyer(auth.uid())
  );

-- 7. SELECT-only access on public.cases for explicitly shared verified lawyers
DROP POLICY IF EXISTS "Verified lawyers can view explicitly shared cases" ON public.cases;
CREATE POLICY "Verified lawyers can view explicitly shared cases" ON public.cases
  FOR SELECT TO authenticated
  USING (
    public.is_verified_lawyer(auth.uid())
    AND EXISTS (
      SELECT 1 FROM public.case_shares cs
      WHERE cs.case_id = cases.id
        AND cs.lawyer_id = auth.uid()
        AND cs.allow_case_details = true
    )
  );
