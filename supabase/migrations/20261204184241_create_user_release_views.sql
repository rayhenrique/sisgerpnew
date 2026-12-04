create table public.user_release_views (
  user_id uuid not null references auth.users(id) on delete cascade,
  version text not null check (
    length(version) <= 64 and version ~ '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
  ),
  confirmed_at timestamptz not null default now(),
  primary key (user_id, version)
);

alter table public.user_release_views enable row level security;

revoke all on public.user_release_views from public, anon, authenticated, service_role;
grant select on public.user_release_views to authenticated;
grant select (user_id, version), insert (user_id, version) on public.user_release_views to service_role;

create policy user_release_views_select_own
  on public.user_release_views
  for select to authenticated
  using ((select auth.uid()) = user_id);
