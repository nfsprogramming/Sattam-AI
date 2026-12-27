-- Rolled-back transaction test for supabase_profiles_trigger.sql (NO PII printed)
BEGIN;

-- 1. Create function, trigger, and backfill inside transaction
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  display_name text;
BEGIN
  display_name := coalesce(
    nullif(btrim(new.raw_user_meta_data->>'full_name'), ''),
    nullif(btrim(new.raw_user_meta_data->>'name'), ''),
    nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
    'User'
  );

  INSERT INTO public.profiles (id, name, role)
  VALUES (new.id, left(display_name, 120), 'citizen')
  ON CONFLICT (id) DO NOTHING;

  RETURN new;
EXCEPTION WHEN OTHERS THEN
  RAISE LOG 'handle_new_user failed (sqlstate=%): skipping profile creation', SQLSTATE;
  RETURN new;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.handle_new_user() FROM public, anon, authenticated;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

INSERT INTO public.profiles (id, name, role)
SELECT
  u.id,
  left(
    coalesce(
      nullif(btrim(u.raw_user_meta_data->>'full_name'), ''),
      nullif(btrim(u.raw_user_meta_data->>'name'), ''),
      nullif(split_part(coalesce(u.email, ''), '@', 1), ''),
      'User'
    ),
    120
  ),
  'citizen'
FROM auth.users u
LEFT JOIN public.profiles p ON p.id = u.id
WHERE p.id IS NULL
ON CONFLICT (id) DO NOTHING;

-- 2. Verify backfill matches auth.users count and all roles are 'citizen'
DO $$
DECLARE
  n_users int;
  n_profiles int;
  n_bad int;
BEGIN
  SELECT count(*) INTO n_users FROM auth.users;
  SELECT count(*) INTO n_profiles FROM public.profiles;
  SELECT count(*) INTO n_bad FROM public.profiles WHERE role <> 'citizen' OR btrim(name) = '';
  IF n_users <> n_profiles THEN
    RAISE EXCEPTION 'FAIL: users (%) <> profiles (%) after backfill', n_users, n_profiles;
  END IF;
  IF n_bad <> 0 THEN
    RAISE EXCEPTION 'FAIL: % profile(s) have non-citizen role or blank name', n_bad;
  END IF;
END $$;

-- 3. Verify trigger creates 'citizen' even if raw_user_meta_data attempts role='lawyer'
INSERT INTO auth.users (id, email, aud, role, raw_user_meta_data)
VALUES (
  '99999999-0000-0000-0000-000000000001',
  'spoof-role@test.local',
  'authenticated',
  'authenticated',
  '{"role":"lawyer","full_name":"Synthetic Tester"}'::jsonb
);

-- 4. Verify trigger handles NULL email and NULL metadata gracefully
INSERT INTO auth.users (id, email, aud, role, raw_user_meta_data)
VALUES ('99999999-0000-0000-0000-000000000002', NULL, 'authenticated', 'authenticated', NULL);

DO $$
DECLARE
  r1 record;
  r2 record;
BEGIN
  SELECT role, name INTO r1 FROM public.profiles WHERE id = '99999999-0000-0000-0000-000000000001';
  IF r1.role <> 'citizen' OR r1.name <> 'Synthetic Tester' THEN
    RAISE EXCEPTION 'FAIL: spoof test got role=%, name=%', r1.role, r1.name;
  END IF;

  SELECT role, name INTO r2 FROM public.profiles WHERE id = '99999999-0000-0000-0000-000000000002';
  IF r2.role <> 'citizen' OR r2.name <> 'User' THEN
    RAISE EXCEPTION 'FAIL: null metadata test got role=%, name=%', r2.role, r2.name;
  END IF;
END $$;

-- 5. Verify exception handler does NOT block signup when profile insert fails
--    (temporarily break profiles via a failing constraint check only in this rolled-back tx)
ALTER TABLE public.profiles ADD CONSTRAINT tmp_fail_check CHECK (name <> 'FORCE_FAIL');
INSERT INTO auth.users (id, email, aud, role, raw_user_meta_data)
VALUES (
  '99999999-0000-0000-0000-000000000003',
  'fail-safe@test.local',
  'authenticated',
  'authenticated',
  '{"full_name":"FORCE_FAIL"}'::jsonb
);
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM auth.users WHERE id = '99999999-0000-0000-0000-000000000003') THEN
    RAISE EXCEPTION 'FAIL: auth.users insert was blocked';
  END IF;
  IF EXISTS (SELECT 1 FROM public.profiles WHERE id = '99999999-0000-0000-0000-000000000003') THEN
    RAISE EXCEPTION 'FAIL: unexpected profile row created despite forced failure';
  END IF;
END $$;

SELECT 'ALL PROFILE TRIGGER, BACKFILL & FAIL-SAFE TESTS PASSED' AS result,
       (SELECT count(*) FROM auth.users) AS users_in_tx,
       (SELECT count(*) FROM public.profiles) AS profiles_in_tx;

ROLLBACK;
