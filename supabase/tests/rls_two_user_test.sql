-- =====================================================================
-- SATTAM AI - REAL TWO-USER RLS & CASCADE TEST SCRIPT
-- Run on a LOCAL or STAGING Supabase/Postgres DB AFTER applying
-- remote_schema.sql and supabase_privacy.sql.
-- Everything runs inside BEGIN ... ROLLBACK so no test data remains.
-- =====================================================================
BEGIN;

-- Create two test auth users
INSERT INTO auth.users (id, email, aud, role)
VALUES
  ('11111111-1111-1111-1111-111111111111', 'alice@test.local', 'authenticated', 'authenticated'),
  ('22222222-2222-2222-2222-222222222222', 'bob@test.local', 'authenticated', 'authenticated'),
  ('33333333-3333-3333-3333-333333333333', 'verified@test.local', 'authenticated', 'authenticated')
ON CONFLICT (id) DO NOTHING;

-- Seed Alice's, Bob's, and a verified lawyer's data as service role
INSERT INTO public.profiles (id, name, role) VALUES
  ('11111111-1111-1111-1111-111111111111', 'Alice', 'citizen'),
  ('22222222-2222-2222-2222-222222222222', 'Bob', 'lawyer'),
  ('33333333-3333-3333-3333-333333333333', 'Verified Lawyer', 'lawyer');

INSERT INTO public.cases (id, user_id, title) VALUES
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'Alice Case'),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '22222222-2222-2222-2222-222222222222', 'Bob Case');

INSERT INTO public.chat_sessions (id, user_id, title) VALUES
  ('aaaa0000-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Alice Chat'),
  ('bbbb0000-0000-0000-0000-000000000002', '22222222-2222-2222-2222-222222222222', 'Bob Chat');

INSERT INTO public.messages (session_id, role, content) VALUES
  ('bbbb0000-0000-0000-0000-000000000002', 'user', 'Bob secret message');

INSERT INTO public.evidence (user_id, file_name, file_url, file_type, size) VALUES
  ('22222222-2222-2222-2222-222222222222', 'bob.pdf', '22222222-2222-2222-2222-222222222222/bob.pdf', 'pdf', 123);

INSERT INTO public.notifications (user_id, title, message) VALUES
  ('11111111-1111-1111-1111-111111111111', 'Alice Alert', 'Secret'),
  ('22222222-2222-2222-2222-222222222222', 'Bob Alert', 'Secret');

INSERT INTO public.lawyers (id, name, bar_council_id, specialization, experience, location, status) VALUES
  ('22222222-2222-2222-2222-222222222222', 'Bob Lawyer', 'TN/999/2020', 'Criminal', '5 yrs', 'Chennai', 'pending'),
  ('33333333-3333-3333-3333-333333333333', 'Verified Adv', 'TN/333/2018', 'Family', '8 yrs', 'Coimbatore', 'verified');

INSERT INTO storage.objects (bucket_id, name, owner) VALUES
  ('evidence_files', '22222222-2222-2222-2222-222222222222/bob.pdf', '22222222-2222-2222-2222-222222222222');

-- Act as ALICE
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

DO $$
DECLARE
  n int;
BEGIN
  -- Alice must NOT read Bob's rows on any table or storage bucket
  SELECT count(*) INTO n FROM public.cases WHERE user_id = '22222222-2222-2222-2222-222222222222';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice read Bob cases (%)', n; END IF;

  SELECT count(*) INTO n FROM public.chat_sessions WHERE user_id = '22222222-2222-2222-2222-222222222222';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice read Bob chat_sessions (%)', n; END IF;

  SELECT count(*) INTO n FROM public.messages WHERE session_id = 'bbbb0000-0000-0000-0000-000000000002';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice read Bob messages (%)', n; END IF;

  SELECT count(*) INTO n FROM public.evidence WHERE user_id = '22222222-2222-2222-2222-222222222222';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice read Bob evidence (%)', n; END IF;

  SELECT count(*) INTO n FROM public.notifications WHERE user_id = '22222222-2222-2222-2222-222222222222';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice read Bob notifications (%)', n; END IF;

  SELECT count(*) INTO n FROM public.lawyers WHERE id = '22222222-2222-2222-2222-222222222222';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice read pending lawyer Bob (%)', n; END IF;

  SELECT count(*) INTO n FROM storage.objects WHERE name = '22222222-2222-2222-2222-222222222222/bob.pdf';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice read Bob storage object (%)', n; END IF;

  -- Alice must NOT update or delete Bob's case
  UPDATE public.cases SET title = 'Hacked' WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice updated Bob case'; END IF;

  DELETE FROM public.cases WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice deleted Bob case'; END IF;

  -- Alice must NOT insert a message into Bob's chat session
  BEGIN
    INSERT INTO public.messages (session_id, role, content)
    VALUES ('bbbb0000-0000-0000-0000-000000000002', 'user', 'spoofed');
    RAISE EXCEPTION 'FAIL: Alice inserted into Bob chat session';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- Alice must NOT insert evidence metadata pointing to Bob's folder
  BEGIN
    INSERT INTO public.evidence (user_id, file_name, file_url, file_type, size)
    VALUES ('11111111-1111-1111-1111-111111111111', 'x.pdf', '22222222-2222-2222-2222-222222222222/bob.pdf', 'pdf', 1);
    RAISE EXCEPTION 'FAIL: Alice spoofed Bob storage path in evidence metadata';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- Alice must NOT book a consultation referencing pending/unverified lawyer Bob UUID
  BEGIN
    INSERT INTO public.consultations (user_id, lawyer_id, lawyer_name, preferred_date, time_slot, status)
    VALUES ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222', 'Bob', current_date, '09:00', 'requested');
    RAISE EXCEPTION 'FAIL: Alice booked pending lawyer UUID';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- Alice must NOT book a consultation with a non-UUID / mock lawyer_id
  BEGIN
    INSERT INTO public.consultations (user_id, lawyer_id, lawyer_name, preferred_date, time_slot, status)
    VALUES ('11111111-1111-1111-1111-111111111111', 'mock-1', 'Mock Lawyer', current_date, '09:00', 'requested');
    RAISE EXCEPTION 'FAIL: Alice booked mock lawyer_id';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- Alice must NOT book a consultation with NULL lawyer_id
  BEGIN
    INSERT INTO public.consultations (user_id, lawyer_id, lawyer_name, preferred_date, time_slot, status)
    VALUES ('11111111-1111-1111-1111-111111111111', NULL, 'No Lawyer', current_date, '09:00', 'requested');
    RAISE EXCEPTION 'FAIL: Alice booked NULL lawyer_id';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- Alice CAN book a consultation with a verified lawyer
  INSERT INTO public.consultations (user_id, lawyer_id, lawyer_name, preferred_date, time_slot, status)
  VALUES ('11111111-1111-1111-1111-111111111111', '33333333-3333-3333-3333-333333333333', 'Verified Adv', current_date, '10:30 AM - 11:30 AM', 'requested');

  -- Alice must NOT self-promote her own profiles.role
  UPDATE public.profiles SET role = 'lawyer' WHERE id = '11111111-1111-1111-1111-111111111111';
  IF (SELECT role FROM public.profiles WHERE id = '11111111-1111-1111-1111-111111111111') <> 'citizen' THEN
    RAISE EXCEPTION 'FAIL: Alice self-promoted profiles.role';
  END IF;

  -- Alice must NOT self-approve lawyer application or inflate rating/reviews
  INSERT INTO public.lawyers (id, name, bar_council_id, specialization, experience, location, status, rating, reviews)
  VALUES ('11111111-1111-1111-1111-111111111111', 'Alice', 'TN/111/2020', 'Civil', '2 yrs', 'Chennai', 'verified', 5.0, 999);
  IF EXISTS (
    SELECT 1 FROM public.lawyers
    WHERE id = '11111111-1111-1111-1111-111111111111' AND (status <> 'pending' OR rating <> 0 OR reviews <> 0)
  ) THEN
    RAISE EXCEPTION 'FAIL: Alice self-approved or forged rating/reviews';
  END IF;
END $$;

-- Act as BOB (verified/promoted lawyer role) — lawyers must NOT read Alice's chats/cases/evidence
SELECT set_config('request.jwt.claims', '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}', true);

DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM public.cases WHERE user_id = '11111111-1111-1111-1111-111111111111';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Lawyer Bob read Alice cases (%)', n; END IF;
  SELECT count(*) INTO n FROM public.chat_sessions WHERE user_id = '11111111-1111-1111-1111-111111111111';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Lawyer Bob read Alice chats (%)', n; END IF;
  -- Lawyer Bob can still edit his own name while preserving role = 'lawyer'
  UPDATE public.profiles SET name = 'Bob Updated' WHERE id = '22222222-2222-2222-2222-222222222222';
  IF (SELECT role FROM public.profiles WHERE id = '22222222-2222-2222-2222-222222222222') <> 'lawyer' THEN
    RAISE EXCEPTION 'FAIL: Lawyer Bob lost role on profile update';
  END IF;
END $$;

-- Verify ON DELETE CASCADE for Bob (including evidence + notifications!)
RESET ROLE;
DELETE FROM auth.users WHERE id = '22222222-2222-2222-2222-222222222222';
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.evidence WHERE user_id = '22222222-2222-2222-2222-222222222222') THEN
    RAISE EXCEPTION 'FAIL: evidence did not cascade delete';
  END IF;
  IF EXISTS (SELECT 1 FROM public.notifications WHERE user_id = '22222222-2222-2222-2222-222222222222') THEN
    RAISE EXCEPTION 'FAIL: notifications did not cascade delete';
  END IF;
  IF EXISTS (SELECT 1 FROM public.messages WHERE session_id = 'bbbb0000-0000-0000-0000-000000000002') THEN
    RAISE EXCEPTION 'FAIL: messages did not cascade delete';
  END IF;
END $$;

SELECT 'ALL TWO-USER RLS & CASCADE TESTS PASSED' AS result;
ROLLBACK;
