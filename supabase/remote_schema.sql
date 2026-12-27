-- Live schema snapshot exported from Supabase project gtfctrbfbkcubsswfhze (Sattam AI)

-- 1. STORAGE BUCKETS
insert into storage.buckets (id, name, public) values ('evidence_files', 'evidence_files', false) on conflict (id) do update set public = false;

-- 2. TABLES
create table if not exists public."cases" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "title" text not null,
  "status" text default 'Pending'::text not null,
  "next_hearing" date,
  "description" text,
  "created_at" timestamp with time zone default timezone('utc'::text, now()) not null,
  constraint "cases_pkey" PRIMARY KEY (id),
  constraint "cases_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE
);
alter table public."cases" enable row level security;

create table if not exists public."chat_sessions" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "title" text default 'New Conversation'::text not null,
  "created_at" timestamp with time zone default timezone('utc'::text, now()) not null,
  constraint "chat_sessions_pkey" PRIMARY KEY (id),
  constraint "chat_sessions_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE
);
alter table public."chat_sessions" enable row level security;

create table if not exists public."consultations" (
  "id" uuid default gen_random_uuid() not null,
  "user_id" uuid not null,
  "lawyer_id" text,
  "lawyer_name" text not null,
  "preferred_date" date not null,
  "time_slot" text not null,
  "status" text default 'requested'::text not null,
  "created_at" timestamp with time zone default now(),
  constraint "consultations_pkey" PRIMARY KEY (id),
  constraint "consultations_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE
);
alter table public."consultations" enable row level security;

create table if not exists public."evidence" (
  "id" uuid default extensions.uuid_generate_v4() not null,
  "user_id" uuid not null,
  "file_name" text not null,
  "file_url" text not null,
  "file_type" text not null,
  "size" bigint not null,
  "category" text default 'Uncategorized'::text,
  "created_at" timestamp with time zone default now(),
  constraint "evidence_pkey" PRIMARY KEY (id),
  constraint "evidence_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id)
);
alter table public."evidence" enable row level security;

create table if not exists public."lawyers" (
  "id" uuid not null,
  "name" text not null,
  "bar_council_id" text not null,
  "specialization" text not null,
  "experience" text not null,
  "location" text not null,
  "rating" numeric default 0.0,
  "reviews" integer default 0,
  "status" text default 'pending'::text not null,
  "created_at" timestamp with time zone default timezone('utc'::text, now()) not null,
  constraint "lawyers_bar_council_id_key" UNIQUE (bar_council_id),
  constraint "lawyers_pkey" PRIMARY KEY (id),
  constraint "lawyers_id_fkey" FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE,
  constraint "lawyers_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'verified'::text, 'rejected'::text])))
);
alter table public."lawyers" enable row level security;

create table if not exists public."messages" (
  "id" uuid default gen_random_uuid() not null,
  "session_id" uuid not null,
  "role" text not null,
  "content" text not null,
  "created_at" timestamp with time zone default timezone('utc'::text, now()) not null,
  constraint "messages_pkey" PRIMARY KEY (id),
  constraint "messages_session_id_fkey" FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE,
  constraint "messages_role_check" CHECK ((role = ANY (ARRAY['user'::text, 'ai'::text])))
);
alter table public."messages" enable row level security;

create table if not exists public."notifications" (
  "id" uuid default extensions.uuid_generate_v4() not null,
  "user_id" uuid not null,
  "title" text not null,
  "message" text not null,
  "is_read" boolean default false,
  "type" text default 'system_alert'::text,
  "created_at" timestamp with time zone default now(),
  constraint "notifications_pkey" PRIMARY KEY (id),
  constraint "notifications_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id)
);
alter table public."notifications" enable row level security;

create table if not exists public."profiles" (
  "id" uuid not null,
  "name" text not null,
  "role" text default 'citizen'::text not null,
  "created_at" timestamp with time zone default timezone('utc'::text, now()) not null,
  constraint "profiles_pkey" PRIMARY KEY (id),
  constraint "profiles_id_fkey" FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE,
  constraint "profiles_role_check" CHECK ((role = ANY (ARRAY['citizen'::text, 'lawyer'::text])))
);
alter table public."profiles" enable row level security;

-- 3. FUNCTIONS
CREATE OR REPLACE FUNCTION public.protect_lawyer_fields()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if coalesce(auth.role(), '') in ('anon', 'authenticated') then
    new.status := case when tg_op = 'UPDATE' then old.status else 'pending' end;
    new.rating := case when tg_op = 'UPDATE' then old.rating else 0 end;
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION public.rls_auto_enable()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        EXECUTE format('alter table if exists %s enable row level security', cmd.object_identity);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$function$;

-- 4. TRIGGERS
drop trigger if exists "protect_lawyer_fields" on public."lawyers";
CREATE TRIGGER protect_lawyer_fields BEFORE INSERT OR UPDATE ON public.lawyers FOR EACH ROW EXECUTE FUNCTION protect_lawyer_fields();

-- 5. RLS POLICIES
drop policy if exists "Users can delete their own cases" on public."cases";
create policy "Users can delete their own cases" on public."cases" as permissive for DELETE to public using ((auth.uid() = user_id));
drop policy if exists "Users can insert their own cases" on public."cases";
create policy "Users can insert their own cases" on public."cases" as permissive for INSERT to public with check ((auth.uid() = user_id));
drop policy if exists "Users can update their own cases" on public."cases";
create policy "Users can update their own cases" on public."cases" as permissive for UPDATE to public using ((auth.uid() = user_id));
drop policy if exists "Users can view their own cases" on public."cases";
create policy "Users can view their own cases" on public."cases" as permissive for SELECT to public using ((auth.uid() = user_id));
drop policy if exists "own_sessions" on public."chat_sessions";
create policy "own_sessions" on public."chat_sessions" as permissive for ALL to public using ((auth.uid() = user_id)) with check ((auth.uid() = user_id));
drop policy if exists "make_booking" on public."consultations";
create policy "make_booking" on public."consultations" as permissive for INSERT to public with check (((auth.uid() = user_id) AND (status = 'requested'::text)));
drop policy if exists "read_bookings" on public."consultations";
create policy "read_bookings" on public."consultations" as permissive for SELECT to public using ((auth.uid() = user_id));
drop policy if exists "Users can delete their own evidence" on public."evidence";
create policy "Users can delete their own evidence" on public."evidence" as permissive for DELETE to authenticated using ((auth.uid() = user_id));
drop policy if exists "Users can insert their own evidence" on public."evidence";
create policy "Users can insert their own evidence" on public."evidence" as permissive for INSERT to public with check ((auth.uid() = user_id));
drop policy if exists "Users can view their own evidence" on public."evidence";
create policy "Users can view their own evidence" on public."evidence" as permissive for SELECT to public using ((auth.uid() = user_id));
drop policy if exists "apply_lawyer" on public."lawyers";
create policy "apply_lawyer" on public."lawyers" as permissive for INSERT to public with check ((auth.uid() = id));
drop policy if exists "edit_lawyer" on public."lawyers";
create policy "edit_lawyer" on public."lawyers" as permissive for UPDATE to public using ((auth.uid() = id)) with check ((auth.uid() = id));
drop policy if exists "read_lawyers" on public."lawyers";
create policy "read_lawyers" on public."lawyers" as permissive for SELECT to public using (((status = 'verified'::text) OR (auth.uid() = id)));
drop policy if exists "own_messages" on public."messages";
create policy "own_messages" on public."messages" as permissive for ALL to public using ((EXISTS ( SELECT 1
   FROM chat_sessions s
  WHERE ((s.id = messages.session_id) AND (s.user_id = auth.uid()))))) with check ((EXISTS ( SELECT 1
   FROM chat_sessions s
  WHERE ((s.id = messages.session_id) AND (s.user_id = auth.uid())))));
drop policy if exists "Users can delete own notifications" on public."notifications";
create policy "Users can delete own notifications" on public."notifications" as permissive for DELETE to public using ((auth.uid() = user_id));
drop policy if exists "Users can insert own notifications" on public."notifications";
create policy "Users can insert own notifications" on public."notifications" as permissive for INSERT to public with check ((auth.uid() = user_id));
drop policy if exists "Users can update own notifications" on public."notifications";
create policy "Users can update own notifications" on public."notifications" as permissive for UPDATE to public using ((auth.uid() = user_id));
drop policy if exists "Users can view own notifications" on public."notifications";
create policy "Users can view own notifications" on public."notifications" as permissive for SELECT to public using ((auth.uid() = user_id));
drop policy if exists "own_profile" on public."profiles";
create policy "own_profile" on public."profiles" as permissive for ALL to public using ((auth.uid() = id)) with check (((auth.uid() = id) AND (role = 'citizen'::text)));
drop policy if exists "Users can delete their own evidence files" on storage."objects";
create policy "Users can delete their own evidence files" on storage."objects" as permissive for DELETE to authenticated using (((bucket_id = 'evidence_files'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text)));
drop policy if exists "Users can upload evidence files" on storage."objects";
create policy "Users can upload evidence files" on storage."objects" as permissive for INSERT to authenticated with check (((bucket_id = 'evidence_files'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text)));
drop policy if exists "Users can view their own evidence files" on storage."objects";
create policy "Users can view their own evidence files" on storage."objects" as permissive for SELECT to authenticated using (((bucket_id = 'evidence_files'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text)));
