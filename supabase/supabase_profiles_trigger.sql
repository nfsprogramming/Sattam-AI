-- =====================================================================
-- SATTAM AI - AUTO-CREATE public.profiles ON SIGNUP + BACKFILL
-- DO NOT APPLY without testing in a rolled-back transaction first.
-- =====================================================================

-- 1. Trigger function: always sets role = 'citizen', ignores metadata role,
--    handles missing name/email, and NEVER blocks auth.users signup on error.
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
  -- Never block signup; log only SQLSTATE (no email, name, or user metadata).
  RAISE LOG 'handle_new_user failed (sqlstate=%): skipping profile creation', SQLSTATE;
  RETURN new;
END;
$$;

-- Restrict direct execution of trigger helper from client roles
REVOKE EXECUTE ON FUNCTION public.handle_new_user() FROM public, anon, authenticated;

-- 2. Trigger on auth.users
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- 3. Backfill existing auth.users missing a public.profiles row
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
