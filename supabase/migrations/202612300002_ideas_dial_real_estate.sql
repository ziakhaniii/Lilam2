-- Additive community, worker directory, contact visibility and real-estate
-- support. Existing marketplace data is preserved.

alter table public.profiles
  add column if not exists phone text;

create index if not exists profiles_phone_lookup_idx
  on public.profiles (phone)
  where phone is not null;

alter table public.products
  add column if not exists property_type text,
  add column if not exists property_transaction text;

alter table public.products
  drop constraint if exists products_category_check;
alter table public.products
  add constraint products_category_check
  check (category in (
    'Electronics', 'Home', 'Vehicles', 'Fashion', 'Other', 'Real Estate'
  )) not valid;
alter table public.products
  drop constraint if exists products_real_estate_details_check;
alter table public.products
  add constraint products_real_estate_details_check
  check (
    (category = 'Real Estate'
      and property_type is not null
      and property_transaction is not null
      and property_type in (
        'Land', 'Apartment', 'House', 'Commercial property'
      )
      and property_transaction in ('For sale', 'For rent'))
    or (category <> 'Real Estate'
      and property_type is null and property_transaction is null)
  ) not valid;

create table if not exists public.ideas (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(trim(body)) between 1 and 4000),
  is_hidden boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists ideas_public_created_idx
  on public.ideas (created_at desc) where not is_hidden;
create index if not exists ideas_author_idx
  on public.ideas (author_id, updated_at desc);

create table if not exists public.idea_comments (
  id uuid primary key default gen_random_uuid(),
  idea_id uuid not null references public.ideas(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(trim(body)) between 1 and 2000),
  is_hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists idea_comments_idea_created_idx
  on public.idea_comments (idea_id, created_at);

create table if not exists public.idea_likes (
  idea_id uuid not null references public.ideas(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (idea_id, user_id)
);

create table if not exists public.worker_directory (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  worker_name text not null check (char_length(trim(worker_name)) between 2 and 120),
  occupation text not null check (char_length(trim(occupation)) between 2 and 120),
  location text not null check (char_length(trim(location)) between 1 and 160),
  phone text not null check (phone ~ '^\+[1-9][0-9]{7,14}$'),
  is_hidden boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists worker_directory_public_search_idx
  on public.worker_directory (lower(occupation), lower(location))
  where not is_hidden;
create index if not exists worker_directory_owner_idx
  on public.worker_directory (user_id);

create or replace function public.lilam_bazar_public_seller_contact(
  requested_user_id uuid
)
returns table (id uuid, full_name text, phone text, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.full_name, p.phone, p.created_at
  from public.profiles p
  where p.id = requested_user_id;
$$;

create or replace function public.lilam_bazar_search_sellers(search_term text)
returns table (id uuid, full_name text, phone text)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.full_name, p.phone
  from public.profiles p
  where length(trim(search_term)) >= 2
    and p.full_name ilike '%' || trim(search_term) || '%'
  order by p.full_name
  limit 50;
$$;

create or replace function public.lilam_bazar_idea_feed()
returns table (
  id uuid,
  author_id uuid,
  author_name text,
  body text,
  created_at timestamptz,
  like_count bigint,
  liked_by_me boolean,
  is_hidden boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select i.id, i.author_id, p.full_name, i.body, i.created_at,
    count(l.user_id),
    coalesce(bool_or(l.user_id = (select auth.uid())), false),
    i.is_hidden
  from public.ideas i
  join public.profiles p on p.id = i.author_id
  left join public.idea_likes l on l.idea_id = i.id
  where not i.is_hidden or i.author_id = (select auth.uid())
    or public.lilam_bazar_is_staff()
  group by i.id, p.full_name
  order by i.created_at desc
  limit 100;
$$;

create or replace function public.lilam_bazar_idea_comments(target_idea uuid)
returns table (
  id uuid,
  author_id uuid,
  author_name text,
  body text,
  created_at timestamptz,
  is_hidden boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id, c.author_id, p.full_name, c.body, c.created_at, c.is_hidden
  from public.idea_comments c
  join public.profiles p on p.id = c.author_id
  join public.ideas i on i.id = c.idea_id
  where c.idea_id = target_idea
    and (not i.is_hidden or i.author_id = (select auth.uid())
      or public.lilam_bazar_is_staff())
    and (not c.is_hidden or c.author_id = (select auth.uid())
      or public.lilam_bazar_is_staff())
  order by c.created_at;
$$;

create or replace function public.lilam_bazar_guard_community_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.author_id <> (select auth.uid()) then
      raise exception 'author must be the authenticated user';
    end if;
  else
    if new.id is distinct from old.id
       or new.author_id is distinct from old.author_id
       or new.created_at is distinct from old.created_at then
      raise exception 'community item identity and ownership are immutable';
    end if;
    if new.is_hidden is distinct from old.is_hidden
       and not public.lilam_bazar_is_staff() then
      raise exception 'only Lilam staff may moderate community content';
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists lilam_bazar_ideas_guard_write on public.ideas;
create trigger lilam_bazar_ideas_guard_write
  before insert or update on public.ideas
  for each row execute function public.lilam_bazar_guard_community_write();

create or replace function public.lilam_bazar_guard_comment_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.author_id <> (select auth.uid()) then
      raise exception 'comment author must be the authenticated user';
    end if;
  else
    if new.id is distinct from old.id
       or new.author_id is distinct from old.author_id
       or new.idea_id is distinct from old.idea_id
       or new.created_at is distinct from old.created_at then
      raise exception 'comment identity and ownership are immutable';
    end if;
    if new.is_hidden is distinct from old.is_hidden
       and not public.lilam_bazar_is_staff() then
      raise exception 'only Lilam staff may moderate comments';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists lilam_bazar_comments_guard_write on public.idea_comments;
create trigger lilam_bazar_comments_guard_write
  before insert or update on public.idea_comments
  for each row execute function public.lilam_bazar_guard_comment_write();

create or replace function public.lilam_bazar_guard_worker_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.user_id <> (select auth.uid()) then
      raise exception 'worker entry must belong to the authenticated user';
    end if;
  else
    if new.id is distinct from old.id
       or new.user_id is distinct from old.user_id
       or new.created_at is distinct from old.created_at then
      raise exception 'worker entry identity and ownership are immutable';
    end if;
    if new.is_hidden is distinct from old.is_hidden
       and not public.lilam_bazar_is_staff() then
      raise exception 'only Lilam staff may moderate worker entries';
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists lilam_bazar_workers_guard_write on public.worker_directory;
create trigger lilam_bazar_workers_guard_write
  before insert or update on public.worker_directory
  for each row execute function public.lilam_bazar_guard_worker_write();

alter table public.ideas enable row level security;
alter table public.idea_comments enable row level security;
alter table public.idea_likes enable row level security;
alter table public.worker_directory enable row level security;

drop policy if exists lilam_bazar_ideas_public_read on public.ideas;
create policy lilam_bazar_ideas_public_read on public.ideas
  for select to anon, authenticated
  using (not is_hidden or author_id = (select auth.uid())
         or public.lilam_bazar_is_staff());
drop policy if exists lilam_bazar_ideas_author_insert on public.ideas;
create policy lilam_bazar_ideas_author_insert on public.ideas
  for insert to authenticated
  with check (author_id = (select auth.uid()));
drop policy if exists lilam_bazar_ideas_owner_or_staff_update on public.ideas;
create policy lilam_bazar_ideas_owner_or_staff_update on public.ideas
  for update to authenticated
  using (author_id = (select auth.uid()) or public.lilam_bazar_is_staff())
  with check (author_id = (select auth.uid()) or public.lilam_bazar_is_staff());
drop policy if exists lilam_bazar_ideas_owner_or_staff_delete on public.ideas;
create policy lilam_bazar_ideas_owner_or_staff_delete on public.ideas
  for delete to authenticated
  using (author_id = (select auth.uid()) or public.lilam_bazar_is_staff());

drop policy if exists lilam_bazar_comments_visible_read on public.idea_comments;
create policy lilam_bazar_comments_visible_read on public.idea_comments
  for select to anon, authenticated
  using (
    (not is_hidden or author_id = (select auth.uid())
      or public.lilam_bazar_is_staff())
    and exists (
      select 1 from public.ideas i
      where i.id = idea_id and
        (not i.is_hidden or i.author_id = (select auth.uid())
          or public.lilam_bazar_is_staff())
    )
  );
drop policy if exists lilam_bazar_comments_authenticated_insert on public.idea_comments;
create policy lilam_bazar_comments_authenticated_insert on public.idea_comments
  for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and exists (select 1 from public.ideas i
      where i.id = idea_id and not i.is_hidden)
  );
drop policy if exists lilam_bazar_comments_owner_or_staff_update on public.idea_comments;
create policy lilam_bazar_comments_owner_or_staff_update on public.idea_comments
  for update to authenticated
  using (author_id = (select auth.uid()) or public.lilam_bazar_is_staff())
  with check (author_id = (select auth.uid()) or public.lilam_bazar_is_staff());
drop policy if exists lilam_bazar_comments_owner_or_staff_delete on public.idea_comments;
create policy lilam_bazar_comments_owner_or_staff_delete on public.idea_comments
  for delete to authenticated
  using (author_id = (select auth.uid()) or public.lilam_bazar_is_staff());

drop policy if exists lilam_bazar_idea_likes_read on public.idea_likes;
create policy lilam_bazar_idea_likes_read on public.idea_likes
  for select to anon, authenticated using (true);
drop policy if exists lilam_bazar_idea_likes_owner_insert on public.idea_likes;
create policy lilam_bazar_idea_likes_owner_insert on public.idea_likes
  for insert to authenticated
  with check (user_id = (select auth.uid()) and exists (
    select 1 from public.ideas i where i.id = idea_id and not i.is_hidden
  ));
drop policy if exists lilam_bazar_idea_likes_owner_delete on public.idea_likes;
create policy lilam_bazar_idea_likes_owner_delete on public.idea_likes
  for delete to authenticated using (user_id = (select auth.uid()));

drop policy if exists lilam_bazar_workers_public_read on public.worker_directory;
create policy lilam_bazar_workers_public_read on public.worker_directory
  for select to anon, authenticated
  using (not is_hidden or user_id = (select auth.uid())
         or public.lilam_bazar_is_staff());
drop policy if exists lilam_bazar_workers_owner_insert on public.worker_directory;
create policy lilam_bazar_workers_owner_insert on public.worker_directory
  for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists lilam_bazar_workers_owner_or_staff_update on public.worker_directory;
create policy lilam_bazar_workers_owner_or_staff_update on public.worker_directory
  for update to authenticated
  using (user_id = (select auth.uid()) or public.lilam_bazar_is_staff())
  with check (user_id = (select auth.uid()) or public.lilam_bazar_is_staff());
drop policy if exists lilam_bazar_workers_owner_or_staff_delete on public.worker_directory;
create policy lilam_bazar_workers_owner_or_staff_delete on public.worker_directory
  for delete to authenticated
  using (user_id = (select auth.uid()) or public.lilam_bazar_is_staff());

grant select on public.ideas, public.idea_comments, public.idea_likes,
  public.worker_directory to anon, authenticated;
grant insert, update, delete on public.ideas, public.idea_comments,
  public.worker_directory to authenticated;
grant insert, delete on public.idea_likes to authenticated;
grant update (phone) on public.profiles to authenticated;
grant execute on function public.lilam_bazar_public_seller_contact(uuid)
  to anon, authenticated;
grant execute on function public.lilam_bazar_search_sellers(text)
  to anon, authenticated;
grant execute on function public.lilam_bazar_idea_feed()
  to anon, authenticated;
grant execute on function public.lilam_bazar_idea_comments(uuid)
  to anon, authenticated;
revoke select on public.idea_likes from anon, authenticated;

create or replace function public.lilam_bazar_create_profile_for_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  metadata_phone text := nullif(
    regexp_replace(
      coalesce(new.raw_user_meta_data ->> 'phone', ''),
      '[[:space:]().-]', '', 'g'
    ),
    ''
  );
begin
  if metadata_phone !~ '^\+[1-9][0-9]{7,14}$' then
    metadata_phone := null;
  end if;
  insert into public.profiles (id, full_name, phone)
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), ''),
    metadata_phone
  )
  on conflict (id) do update
  set full_name = excluded.full_name,
      phone = coalesce(excluded.phone, public.profiles.phone);
  return new;
end;
$$;

create or replace function public.lilam_bazar_guard_profile_phone()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    if new.phone is not distinct from old.phone then
      return new;
    end if;
  end if;
  if new.phone is not null and new.phone !~ '^\+[1-9][0-9]{7,14}$' then
    raise exception 'phone must use international E.164 format';
  end if;
  if new.phone is not null then
    perform pg_advisory_xact_lock(hashtextextended(new.phone, 0));
    if exists (
      select 1 from public.profiles p
      where p.phone = new.phone and p.id <> new.id
    ) then
      raise exception 'phone number is already in use';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists lilam_bazar_profiles_guard_phone on public.profiles;
create trigger lilam_bazar_profiles_guard_phone
  before insert or update on public.profiles
  for each row execute function public.lilam_bazar_guard_profile_phone();
