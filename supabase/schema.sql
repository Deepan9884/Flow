-- =============================================================================
-- Flow cloud sync: Supabase schema
--
-- SETUP (once per Supabase project)
--   1. Create a project at https://supabase.com (free tier is fine).
--   2. Dashboard -> SQL Editor -> New query -> paste this whole file -> Run.
--   3. Dashboard -> Authentication -> Providers -> Email: keep it enabled.
--      For the simplest sign-up, turn OFF "Confirm email". If you leave it on,
--      you must click the confirmation link in your inbox before signing in.
--   4. Dashboard -> Project Settings -> API: copy the "Project URL" and the
--      "anon public" key. Paste both into Flow -> Settings -> Cloud sync on
--      every device. (The anon key is public by design; row-level security below
--      is what keeps each user's data private. Never use the service_role key.)
-- =============================================================================

-- One generic table holds every synced record (tasks, categories, projects...).
create table if not exists public.records (
  user_id    uuid        not null default auth.uid() references auth.users (id) on delete cascade,
  kind       text        not null,
  id         text        not null,
  data       jsonb,
  deleted    boolean     not null default false,
  updated_at timestamptz not null default now(),
  primary key (user_id, kind, id)
);

-- Pull cursor: clients ask for "everything changed since X".
create index if not exists records_user_updated_idx
  on public.records (user_id, updated_at);

-- updated_at is assigned by the server so device clock skew can never lose edits.
create or replace function public.flow_touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := clock_timestamp();
  return new;
end;
$$;

drop trigger if exists flow_records_touch on public.records;
create trigger flow_records_touch
  before insert or update on public.records
  for each row execute function public.flow_touch_updated_at();

-- Row-level security: a user can only ever see and change their own rows.
alter table public.records enable row level security;

drop policy if exists "records_select_own" on public.records;
create policy "records_select_own" on public.records
  for select using (user_id = auth.uid());

drop policy if exists "records_insert_own" on public.records;
create policy "records_insert_own" on public.records
  for insert with check (user_id = auth.uid());

drop policy if exists "records_update_own" on public.records;
create policy "records_update_own" on public.records
  for update using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "records_delete_own" on public.records;
create policy "records_delete_own" on public.records
  for delete using (user_id = auth.uid());

-- Realtime: lets the other device hear about changes immediately.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'records'
  ) then
    alter publication supabase_realtime add table public.records;
  end if;
end $$;

-- Optional housekeeping: remove deletion markers older than 180 days.
-- (Run manually, or schedule it with pg_cron.)
--   delete from public.records where deleted and updated_at < now() - interval '180 days';

-- -----------------------------------------------------------------------------
-- Media (task wallpapers, profile photo, custom sounds)
-- Private bucket; each user may only touch files under a folder named after
-- their own user id, e.g. "<user id>/123456789-photo.jpg".
-- -----------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit)
values ('media', 'media', false, 20971520) -- 20 MB per file
on conflict (id) do nothing;

drop policy if exists "media_select_own" on storage.objects;
create policy "media_select_own" on storage.objects
  for select using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "media_insert_own" on storage.objects;
create policy "media_insert_own" on storage.objects
  for insert with check (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "media_update_own" on storage.objects;
create policy "media_update_own" on storage.objects
  for update using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "media_delete_own" on storage.objects;
create policy "media_delete_own" on storage.objects
  for delete using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
