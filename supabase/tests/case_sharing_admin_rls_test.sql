-- Two-user + lawyer + admin RLS test for opt-in case sharing & lawyer-only admin verification
-- Runs inside BEGIN ... ROLLBACK so production/staging data is untouched.
BEGIN;

INSERT INTO auth.users (id, email, aud, role) VALUES
  ('11111111-1111-1111-1111-111111111111', 'alice@test.local', 'authenticated', 'authenticated'),
  ('22222222-2222-2222-2222-222222222222', 'bob@test.local', 'authenticated', 'authenticated'),
  ('33333333-3333-3333-3333-333333333333', 'lawyer1@test.local', 'authenticated', 'authenticated'),
  ('44444444-4444-4444-4444-444444444444', 'lawyer2@test.local', 'authenticated', 'authenticated'),
  ('55555555-5555-5555-5555-555555555555', 'pending@test.local', 'authenticated', 'authenticated'),
  ('66666666-6666-6666-6666-666666666666', 'admin@test.local', 'authenticated', 'authenticated')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.profiles (id, name, role) VALUES
  ('11111111-1111-1111-1111-111111111111', 'Alice', 'citizen'),
  ('22222222-2222-2222-2222-222222222222', 'Bob', 'citizen'),
  ('33333333-3333-3333-3333-333333333333', 'Lawyer 1', 'lawyer'),
  ('44444444-4444-4444-4444-444444444444', 'Lawyer 2', 'lawyer'),
  ('55555555-5555-5555-5555-555555555555', 'Pending', 'citizen'),
  ('66666666-6666-6666-6666-666666666666', 'Admin', 'admin')
ON CONFLICT (id) DO UPDATE SET role = EXCLUDED.role;

INSERT INTO public.lawyers (id, name, bar_council_id, specialization, experience, location, status) VALUES
  ('33333333-3333-3333-3333-333333333333', 'Lawyer 1', 'BAR-T-001', 'Civil', '5 yrs', 'Chennai', 'verified'),
  ('44444444-4444-4444-4444-444444444444', 'Lawyer 2', 'BAR-T-002', 'Criminal', '8 yrs', 'Madurai', 'verified'),
  ('55555555-5555-5555-5555-555555555555', 'Pending L', 'BAR-T-003', 'Family', '3 yrs', 'Coimbatore', 'pending');

INSERT INTO public.cases (id, user_id, title, status, description) VALUES
  ('aaaa0001-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Alice Shared Case', 'Pending', 'Shared details'),
  ('aaaa0002-0000-0000-0000-000000000002', '11111111-1111-1111-1111-111111111111', 'Alice Private Case', 'Pending', 'Private details'),
  ('aaaa0003-0000-0000-0000-000000000003', '11111111-1111-1111-1111-111111111111', 'Alice Toggle Off', 'Pending', 'Off details');

INSERT INTO public.chat_sessions (id, user_id, title) VALUES
  ('cccc0001-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Alice Secret Chat');
INSERT INTO public.messages (session_id, role, content) VALUES
  ('cccc0001-0000-0000-0000-000000000001', 'user', 'Secret message');
INSERT INTO public.evidence (user_id, file_name, file_url, file_type, size) VALUES
  ('11111111-1111-1111-1111-111111111111', 'secret.pdf', '11111111-1111-1111-1111-111111111111/secret.pdf', 'pdf', 100);
INSERT INTO public.judgments (user_id, title, storage_path, page_count, paragraph_count, char_count) VALUES
  ('11111111-1111-1111-1111-111111111111', 'Alice J', '11111111-1111-1111-1111-111111111111/j.pdf', 1, 1, 50);

-- 1. Alice shares case 1 (enabled) and case 3 (disabled) with Lawyer 1; tries pending lawyer (must fail)
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

INSERT INTO public.case_shares (case_id, user_id, lawyer_id, allow_case_details) VALUES
  ('aaaa0001-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', '33333333-3333-3333-3333-333333333333', true),
  ('aaaa0003-0000-0000-0000-000000000003', '11111111-1111-1111-1111-111111111111', '33333333-3333-3333-3333-333333333333', false);

DO $$
BEGIN
  BEGIN
    INSERT INTO public.case_shares (case_id, user_id, lawyer_id, allow_case_details)
    VALUES ('aaaa0002-0000-0000-0000-000000000002', '11111111-1111-1111-1111-111111111111', '55555555-5555-5555-5555-555555555555', true);
    RAISE EXCEPTION 'FAIL: Alice shared case with unverified lawyer';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    PERFORM public.admin_review_lawyer('55555555-5555-5555-5555-555555555555', 'verified');
    RAISE EXCEPTION 'FAIL: Citizen called admin_review_lawyer';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END $$;

-- 2. Bob cannot spoof Alice's case_id into case_shares
SELECT set_config('request.jwt.claims', '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}', true);
DO $$
BEGIN
  BEGIN
    INSERT INTO public.case_shares (case_id, user_id, lawyer_id, allow_case_details)
    VALUES ('aaaa0002-0000-0000-0000-000000000002', '22222222-2222-2222-2222-222222222222', '44444444-4444-4444-4444-444444444444', true);
    RAISE EXCEPTION 'FAIL: Bob spoofed Alice case_id in case_shares';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END $$;

-- 3. Lawyer 1 can read ONLY case 1 (NOT case 2, NOT case 3, NOT chats/evidence/judgments, cannot UPDATE/DELETE)
SELECT set_config('request.jwt.claims', '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM public.cases WHERE id = 'aaaa0001-0000-0000-0000-000000000001';
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: Lawyer 1 could not read shared case (%)', n; END IF;

  SELECT count(*) INTO n FROM public.cases WHERE id IN ('aaaa0002-0000-0000-0000-000000000002', 'aaaa0003-0000-0000-0000-000000000003');
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Lawyer 1 read unshared/disabled case (%)', n; END IF;

  UPDATE public.cases SET title = 'Hacked' WHERE id = 'aaaa0001-0000-0000-0000-000000000001';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Lawyer 1 updated shared case'; END IF;

  DELETE FROM public.cases WHERE id = 'aaaa0001-0000-0000-0000-000000000001';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Lawyer 1 deleted shared case'; END IF;

  SELECT count(*) INTO n FROM public.chat_sessions;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Lawyer 1 read chat_sessions'; END IF;
  SELECT count(*) INTO n FROM public.messages;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Lawyer 1 read messages'; END IF;
  SELECT count(*) INTO n FROM public.evidence;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Lawyer 1 read evidence'; END IF;
  SELECT count(*) INTO n FROM public.judgments;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Lawyer 1 read judgments'; END IF;
END $$;

-- 4. Lawyer 2 (verified, NOT assigned) sees ZERO of Alice's cases
SELECT set_config('request.jwt.claims', '{"sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}', true);
DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM public.cases;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Unassigned Lawyer 2 read Alice cases (%)', n; END IF;
END $$;

-- 5. In-app Admin can read pending lawyer & verify via RPC, CANNOT read ANY user data
SELECT set_config('request.jwt.claims', '{"sub":"66666666-6666-6666-6666-666666666666","role":"authenticated"}', true);
DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM public.cases;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Admin read user cases (%)', n; END IF;
  SELECT count(*) INTO n FROM public.chat_sessions;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Admin read chat_sessions (%)', n; END IF;
  SELECT count(*) INTO n FROM public.messages;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Admin read messages (%)', n; END IF;
  SELECT count(*) INTO n FROM public.evidence;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Admin read evidence (%)', n; END IF;
  SELECT count(*) INTO n FROM public.judgments;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Admin read judgments (%)', n; END IF;

  SELECT count(*) INTO n FROM public.lawyers WHERE id = '55555555-5555-5555-5555-555555555555' AND status = 'pending';
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: Admin could not see pending lawyer (%)', n; END IF;

  PERFORM public.admin_review_lawyer('55555555-5555-5555-5555-555555555555', 'verified');
END $$;

RESET ROLE;
DO $$
BEGIN
  IF (SELECT status FROM public.lawyers WHERE id = '55555555-5555-5555-5555-555555555555') <> 'verified' THEN
    RAISE EXCEPTION 'FAIL: admin_review_lawyer did not verify lawyer';
  END IF;
  IF (SELECT role FROM public.profiles WHERE id = '55555555-5555-5555-5555-555555555555') <> 'lawyer' THEN
    RAISE EXCEPTION 'FAIL: admin_review_lawyer did not update profile role';
  END IF;
END $$;

-- 6. Alice revokes sharing -> Lawyer 1 immediately sees ZERO rows
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
DELETE FROM public.case_shares WHERE case_id = 'aaaa0001-0000-0000-0000-000000000001';

SELECT set_config('request.jwt.claims', '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM public.cases;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Lawyer 1 still read case after revoke (%)', n; END IF;
END $$;

SELECT 'ALL CASE SHARING & ADMIN LAWYER VERIFICATION TESTS PASSED' AS result;
ROLLBACK;
