-- ReDo backend schema for Supabase (free tier).
-- Run once in the Supabase dashboard: SQL Editor → New query → paste → Run.
-- Safe to re-run.

-- Per-user photo storage allotment. Free tier = 1 GB total storage, so
-- 40 MB × ~25 users stays inside it. Keep in sync with AccountService.quotaBytes.
create or replace function public.quota_bytes() returns bigint
language sql immutable as $$ select 40 * 1024 * 1024::bigint $$;

create extension if not exists citext;

-- ── Profiles ──────────────────────────────────────────────────────────────
create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  username    citext not null unique
              check (username ~ '^[A-Za-z0-9_.]{3,20}$'),
  created_at  timestamptz not null default now()
);
alter table public.profiles enable row level security;

drop policy if exists "own profile read" on public.profiles;
create policy "own profile read" on public.profiles
  for select using (auth.uid() = id);
drop policy if exists "own profile update" on public.profiles;
create policy "own profile update" on public.profiles
  for update using (auth.uid() = id) with check (auth.uid() = id);

-- Create the profile from the username passed at sign-up (user metadata).
-- A duplicate username makes the sign-up itself fail.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, username)
  values (new.id, new.raw_user_meta_data ->> 'username');
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Lets the sign-up form check a username before submitting.
create or replace function public.username_available(name text) returns boolean
language sql security definer set search_path = public stable as $$
  select not exists (select 1 from public.profiles where username = name::citext)
$$;
grant execute on function public.username_available(text) to anon, authenticated;

-- ── Problems & attempts ───────────────────────────────────────────────────
create table if not exists public.problems (
  id                    uuid primary key,
  user_id               uuid not null default auth.uid() references auth.users(id) on delete cascade,
  course                text not null default '',
  topic                 text not null default '',
  miss_reason           text not null default '',
  date_added            timestamptz not null,
  next_due              timestamptz not null,
  interval_days         int not null,
  redo_count            int not null,
  mastery               text not null,
  has_red_flag          boolean not null,
  corrects_toward_next  int not null,
  problem_path          text not null,
  solution_path         text not null,
  updated_at            timestamptz not null default now()
);
-- Text problems (pasted statements, code — e.g. LeetCode). Added 2026-11-30;
-- these statements upgrade an existing table and are safe to re-run.
alter table public.problems add column if not exists problem_text  text not null default '';
alter table public.problems add column if not exists solution_text text not null default '';
alter table public.problems add column if not exists link          text not null default '';
alter table public.problems alter column problem_path  drop not null;
alter table public.problems alter column solution_path drop not null;
alter table public.problems drop constraint if exists problems_text_size;
alter table public.problems add constraint problems_text_size
  check (char_length(problem_text) <= 20000 and char_length(solution_text) <= 20000
         and char_length(link) <= 500);
-- Every problem needs a problem and a solution, as a photo or as text.
alter table public.problems drop constraint if exists problems_has_content;
alter table public.problems add constraint problems_has_content
  check ((problem_path is not null or problem_text <> '')
         and (solution_path is not null or solution_text <> ''));

alter table public.problems enable row level security;
drop policy if exists "own problems" on public.problems;
create policy "own problems" on public.problems
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Redo photos are deleted right after grading (never uploaded);
-- verdicts sync so streaks and stats follow the account.
create table if not exists public.attempts (
  id          uuid primary key,
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  problem_id  uuid not null references public.problems(id) on delete cascade,
  date        timestamptz not null,
  verdict     text not null check (verdict in ('correct','partial','incorrect','invalid')),
  feedback    text not null default ''
);
alter table public.attempts enable row level security;
drop policy if exists "own attempts" on public.attempts;
create policy "own attempts" on public.attempts
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- ── Photo storage with a per-user quota ──────────────────────────────────
-- Private bucket, JPEG only, 2 MB max per file. Paths: <user id>/<file>.jpg
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('problem-images', 'problem-images', false, 2097152, array['image/jpeg'])
on conflict (id) do update
  set public = false, file_size_limit = 2097152, allowed_mime_types = array['image/jpeg'];

create or replace function public.storage_used_bytes() returns bigint
language sql security definer set search_path = public, storage stable as $$
  select coalesce(sum((metadata ->> 'size')::bigint), 0)
  from storage.objects
  where bucket_id = 'problem-images'
    and (storage.foldername(name))[1] = auth.uid()::text
$$;
revoke all on function public.storage_used_bytes() from public, anon;
grant execute on function public.storage_used_bytes() to authenticated;

drop policy if exists "own images read" on storage.objects;
create policy "own images read" on storage.objects for select
  using (bucket_id = 'problem-images' and (storage.foldername(name))[1] = auth.uid()::text);

-- Uploads are refused once the user is at or over their allotment.
drop policy if exists "own images insert under quota" on storage.objects;
create policy "own images insert under quota" on storage.objects for insert
  with check (bucket_id = 'problem-images'
              and (storage.foldername(name))[1] = auth.uid()::text
              and public.storage_used_bytes() < public.quota_bytes());

drop policy if exists "own images delete" on storage.objects;
create policy "own images delete" on storage.objects for delete
  using (bucket_id = 'problem-images' and (storage.foldername(name))[1] = auth.uid()::text);

-- ── Account deletion (required by App Store guideline 5.1.1(v)) ───────────
-- The app deletes the user's photos first (Storage API), then calls this.
create or replace function public.delete_account() returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  delete from auth.users where id = auth.uid();
end $$;
revoke all on function public.delete_account() from public, anon;
grant execute on function public.delete_account() to authenticated;
