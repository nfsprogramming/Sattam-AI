-- =====================================================================
-- SATTAM AI - JUDGMENT Q&A SCHEMA, PRIVATE BUCKET & RLS (NOT APPLIED)
-- Test on local/staging first using supabase/tests/judgment_rls_two_user_test.sql
-- =====================================================================

-- 1. Private storage bucket for uploaded judgment PDFs
INSERT INTO storage.buckets (id, name, public)
VALUES ('judgment_files', 'judgment_files', false)
ON CONFLICT (id) DO UPDATE SET public = false;

-- 2. Tables (all private per user, ON DELETE CASCADE)
CREATE TABLE IF NOT EXISTS public.judgments (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title text NOT NULL,
  storage_path text NOT NULL,
  page_count integer NOT NULL CHECK (page_count > 0 AND page_count <= 150),
  paragraph_count integer NOT NULL CHECK (paragraph_count > 0),
  char_count integer NOT NULL CHECK (char_count > 0),
  overview_json jsonb,
  coverage_json jsonb,
  is_bookmarked boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now())
);
ALTER TABLE public.judgments ENABLE ROW LEVEL SECURITY;

CREATE TABLE IF NOT EXISTS public.judgment_paragraphs (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  judgment_id uuid NOT NULL REFERENCES public.judgments(id) ON DELETE CASCADE,
  page_num integer NOT NULL CHECK (page_num > 0),
  para_num integer NOT NULL CHECK (para_num > 0),
  doc_para_label text,
  text text NOT NULL,
  UNIQUE (judgment_id, para_num)
);
ALTER TABLE public.judgment_paragraphs ENABLE ROW LEVEL SECURITY;

CREATE TABLE IF NOT EXISTS public.judgment_qa (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  judgment_id uuid NOT NULL REFERENCES public.judgments(id) ON DELETE CASCADE,
  question text NOT NULL,
  answer text NOT NULL,
  status text NOT NULL CHECK (status IN ('answered', 'uncertain', 'not_in_document')),
  speaker_type text NOT NULL CHECK (
    speaker_type IN (
      'court_finding',
      'petitioner_argument',
      'respondent_argument',
      'quoted_case',
      'dissent',
      'concurrence',
      'mixed',
      'unknown'
    )
  ),
  citations_json jsonb NOT NULL DEFAULT '[]'::jsonb,
  coverage_json jsonb,
  is_bookmarked boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT timezone('utc'::text, now())
);
ALTER TABLE public.judgment_qa ENABLE ROW LEVEL SECURITY;

-- 3. RLS Policies (TO authenticated + parent-owner checks)
DROP POLICY IF EXISTS "own_judgments_select" ON public.judgments;
DROP POLICY IF EXISTS "own_judgments_insert" ON public.judgments;
DROP POLICY IF EXISTS "own_judgments_update" ON public.judgments;
DROP POLICY IF EXISTS "own_judgments_delete" ON public.judgments;
CREATE POLICY "own_judgments_select" ON public.judgments
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id);
CREATE POLICY "own_judgments_insert" ON public.judgments
  FOR INSERT TO authenticated
  WITH CHECK (
    auth.uid() = user_id
    AND storage_path LIKE (auth.uid()::text || '/%')
    AND storage_path NOT LIKE '%..%'
  );
CREATE POLICY "own_judgments_update" ON public.judgments
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (
    auth.uid() = user_id
    AND storage_path LIKE (auth.uid()::text || '/%')
    AND storage_path NOT LIKE '%..%'
  );
CREATE POLICY "own_judgments_delete" ON public.judgments
  FOR DELETE TO authenticated
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "own_judgment_paragraphs" ON public.judgment_paragraphs;
CREATE POLICY "own_judgment_paragraphs" ON public.judgment_paragraphs
  FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.judgments j
      WHERE j.id = judgment_paragraphs.judgment_id AND j.user_id = auth.uid()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.judgments j
      WHERE j.id = judgment_paragraphs.judgment_id AND j.user_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "own_judgment_qa" ON public.judgment_qa;
CREATE POLICY "own_judgment_qa" ON public.judgment_qa
  FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.judgments j
      WHERE j.id = judgment_qa.judgment_id AND j.user_id = auth.uid()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.judgments j
      WHERE j.id = judgment_qa.judgment_id AND j.user_id = auth.uid()
    )
  );

-- 4. Private Storage policies for judgment_files (per-user folder only)
DROP POLICY IF EXISTS "Users can view their own judgment files" ON storage.objects;
DROP POLICY IF EXISTS "Users can upload judgment files" ON storage.objects;
DROP POLICY IF EXISTS "Users can delete their own judgment files" ON storage.objects;
CREATE POLICY "Users can view their own judgment files" ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'judgment_files'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );
CREATE POLICY "Users can upload judgment files" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'judgment_files'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );
CREATE POLICY "Users can delete their own judgment files" ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'judgment_files'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );
