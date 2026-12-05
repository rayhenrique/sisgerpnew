-- PostgreSQL descartável. Stubs do Supabase, sem serviços HTTP.
create role anon;
create role authenticated;
create role service_role bypassrls;
create role authenticator login noinherit;
grant authenticated, service_role to authenticator;
create schema auth;
create table auth.users (id uuid primary key, raw_user_meta_data jsonb);
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
grant usage on schema auth to anon, authenticated, service_role;
create schema storage;
create table storage.buckets (
  id text primary key, name text not null, public boolean,
  file_size_limit bigint, allowed_mime_types text[]
);
create table storage.objects (bucket_id text not null, name text not null);
alter table storage.objects enable row level security;
alter table storage.buckets enable row level security;
