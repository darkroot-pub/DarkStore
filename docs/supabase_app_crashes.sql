-- Crash / low-memory reports sent by the store app (v23). Run once in the Supabase SQL editor.
create table if not exists public.app_crashes (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  kind text not null,            -- unclean_exit | native_exception
  message text,
  stack text,
  app_version text,
  device text,
  screen text,
  rss_mb int,                    -- memory the app was using
  uid text,
  extra jsonb
);
create index if not exists app_crashes_created_idx on public.app_crashes (created_at desc);
alter table public.app_crashes enable row level security;

drop policy if exists app_crashes_insert on public.app_crashes;
create policy app_crashes_insert on public.app_crashes
  for insert to anon, authenticated
  with check (length(coalesce(stack,'')) <= 12000 and length(coalesce(message,'')) <= 2000 and length(kind) <= 40);

drop policy if exists app_crashes_admin_read on public.app_crashes;
create policy app_crashes_admin_read on public.app_crashes
  for select to authenticated using (public.is_admin());

drop policy if exists app_crashes_admin_delete on public.app_crashes;
create policy app_crashes_admin_delete on public.app_crashes
  for delete to authenticated using (public.is_admin());

-- Read them:  select created_at, kind, device, app_version, screen, rss_mb, message from app_crashes order by created_at desc;
