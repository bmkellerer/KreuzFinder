create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null,
  role text not null default 'user' check (role in ('user', 'admin')),
  created_at timestamptz not null default now()
);

create table if not exists public.conditions (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  color text not null check (color ~ '^#[0-9A-Fa-f]{6}$'),
  sort_order integer not null default 0
);

insert into public.conditions (name, color, sort_order)
values
  ('Sehr gut', '#2E7D32', 1),
  ('Gut', '#8BC34A', 2),
  ('Renovierungsbedürftig', '#F9A825', 3),
  ('Beschädigt', '#D32F2F', 4),
  ('Entfernt', '#757575', 5)
on conflict (name) do update
set color = excluded.color,
    sort_order = excluded.sort_order;

create table if not exists public.municipalities (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  district text not null default '',
  created_at timestamptz not null default now()
);

create unique index if not exists municipalities_name_lower_idx
  on public.municipalities (lower(name));

create table if not exists public.crosses (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text not null default '',
  type text not null,
  municipality text not null,
  municipality_id uuid references public.municipalities (id) on delete set null,
  condition_id uuid not null references public.conditions (id),
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  client_updated_at timestamptz not null default now(),
  revision bigint not null default 1 check (revision > 0),
  owner_id uuid not null references auth.users (id) on delete restrict,
  construction_year integer,
  material text,
  inscription text,
  caretaker text,
  last_renovated_at date,
  altitude double precision,
  gps_accuracy double precision,
  notes text not null default '',
  deleted_at timestamptz
);

create index if not exists crosses_municipality_idx
  on public.crosses (municipality);
create index if not exists crosses_municipality_id_idx
  on public.crosses (municipality_id);
create index if not exists crosses_condition_id_idx
  on public.crosses (condition_id);
create index if not exists crosses_owner_id_idx
  on public.crosses (owner_id);
create index if not exists crosses_updated_at_idx
  on public.crosses (updated_at);
create index if not exists crosses_client_updated_at_idx
  on public.crosses (client_updated_at);

comment on column public.crosses.updated_at is
  'Server timestamp set on every insert or update.';
comment on column public.crosses.client_updated_at is
  'Client edit timestamp used by the sync layer for latest-edit conflict resolution.';
comment on column public.crosses.revision is
  'Server-incremented row revision for sync change detection.';

create table if not exists public.photos (
  id uuid primary key default gen_random_uuid(),
  cross_id uuid not null references public.crosses (id) on delete cascade,
  storage_path text not null unique,
  caption text not null default '',
  created_at timestamptz not null default now(),
  sort_order integer not null default 0,
  is_primary boolean not null default false
);

create index if not exists photos_cross_id_sort_order_idx
  on public.photos (cross_id, sort_order);

create table if not exists public.documents (
  id uuid primary key default gen_random_uuid(),
  cross_id uuid not null references public.crosses (id) on delete cascade,
  storage_path text not null unique,
  file_name text not null,
  mime_type text not null,
  created_at timestamptz not null default now()
);

create index if not exists documents_cross_id_idx
  on public.documents (cross_id);

create table if not exists public.history_entries (
  id uuid primary key default gen_random_uuid(),
  cross_id uuid not null references public.crosses (id) on delete cascade,
  action text not null,
  old_value text,
  new_value text,
  actor_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists history_entries_cross_id_created_at_idx
  on public.history_entries (cross_id, created_at desc);

create or replace function public.set_cross_update_metadata()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := pg_catalog.clock_timestamp();
  if tg_op = 'INSERT' then
    new.revision := 1;
  else
    new.revision := old.revision + 1;
  end if;
  return new;
end;
$$;

drop trigger if exists crosses_set_update_metadata on public.crosses;
create trigger crosses_set_update_metadata
before insert or update on public.crosses
for each row execute function public.set_cross_update_metadata();

create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  profile_name text;
begin
  profile_name := coalesce(
    nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''),
    nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
    'Nutzer'
  );

  insert into public.profiles (id, full_name)
  values (new.id, profile_name);

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_auth_user();

insert into public.profiles (id, full_name)
select
  id,
  coalesce(
    nullif(btrim(raw_user_meta_data ->> 'full_name'), ''),
    nullif(split_part(coalesce(email, ''), '@', 1), ''),
    'Nutzer'
  )
from auth.users
on conflict (id) do nothing;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
set row_security = off
as $$
  select exists (
    select 1
    from public.profiles
    where id = (select auth.uid())
      and role = 'admin'
  );
$$;

create or replace function public.sync_cross(p_cross jsonb)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  incoming public.crosses%rowtype;
  existing public.crosses%rowtype;
begin
  incoming := pg_catalog.jsonb_populate_record(
    null::public.crosses,
    p_cross
  );
  if incoming.id is null or incoming.owner_id is null
      or incoming.client_updated_at is null then
    raise exception 'Cross id, owner and client timestamp are required.';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(incoming.id::text, 0)
  );

  select * into existing
  from public.crosses
  where id = incoming.id
  for update;

  if found then
    if incoming.client_updated_at > existing.client_updated_at then
      update public.crosses
      set title = incoming.title,
          description = incoming.description,
          type = incoming.type,
          municipality = incoming.municipality,
          municipality_id = incoming.municipality_id,
          condition_id = incoming.condition_id,
          latitude = incoming.latitude,
          longitude = incoming.longitude,
          client_updated_at = incoming.client_updated_at,
          construction_year = incoming.construction_year,
          material = incoming.material,
          inscription = incoming.inscription,
          caretaker = incoming.caretaker,
          last_renovated_at = incoming.last_renovated_at,
          altitude = incoming.altitude,
          gps_accuracy = incoming.gps_accuracy,
          notes = incoming.notes,
          deleted_at = incoming.deleted_at
      where id = incoming.id
      returning * into existing;
    end if;
    return pg_catalog.to_jsonb(existing);
  end if;

  insert into public.crosses (
    id,
    owner_id,
    title,
    description,
    type,
    municipality,
    municipality_id,
    condition_id,
    latitude,
    longitude,
    created_at,
    client_updated_at,
    construction_year,
    material,
    inscription,
    caretaker,
    last_renovated_at,
    altitude,
    gps_accuracy,
    notes,
    deleted_at
  )
  values (
    incoming.id,
    incoming.owner_id,
    incoming.title,
    incoming.description,
    incoming.type,
    incoming.municipality,
    incoming.municipality_id,
    incoming.condition_id,
    incoming.latitude,
    incoming.longitude,
    incoming.created_at,
    incoming.client_updated_at,
    incoming.construction_year,
    incoming.material,
    incoming.inscription,
    incoming.caretaker,
    incoming.last_renovated_at,
    incoming.altitude,
    incoming.gps_accuracy,
    incoming.notes,
    incoming.deleted_at
  )
  returning * into existing;

  return pg_catalog.to_jsonb(existing);
end;
$$;

revoke all on function public.handle_new_auth_user() from public, anon, authenticated;
revoke all on function public.set_cross_update_metadata() from public, anon, authenticated;
revoke all on function public.is_admin() from public, anon;
revoke all on function public.sync_cross(jsonb) from public, anon;
grant execute on function public.is_admin() to authenticated;
grant execute on function public.sync_cross(jsonb) to authenticated;

alter table public.profiles enable row level security;
alter table public.conditions enable row level security;
alter table public.municipalities enable row level security;
alter table public.crosses enable row level security;
alter table public.photos enable row level security;
alter table public.documents enable row level security;
alter table public.history_entries enable row level security;

revoke all on table
  public.profiles,
  public.conditions,
  public.municipalities,
  public.crosses,
  public.photos,
  public.documents,
  public.history_entries
from anon, authenticated;

grant select on public.profiles to authenticated;
grant select on public.conditions to authenticated;
grant select, insert, update, delete on public.municipalities to authenticated;

grant select on public.crosses to authenticated;
grant insert (
  id,
  owner_id,
  created_at,
  title,
  description,
  type,
  municipality,
  municipality_id,
  condition_id,
  latitude,
  longitude,
  client_updated_at,
  construction_year,
  material,
  inscription,
  caretaker,
  last_renovated_at,
  altitude,
  gps_accuracy,
  notes,
  deleted_at
) on public.crosses to authenticated;
grant update (
  title,
  description,
  type,
  municipality,
  municipality_id,
  condition_id,
  latitude,
  longitude,
  client_updated_at,
  construction_year,
  material,
  inscription,
  caretaker,
  last_renovated_at,
  altitude,
  gps_accuracy,
  notes,
  deleted_at
) on public.crosses to authenticated;

grant select, insert, delete on public.photos to authenticated;
grant update (storage_path, caption, sort_order, is_primary)
  on public.photos to authenticated;
grant select, insert, delete on public.documents to authenticated;
grant select, insert on public.history_entries to authenticated;

drop policy if exists profiles_read_authenticated on public.profiles;
create policy profiles_read_authenticated
on public.profiles for select to authenticated
using (true);

drop policy if exists conditions_read_authenticated on public.conditions;
create policy conditions_read_authenticated
on public.conditions for select to authenticated
using (true);

drop policy if exists municipalities_read_authenticated on public.municipalities;
create policy municipalities_read_authenticated
on public.municipalities for select to authenticated
using (true);

drop policy if exists municipalities_insert_authenticated on public.municipalities;
create policy municipalities_insert_authenticated
on public.municipalities for insert to authenticated
with check ((select auth.uid()) is not null);

drop policy if exists municipalities_update_admin on public.municipalities;
create policy municipalities_update_admin
on public.municipalities for update to authenticated
using ((select public.is_admin()))
with check ((select public.is_admin()));

drop policy if exists municipalities_delete_admin on public.municipalities;
create policy municipalities_delete_admin
on public.municipalities for delete to authenticated
using ((select public.is_admin()));

drop policy if exists crosses_read_authenticated on public.crosses;
create policy crosses_read_authenticated
on public.crosses for select to authenticated
using (true);

drop policy if exists crosses_insert_owner_or_admin on public.crosses;
create policy crosses_insert_owner_or_admin
on public.crosses for insert to authenticated
with check (
  owner_id = (select auth.uid())
  or (select public.is_admin())
);

drop policy if exists crosses_update_owner_or_admin on public.crosses;
create policy crosses_update_owner_or_admin
on public.crosses for update to authenticated
using (
  owner_id = (select auth.uid())
  or (select public.is_admin())
)
with check (
  owner_id = (select auth.uid())
  or (select public.is_admin())
);

drop policy if exists photos_read_authenticated on public.photos;
create policy photos_read_authenticated
on public.photos for select to authenticated
using (true);

drop policy if exists photos_insert_owner_or_admin on public.photos;
create policy photos_insert_owner_or_admin
on public.photos for insert to authenticated
with check (
  exists (
    select 1 from public.crosses
    where crosses.id = photos.cross_id
      and (
        crosses.owner_id = (select auth.uid())
        or (select public.is_admin())
      )
  )
);

drop policy if exists photos_update_owner_or_admin on public.photos;
create policy photos_update_owner_or_admin
on public.photos for update to authenticated
using (
  exists (
    select 1 from public.crosses
    where crosses.id = photos.cross_id
      and (
        crosses.owner_id = (select auth.uid())
        or (select public.is_admin())
      )
  )
)
with check (
  exists (
    select 1 from public.crosses
    where crosses.id = photos.cross_id
      and (
        crosses.owner_id = (select auth.uid())
        or (select public.is_admin())
      )
  )
);

drop policy if exists photos_delete_owner_or_admin on public.photos;
create policy photos_delete_owner_or_admin
on public.photos for delete to authenticated
using (
  exists (
    select 1 from public.crosses
    where crosses.id = photos.cross_id
      and (
        crosses.owner_id = (select auth.uid())
        or (select public.is_admin())
      )
  )
);

drop policy if exists documents_read_authenticated on public.documents;
create policy documents_read_authenticated
on public.documents for select to authenticated
using (true);

drop policy if exists documents_insert_owner_or_admin on public.documents;
create policy documents_insert_owner_or_admin
on public.documents for insert to authenticated
with check (
  exists (
    select 1 from public.crosses
    where crosses.id = documents.cross_id
      and (
        crosses.owner_id = (select auth.uid())
        or (select public.is_admin())
      )
  )
);

drop policy if exists documents_delete_owner_or_admin on public.documents;
create policy documents_delete_owner_or_admin
on public.documents for delete to authenticated
using (
  exists (
    select 1 from public.crosses
    where crosses.id = documents.cross_id
      and (
        crosses.owner_id = (select auth.uid())
        or (select public.is_admin())
      )
  )
);

drop policy if exists history_entries_read_authenticated on public.history_entries;
create policy history_entries_read_authenticated
on public.history_entries for select to authenticated
using (true);

drop policy if exists history_entries_insert_actor on public.history_entries;
create policy history_entries_insert_actor
on public.history_entries for insert to authenticated
with check (
  actor_id = (select auth.uid())
  and exists (
    select 1 from public.crosses
    where crosses.id = history_entries.cross_id
      and (
        crosses.owner_id = (select auth.uid())
        or (select public.is_admin())
      )
  )
);

insert into storage.buckets (id, name, public)
values ('cross-media', 'cross-media', false)
on conflict (id) do update
set public = false;

drop policy if exists cross_media_read_authenticated on storage.objects;
create policy cross_media_read_authenticated
on storage.objects for select to authenticated
using (bucket_id = 'cross-media');

drop policy if exists cross_media_insert_owner_or_admin on storage.objects;
create policy cross_media_insert_owner_or_admin
on storage.objects for insert to authenticated
with check (
  bucket_id = 'cross-media'
  and exists (
    select 1 from public.crosses
    where crosses.id::text = (storage.foldername(name))[1]
      and (
        crosses.owner_id = (select auth.uid())
        or (select public.is_admin())
      )
  )
);

drop policy if exists cross_media_update_owner_or_admin on storage.objects;
create policy cross_media_update_owner_or_admin
on storage.objects for update to authenticated
using (
  bucket_id = 'cross-media'
  and exists (
    select 1 from public.crosses
    where crosses.id::text = (storage.foldername(name))[1]
      and (
        crosses.owner_id = (select auth.uid())
        or (select public.is_admin())
      )
  )
)
with check (
  bucket_id = 'cross-media'
  and exists (
    select 1 from public.crosses
    where crosses.id::text = (storage.foldername(name))[1]
      and (
        crosses.owner_id = (select auth.uid())
        or (select public.is_admin())
      )
  )
);

drop policy if exists cross_media_delete_owner_or_admin on storage.objects;
create policy cross_media_delete_owner_or_admin
on storage.objects for delete to authenticated
using (
  bucket_id = 'cross-media'
  and exists (
    select 1 from public.crosses
    where crosses.id::text = (storage.foldername(name))[1]
      and (
        crosses.owner_id = (select auth.uid())
        or (select public.is_admin())
      )
  )
);
