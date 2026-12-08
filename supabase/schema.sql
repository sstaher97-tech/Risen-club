-- RISEN club — database schema with Row Level Security
-- Visitors (anon) can only INSERT. Only emails listed in public.admins can read/delete.

create extension if not exists pgcrypto;

create table if not exists public.admins (
  email text primary key check (email = lower(email))
);

create table if not exists public.members (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  contact text not null check (char_length(contact) between 5 and 100),
  level text check (char_length(level) <= 30),
  interests text[] not null default '{}' check (cardinality(interests) <= 10),
  motivation text check (char_length(motivation) <= 1000),
  status text not null default 'new' check (status in ('new','accepted','rejected')),
  created_at timestamptz not null default now()
);

create table if not exists public.registrations (
  id uuid primary key default gen_random_uuid(),
  event_id text not null check (event_id ~ '^[a-z0-9-]{2,40}$'),
  name text not null check (char_length(name) between 2 and 80),
  contact text not null check (char_length(contact) between 5 and 100),
  level text check (char_length(level) <= 30),
  status text not null default 'pending' check (status in ('pending','confirmed','cancelled')),
  created_at timestamptz not null default now(),
  unique (event_id, contact)
);

-- Is the signed-in user a club admin?
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admins a
    where a.email = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to authenticated;

-- Anti-spam: at most 3 submissions per contact per 10 min, 40 per table per minute
create or replace function public.rate_limit()
returns trigger language plpgsql security definer set search_path = public as $$
declare n int; g int;
begin
  -- server-controlled fields: visitors cannot set them
  new.created_at := now();
  if tg_table_name = 'members' then
    new.status := 'new';
    select count(*) into n from public.members where contact = new.contact and created_at > now() - interval '10 minutes';
    select count(*) into g from public.members where created_at > now() - interval '1 minute';
  else
    new.status := 'pending';
    select count(*) into n from public.registrations where contact = new.contact and created_at > now() - interval '10 minutes';
    select count(*) into g from public.registrations where created_at > now() - interval '1 minute';
  end if;
  if n >= 3 or g >= 40 then
    raise exception 'rate limit exceeded' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists members_rate on public.members;
create trigger members_rate before insert on public.members for each row execute function public.rate_limit();
drop trigger if exists registrations_rate on public.registrations;
create index if not exists members_contact_time on public.members (contact, created_at);
create index if not exists registrations_contact_time on public.registrations (contact, created_at);
revoke all on function public.rate_limit() from public, anon, authenticated;
create trigger registrations_rate before insert on public.registrations for each row execute function public.rate_limit();

alter table public.admins enable row level security;
alter table public.members enable row level security;
alter table public.registrations enable row level security;

-- Least privilege grants
revoke all on public.admins, public.members, public.registrations from anon, authenticated;
grant insert (name, contact, level, interests, motivation) on public.members to anon, authenticated;
grant insert (event_id, name, contact, level) on public.registrations to anon, authenticated;
grant select, delete on public.members, public.registrations to authenticated;
grant update (status) on public.members, public.registrations to authenticated;
grant select on public.admins to authenticated;

-- Policies
create policy "public can submit membership" on public.members for insert to anon, authenticated with check (true);
create policy "admins read members" on public.members for select to authenticated using (public.is_admin());
create policy "admins update members" on public.members for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admins delete members" on public.members for delete to authenticated using (public.is_admin());

create policy "public can register" on public.registrations for insert to anon, authenticated with check (true);
create policy "admins read registrations" on public.registrations for select to authenticated using (public.is_admin());
create policy "admins update registrations" on public.registrations for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admins delete registrations" on public.registrations for delete to authenticated using (public.is_admin());

create policy "admins see admin list" on public.admins for select to authenticated using (public.is_admin());

-- Add the club office emails here (lowercase):
insert into public.admins (email) values ('sstaher97@gmail.com') on conflict do nothing;

-- ===================================================================
-- Content management (events, achievements, gallery, videos, team)
-- Public reads published rows; only admins write. Media bucket: public read, admin write.
-- ===================================================================
create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9-]{2,40}$'),
  type text not null default 'نشاط' check (char_length(type) <= 40),
  title text not null check (char_length(title) between 2 and 160),
  description text check (char_length(description) <= 2000),
  starts_at timestamptz not null,
  end_time text check (char_length(end_time) <= 10),
  place text check (char_length(place) <= 160),
  seats int not null default 0 check (seats between 0 and 5000),
  modules jsonb not null default '[]'::jsonb,
  published boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.achievements (
  id uuid primary key default gen_random_uuid(),
  when_label text not null check (char_length(when_label) <= 60),
  happened_on date not null default current_date,
  title text not null check (char_length(title) between 2 and 200),
  items text[] not null default '{}' check (cardinality(items) <= 20),
  photos text[] not null default '{}' check (cardinality(photos) <= 12),
  published boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.gallery (
  id uuid primary key default gen_random_uuid(),
  src text not null check (char_length(src) <= 500),
  caption text check (char_length(caption) <= 200),
  tag text check (char_length(tag) <= 80),
  sort int not null default 0,
  published boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.videos (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 2 and 160),
  description text check (char_length(description) <= 600),
  url text not null check (url ~ '^https://' and char_length(url) <= 500),
  cover text check (char_length(cover) <= 500),
  sort int not null default 0,
  published boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.team (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  photo text check (char_length(photo) <= 500),
  sort int not null default 0,
  published boolean not null default true,
  created_at timestamptz not null default now()
);
do $$ declare t text; begin
  foreach t in array array['events','achievements','gallery','videos','team'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to anon, authenticated', t);
    execute format('grant insert, update, delete on public.%I to authenticated', t);
    execute format('create policy "public reads published %1$s" on public.%1$I for select to anon using (published)', t);
    execute format('create policy "signed-in reads %1$s" on public.%1$I for select to authenticated using (published or public.is_admin())', t);
    execute format('create policy "admins insert %1$s" on public.%1$I for insert to authenticated with check (public.is_admin())', t);
    execute format('create policy "admins update %1$s" on public.%1$I for update to authenticated using (public.is_admin()) with check (public.is_admin())', t);
    execute format('create policy "admins delete %1$s" on public.%1$I for delete to authenticated using (public.is_admin())', t);
  end loop;
end $$;
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('media', 'media', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
create policy "admins upload media" on storage.objects for insert to authenticated with check (bucket_id = 'media' and public.is_admin());
create policy "admins update media" on storage.objects for update to authenticated using (bucket_id = 'media' and public.is_admin()) with check (bucket_id = 'media' and public.is_admin());
create policy "admins delete media" on storage.objects for delete to authenticated using (bucket_id = 'media' and public.is_admin());
create policy "admins list media" on storage.objects for select to authenticated using (bucket_id = 'media' and public.is_admin());
