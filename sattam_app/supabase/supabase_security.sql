-- Run in the Supabase SQL editor. Afterwards, delete any older, more open policies on these tables.
update storage.buckets set public = false where id = 'evidence_files';

create table if not exists public.profiles (id uuid primary key references auth.users(id) on delete cascade, name text, role text default 'citizen');
create table if not exists public.lawyers (id uuid primary key references auth.users(id) on delete cascade, name text, bar_council_id text, specialization text, experience text, location text, image text, rating numeric default 0, status text default 'pending');
create table if not exists public.chat_sessions (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade, title text, created_at timestamptz default now());
create table if not exists public.messages (id uuid primary key default gen_random_uuid(), session_id uuid not null references public.chat_sessions(id) on delete cascade, role text, content text, created_at timestamptz default now());
create table if not exists public.consultations (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade, lawyer_id text, lawyer_name text not null, preferred_date date not null, time_slot text not null, status text not null default 'requested', created_at timestamptz default now());

alter table public.profiles enable row level security;
alter table public.lawyers enable row level security;
alter table public.chat_sessions enable row level security;
alter table public.messages enable row level security;
alter table public.consultations enable row level security;
drop policy if exists own_profile on public.profiles;
create policy own_profile on public.profiles for all using (auth.uid() = id) with check (auth.uid() = id and role = 'citizen');
drop policy if exists read_lawyers on public.lawyers;
create policy read_lawyers on public.lawyers for select using (status = 'verified' or auth.uid() = id);
drop policy if exists apply_lawyer on public.lawyers;
create policy apply_lawyer on public.lawyers for insert with check (auth.uid() = id);
drop policy if exists edit_lawyer on public.lawyers;
create policy edit_lawyer on public.lawyers for update using (auth.uid() = id) with check (auth.uid() = id);
drop policy if exists own_sessions on public.chat_sessions;
create policy own_sessions on public.chat_sessions for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists own_messages on public.messages;
create policy own_messages on public.messages for all using (exists (select 1 from public.chat_sessions s where s.id = session_id and s.user_id = auth.uid())) with check (exists (select 1 from public.chat_sessions s where s.id = session_id and s.user_id = auth.uid()));
drop policy if exists read_bookings on public.consultations;
create policy read_bookings on public.consultations for select using (auth.uid() = user_id);
drop policy if exists make_booking on public.consultations;
create policy make_booking on public.consultations for insert with check (auth.uid() = user_id and status = 'requested');

-- App users cannot verify or rate themselves. Verified lawyers keep their status on profile edits.
create or replace function public.protect_lawyer_fields() returns trigger language plpgsql set search_path = '' as $$
begin
  if coalesce(auth.role(), '') in ('anon', 'authenticated') then
    new.status := case when tg_op = 'UPDATE' then old.status else 'pending' end;
    new.rating := case when tg_op = 'UPDATE' then old.rating else 0 end;
  end if;
  return new;
end $$;
drop trigger if exists protect_lawyer_fields on public.lawyers;
create trigger protect_lawyer_fields before insert or update on public.lawyers for each row execute function public.protect_lawyer_fields();
