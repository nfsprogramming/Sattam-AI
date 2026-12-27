-- Two-user RLS & cascade test for Judgment Q&A tables and storage bucket
BEGIN;

INSERT INTO auth.users (id, email, aud, role) VALUES
  ('11111111-1111-1111-1111-111111111111', 'alice@test.local', 'authenticated', 'authenticated'),
  ('22222222-2222-2222-2222-222222222222', 'bob@test.local', 'authenticated', 'authenticated')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.judgments (id, user_id, title, storage_path, page_count, paragraph_count, char_count)
VALUES
  ('aaaa1111-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Alice J', '11111111-1111-1111-1111-111111111111/a.pdf', 2, 3, 500),
  ('bbbb2222-0000-0000-0000-000000000002', '22222222-2222-2222-2222-222222222222', 'Bob J',   '22222222-2222-2222-2222-222222222222/b.pdf', 2, 3, 500);

INSERT INTO public.judgment_paragraphs (judgment_id, page_num, para_num, doc_para_label, text) VALUES
  ('bbbb2222-0000-0000-0000-000000000002', 1, 1, '1.', 'Bob secret judgment paragraph');

INSERT INTO public.judgment_qa (judgment_id, question, answer, status, speaker_type) VALUES
  ('bbbb2222-0000-0000-0000-000000000002', 'Bob Q', 'Bob A', 'answered', 'court_finding');

INSERT INTO storage.objects (bucket_id, name, owner) VALUES
  ('judgment_files', '22222222-2222-2222-2222-222222222222/b.pdf', '22222222-2222-2222-2222-222222222222');

-- Act as Alice
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

DO $$
DECLARE n int;
BEGIN
  -- Alice must NOT read Bob's judgment, paragraphs, Q&A, or storage file
  SELECT count(*) INTO n FROM public.judgments WHERE user_id = '22222222-2222-2222-2222-222222222222';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice read Bob judgments (%)', n; END IF;

  SELECT count(*) INTO n FROM public.judgment_paragraphs WHERE judgment_id = 'bbbb2222-0000-0000-0000-000000000002';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice read Bob judgment_paragraphs (%)', n; END IF;

  SELECT count(*) INTO n FROM public.judgment_qa WHERE judgment_id = 'bbbb2222-0000-0000-0000-000000000002';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice read Bob judgment_qa (%)', n; END IF;

  SELECT count(*) INTO n FROM storage.objects WHERE bucket_id = 'judgment_files' AND name = '22222222-2222-2222-2222-222222222222/b.pdf';
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice read Bob judgment file (%)', n; END IF;

  -- Alice must NOT insert paragraph or Q&A attached to Bob's judgment
  BEGIN
    INSERT INTO public.judgment_paragraphs (judgment_id, page_num, para_num, text)
    VALUES ('bbbb2222-0000-0000-0000-000000000002', 1, 99, 'spoof');
    RAISE EXCEPTION 'FAIL: Alice inserted paragraph into Bob judgment';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    INSERT INTO public.judgment_qa (judgment_id, question, answer, status, speaker_type)
    VALUES ('bbbb2222-0000-0000-0000-000000000002', 'q', 'a', 'answered', 'court_finding');
    RAISE EXCEPTION 'FAIL: Alice inserted qa into Bob judgment';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- Alice must NOT insert judgment metadata referencing Bob's storage folder
  BEGIN
    INSERT INTO public.judgments (user_id, title, storage_path, page_count, paragraph_count, char_count)
    VALUES ('11111111-1111-1111-1111-111111111111', 'Spoof', '22222222-2222-2222-2222-222222222222/b.pdf', 1, 1, 10);
    RAISE EXCEPTION 'FAIL: Alice spoofed Bob storage_path in judgments';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- Alice must NOT delete Bob's judgment
  DELETE FROM public.judgments WHERE id = 'bbbb2222-0000-0000-0000-000000000002';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'FAIL: Alice deleted Bob judgment'; END IF;
END $$;

-- Verify ON DELETE CASCADE when Bob's auth user is deleted
RESET ROLE;
DELETE FROM auth.users WHERE id = '22222222-2222-2222-2222-222222222222';
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.judgments WHERE user_id = '22222222-2222-2222-2222-222222222222') THEN
    RAISE EXCEPTION 'FAIL: judgments did not cascade';
  END IF;
  IF EXISTS (SELECT 1 FROM public.judgment_paragraphs WHERE judgment_id = 'bbbb2222-0000-0000-0000-000000000002') THEN
    RAISE EXCEPTION 'FAIL: judgment_paragraphs did not cascade';
  END IF;
  IF EXISTS (SELECT 1 FROM public.judgment_qa WHERE judgment_id = 'bbbb2222-0000-0000-0000-000000000002') THEN
    RAISE EXCEPTION 'FAIL: judgment_qa did not cascade';
  END IF;
END $$;

SELECT 'ALL JUDGMENT TWO-USER RLS & CASCADE TESTS PASSED' AS result;
ROLLBACK;
