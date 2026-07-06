-- =============================================================================
-- Simple Subscription Tracker — Supabase schema
-- =============================================================================
-- Paste this entire file into the Supabase SQL editor and run it. It is
-- idempotent where reasonable, so re-running it is safe.
--
-- SECURITY MODEL (read this!)
-- ---------------------------------------------------------------------------
-- * The iOS app ships ONLY the Supabase ANON (publishable) key. That key is
--   PUBLIC by design and safe to embed in a client because every table below
--   has Row Level Security (RLS) enabled. RLS — not the client — decides what
--   the anon role may read or write.
-- * The 'services' catalog is world-readable (SELECT to everyone) but writable
--   ONLY by admins (rows in public.admins). The anon role can NEVER write.
-- * The admin panel authenticates with Supabase Auth (email/password) and uses
--   the SAME anon key. Auth identifies the user; RLS checks membership in
--   public.admins before allowing any write.
-- * The service_role / secret key BYPASSES RLS entirely. NEVER embed it in the
--   app or the admin panel, and never expose it to a browser/device. Keep it
--   server-side only (or not at all for this project).
-- =============================================================================


-- 1) Extensions -------------------------------------------------------------
-- pg_trgm powers fuzzy / similarity search used by search_services().
create extension if not exists pg_trgm;


-- 2) services table ---------------------------------------------------------
-- Mirrors the snake_case JSON shape used by the bundled services.json catalog.
-- CatalogService in the iOS app decodes these columns via CodingKeys.
create table if not exists public.services (
  id              text primary key,
  name            text        not null,
  category        text        not null default 'other',
  icon_type       text        not null default 'remote',
  symbol_name     text,
  icon_url        text,
  brand_color_hex text        not null default '#5B6CFF',
  website_url     text,
  popular         boolean     not null default false,
  aliases         text[]      not null default '{}',
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);


-- 3) Indexes ----------------------------------------------------------------
-- Trigram GIN index makes ILIKE / similarity() queries on name fast.
create index if not exists services_name_trgm_idx
  on public.services using gin (name gin_trgm_ops);

-- Popular flag is used for ordering / featured listings.
create index if not exists services_popular_idx
  on public.services (popular);


-- 4) updated_at trigger -----------------------------------------------------
-- Keeps updated_at fresh on every UPDATE.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists services_set_updated_at on public.services;
create trigger services_set_updated_at
  before update on public.services
  for each row
  execute function public.set_updated_at();


-- 5) admins table -----------------------------------------------------------
-- One row per user allowed to modify the catalog. user_id references the
-- Supabase Auth user. Deleting the auth user cascades the admin row away.
create table if not exists public.admins (
  user_id    uuid        primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);


-- 6) Row Level Security -----------------------------------------------------
alter table public.services enable row level security;
alter table public.admins   enable row level security;

-- services: anyone (anon + authenticated) may read the catalog.
drop policy if exists services_select_all on public.services;
create policy services_select_all
  on public.services
  for select
  using (true);

-- services: only authenticated admins may INSERT / UPDATE / DELETE.
-- `for all` covers every write verb; both USING and WITH CHECK require the
-- caller to be present in public.admins. Anon is never authenticated, so it
-- can never satisfy this policy -> all anon writes are denied.
drop policy if exists services_admin_write on public.services;
create policy services_admin_write
  on public.services
  for all
  to authenticated
  using (
    exists (
      select 1 from public.admins a where a.user_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.admins a where a.user_id = auth.uid()
    )
  );

-- admins: a user may read only their own admin row (to check their own status).
-- There is intentionally NO insert/update/delete policy here: admin membership
-- is granted manually via the service-role/SQL editor (see comment at bottom),
-- never by the app or the anon role.
drop policy if exists admins_select_self on public.admins;
create policy admins_select_self
  on public.admins
  for select
  using (auth.uid() = user_id);


-- 7) search RPC -------------------------------------------------------------
-- Fuzzy catalog search callable by the app with the anon key. Matches against
-- name, id, and aliases; orders popular first, then trigram similarity, then
-- name. Returns at most 30 rows. SECURITY INVOKER + fixed search_path so it
-- runs with the caller's (RLS-restricted) privileges and a safe schema path.
create or replace function public.search_services(query text)
returns setof public.services
language sql
stable
security invoker
set search_path = public
as $$
  select *
  from public.services
  where query is null
     or query = ''
     or name ilike '%' || query || '%'
     or id   ilike '%' || query || '%'
     or exists (
          select 1 from unnest(aliases) a where a ilike '%' || query || '%'
        )
  order by
    popular desc,
    similarity(name, coalesce(query, '')) desc,
    name asc
  limit 30;
$$;

-- Let both the anon (app) and authenticated (admin panel) roles call it.
grant execute on function public.search_services(text) to anon, authenticated;


-- =============================================================================
-- ADMIN GRANTS — how to make a user an admin
-- ---------------------------------------------------------------------------
-- 1. Create the user in Supabase Auth (Authentication > Users), or have them
--    sign up via the admin panel.
-- 2. Find their UUID (Authentication > Users, or: select id, email from
--    auth.users;).
-- 3. Run, in the SQL editor (which runs with elevated privileges):
--
--        insert into public.admins (user_id)
--        values ('00000000-0000-0000-0000-000000000000');  -- the auth user uuid
--
-- To revoke admin access:
--
--        delete from public.admins
--        where user_id = '00000000-0000-0000-0000-000000000000';
--
-- REMINDER: the service_role key bypasses RLS entirely. Use it only in trusted
-- server contexts (or the SQL editor) — NEVER ship it in the iOS app or the
-- admin panel. The anon key is the only key those clients should ever hold.
-- =============================================================================
