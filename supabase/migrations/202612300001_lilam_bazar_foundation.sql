-- Additive foundation migration for Lilam Bazar. Existing objects are not
-- dropped or rewritten. Review existing objects before applying to a live DB.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '' check (char_length(full_name) <= 120),
  phone text check (phone is null or char_length(phone) <= 32),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.marketplace_roles (
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('moderator', 'admin', 'head_office', 'partner')),
  created_at timestamptz not null default now(),
  primary key (user_id, role)
);

create table if not exists public.marketplace_settings (
  setting_key text primary key,
  setting_value jsonb not null,
  updated_at timestamptz not null default now()
);

insert into public.marketplace_settings (setting_key, setting_value)
values ('daily_publish_limit', '5'::jsonb)
on conflict (setting_key) do nothing;

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id) on delete restrict,
  title text not null check (char_length(trim(title)) between 3 and 100),
  description text not null check (char_length(trim(description)) between 1 and 5000),
  location_name text not null default ''
    check (char_length(location_name) <= 160),
  price numeric(12, 2) not null check (price > 0),
  currency text not null default 'AFN' check (currency in ('AFN', 'USD')),
  category text not null check (category in ('Electronics', 'Home', 'Vehicles', 'Fashion', 'Other')),
  condition text not null check (condition in ('New', 'Used')),
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  photos text[] not null default '{}' check (cardinality(photos) <= 8),
  status text not null default 'draft' check (status in ('draft', 'published', 'hidden', 'removed')),
  verification_status text not null default 'none'
    check (verification_status in ('none', 'verified_by_lilam')),
  source text not null default 'seller' check (source in ('seller', 'lilam', 'partner')),
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'published' or cardinality(photos) > 0),
  check ((status = 'published') = (published_at is not null))
);
alter table public.products
  add column if not exists location_name text not null default '';

create index if not exists products_public_browse_idx
  on public.products (category, created_at desc)
  where status = 'published';
create index if not exists products_seller_idx
  on public.products (seller_id, updated_at desc);
create index if not exists products_price_idx
  on public.products (price)
  where status = 'published';
create index if not exists products_search_idx
  on public.products using gin (
    to_tsvector('simple', coalesce(title, '') || ' ' || coalesce(description, ''))
  );
create index if not exists marketplace_roles_user_idx
  on public.marketplace_roles (user_id, role);

create table if not exists public.product_publication_events (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null,
  seller_id uuid not null references public.profiles(id) on delete restrict,
  published_at timestamptz not null default now()
);
create index if not exists product_publication_events_seller_day_idx
  on public.product_publication_events (seller_id, published_at desc);

create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  buyer_id uuid not null references public.profiles(id) on delete restrict,
  seller_id uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_id, buyer_id),
  check (buyer_id <> seller_id)
);
create index if not exists conversations_buyer_idx
  on public.conversations (buyer_id, updated_at desc);
create index if not exists conversations_seller_idx
  on public.conversations (seller_id, updated_at desc);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete restrict,
  body text not null check (char_length(trim(body)) between 1 and 5000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists messages_conversation_idx
  on public.messages (conversation_id, created_at);

-- Future partner/auction domain: no ordinary-user write path is provided.
create table if not exists public.partners (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete restrict,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'paused', 'blocked', 'revoked')),
  contract_signed_at timestamptz,
  blue_verified boolean not null default false,
  auction_permission boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'approved' or contract_signed_at is not null),
  check (not auction_permission or
         (status = 'approved' and contract_signed_at is not null))
);

alter table public.products
  add column if not exists stock_partner_id uuid
    references public.partners(id) on delete restrict,
  add column if not exists stock_verified_at timestamptz;

create table if not exists public.partner_cities (
  partner_id uuid not null references public.partners(id) on delete cascade,
  city text not null check (char_length(trim(city)) between 1 and 120),
  approved_by uuid references public.profiles(id) on delete set null,
  approved_at timestamptz,
  primary key (partner_id, city)
);

create table if not exists public.auction_settings (
  setting_key text primary key,
  setting_value jsonb not null,
  updated_at timestamptz not null default now()
);
insert into public.auction_settings (setting_key, setting_value)
values
  ('commission_rate', '0.03'::jsonb),
  ('automatic_extension_seconds', '120'::jsonb)
on conflict (setting_key) do nothing;

create table if not exists public.auctions (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null unique references public.products(id) on delete restrict,
  host_type text not null check (host_type in ('lilam', 'partner')),
  partner_id uuid references public.partners(id) on delete restrict,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status text not null default 'draft'
    check (status in ('draft', 'scheduled', 'live', 'paused', 'completed', 'cancelled')),
  created_by uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at > starts_at),
  check ((host_type = 'partner') = (partner_id is not null))
);

create table if not exists public.auction_bids (
  id uuid primary key default gen_random_uuid(),
  auction_id uuid not null references public.auctions(id) on delete restrict,
  bidder_id uuid not null references public.profiles(id) on delete restrict,
  amount numeric(12, 2) not null check (amount > 0),
  created_at timestamptz not null default now()
);
create index if not exists auction_bids_auction_idx
  on public.auction_bids (auction_id, amount desc, created_at);

insert into public.profiles (id, full_name)
select u.id,
       coalesce(nullif(trim(u.raw_user_meta_data ->> 'full_name'), ''), '')
from auth.users u
on conflict (id) do nothing;

create or replace function public.lilam_bazar_touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create or replace function public.lilam_bazar_has_role(required_role text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.marketplace_roles r
    where r.user_id = (select auth.uid())
      and r.role = required_role
  );
$$;

create or replace function public.lilam_bazar_is_staff()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.lilam_bazar_has_role('admin')
      or public.lilam_bazar_has_role('moderator')
      or public.lilam_bazar_has_role('head_office');
$$;

create or replace function public.lilam_bazar_public_seller_profile(requested_user_id uuid)
returns table (id uuid, full_name text, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.full_name, p.created_at
  from public.profiles p
  where p.id = requested_user_id;
$$;

create or replace function public.lilam_bazar_is_approved_partner(target_partner uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.partners p
    where p.id = target_partner
      and p.user_id = (select auth.uid())
      and p.status = 'approved'
      and p.contract_signed_at is not null
      and p.auction_permission
  );
$$;

create or replace function public.lilam_bazar_create_profile_for_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists lilam_bazar_auth_user_profile on auth.users;
create trigger lilam_bazar_auth_user_profile
  after insert on auth.users
  for each row execute function public.lilam_bazar_create_profile_for_user();

create or replace function public.lilam_bazar_guard_product_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  is_staff boolean := public.lilam_bazar_is_staff();
  publish_limit integer;
  published_today integer;
begin
  if tg_op = 'INSERT' then
    if new.seller_id <> (select auth.uid()) and not is_staff then
      raise exception 'seller_id must match the authenticated user';
    end if;
    if not is_staff and (
      new.source <> 'seller' or new.verification_status <> 'none'
      or new.status not in ('draft', 'published')
    ) then
      raise exception 'users may only create seller drafts or listings';
    end if;
  else
    if new.id is distinct from old.id
       or new.seller_id is distinct from old.seller_id
       or new.created_at is distinct from old.created_at then
      raise exception 'product identity and ownership cannot be changed';
    end if;
    if new.verification_status is distinct from old.verification_status
       and not public.lilam_bazar_has_role('moderator') then
      raise exception 'only Lilam moderators may change verification status';
    end if;
    if new.source is distinct from old.source and not is_staff then
      raise exception 'only Lilam staff may change product source';
    end if;
    if not is_staff and old.status in ('hidden', 'removed') then
      raise exception 'a listing hidden or removed by Lilam staff cannot be edited';
    end if;
    if not is_staff and new.status not in ('draft', 'published') then
      raise exception 'only Lilam staff may hide or remove listings';
    end if;
  end if;

  if new.source = 'lilam' and
     (new.stock_partner_id is not null or new.stock_verified_at is null) then
    raise exception 'Lilam stock must be verified by staff';
  end if;
  if new.source = 'partner' and (
    new.stock_partner_id is null or new.stock_verified_at is null
    or not exists (
      select 1 from public.partners p
      where p.id = new.stock_partner_id
        and p.user_id = new.seller_id
        and p.status = 'approved'
        and p.contract_signed_at is not null
    )
  ) then
    raise exception 'partner stock requires an approved partner and staff verification';
  end if;
  if char_length(new.location_name) > 160
     or (new.status = 'published' and char_length(trim(new.location_name)) = 0) then
    raise exception 'published listings require a valid product area';
  end if;

  if tg_op = 'INSERT' then
    new.created_at := now();
  end if;
  if new.status = 'published' and
     (tg_op = 'INSERT' or old.status is distinct from 'published') then
    if cardinality(new.photos) = 0 then
      raise exception 'a published listing must have at least one photo';
    end if;
    if not is_staff then
      perform pg_advisory_xact_lock(hashtextextended(new.seller_id::text, 0));
      select (s.setting_value #>> '{}')::integer into publish_limit
      from public.marketplace_settings s
      where s.setting_key = 'daily_publish_limit';
      select count(*) into published_today
      from public.product_publication_events p
      where p.seller_id = new.seller_id
        and p.published_at >=
          (date_trunc('day', now() at time zone 'UTC') at time zone 'UTC');
      if published_today >= coalesce(publish_limit, 5) then
        raise exception 'daily published listing limit reached';
      end if;
    end if;
    new.published_at := now();
    insert into public.product_publication_events (product_id, seller_id)
    values (new.id, new.seller_id);
  elsif new.status <> 'published' then
    new.published_at := null;
  elsif new.status = 'published' and tg_op = 'UPDATE' then
    new.published_at := old.published_at;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists lilam_bazar_products_guard_write on public.products;
create trigger lilam_bazar_products_guard_write
  before insert or update on public.products
  for each row execute function public.lilam_bazar_guard_product_write();

create or replace function public.lilam_bazar_guard_product_stock_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if (new.stock_partner_id is not null or new.stock_verified_at is not null)
       and not public.lilam_bazar_is_staff() then
      raise exception 'only Lilam staff may attest product custody';
    end if;
  elsif (new.stock_partner_id is distinct from old.stock_partner_id
      or new.stock_verified_at is distinct from old.stock_verified_at)
      and not public.lilam_bazar_is_staff() then
    raise exception 'only Lilam staff may attest product custody';
  end if;
  return new;
end;
$$;
drop trigger if exists lilam_bazar_products_guard_stock_write on public.products;
create trigger lilam_bazar_products_guard_stock_write
  before insert or update on public.products
  for each row execute function public.lilam_bazar_guard_product_stock_write();

create or replace function public.lilam_bazar_guard_conversation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  actual_seller uuid;
  product_status text;
begin
  select p.seller_id, p.status into actual_seller, product_status
  from public.products p where p.id = new.product_id;
  if product_status <> 'published' then
    raise exception 'messages can only be started for published listings';
  end if;
  if new.seller_id <> actual_seller then
    raise exception 'conversation seller must own the listing';
  end if;
  if new.buyer_id <> (select auth.uid()) or new.buyer_id = new.seller_id then
    raise exception 'conversation buyer must be the authenticated user';
  end if;
  return new;
end;
$$;

drop trigger if exists lilam_bazar_conversations_guard on public.conversations;
create trigger lilam_bazar_conversations_guard
  before insert or update on public.conversations
  for each row execute function public.lilam_bazar_guard_conversation();

create or replace function public.lilam_bazar_guard_message_sender()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.sender_id <> (select auth.uid()) or not exists (
    select 1 from public.conversations c
    where c.id = new.conversation_id
      and (c.buyer_id = (select auth.uid()) or c.seller_id = (select auth.uid()))
  ) then
    raise exception 'sender must be a conversation participant';
  end if;
  return new;
end;
$$;

drop trigger if exists lilam_bazar_messages_guard_sender on public.messages;
create trigger lilam_bazar_messages_guard_sender
  before insert or update on public.messages
  for each row execute function public.lilam_bazar_guard_message_sender();

create or replace function public.lilam_bazar_set_daily_publish_limit(new_limit integer)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.lilam_bazar_has_role('admin') then
    raise exception 'administrator role required';
  end if;
  if new_limit < 1 or new_limit > 1000 then
    raise exception 'daily limit must be between 1 and 1000';
  end if;
  insert into public.marketplace_settings (setting_key, setting_value, updated_at)
  values ('daily_publish_limit', to_jsonb(new_limit), now())
  on conflict (setting_key) do update
  set setting_value = excluded.setting_value, updated_at = excluded.updated_at;
end;
$$;

create or replace function public.lilam_bazar_set_auction_commission(new_rate numeric)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not (public.lilam_bazar_has_role('admin')
       or public.lilam_bazar_has_role('head_office')) then
    raise exception 'Lilam staff role required';
  end if;
  if new_rate < 0 or new_rate > 1 then
    raise exception 'commission rate must be between zero and one';
  end if;
  insert into public.auction_settings (setting_key, setting_value, updated_at)
  values ('commission_rate', to_jsonb(new_rate), now())
  on conflict (setting_key) do update
  set setting_value = excluded.setting_value, updated_at = excluded.updated_at;
end;
$$;

create or replace function public.lilam_bazar_set_partner_commission(
  target_partner uuid,
  new_rate numeric
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.lilam_bazar_is_approved_partner(target_partner) then
    raise exception 'approved partner role required';
  end if;
  if new_rate < 0 or new_rate > 1 then
    raise exception 'commission rate must be between zero and one';
  end if;
  insert into public.auction_settings (setting_key, setting_value, updated_at)
  values ('partner_commission:' || target_partner::text, to_jsonb(new_rate), now())
  on conflict (setting_key) do update
  set setting_value = excluded.setting_value, updated_at = excluded.updated_at;
end;
$$;

create or replace function public.lilam_bazar_guard_auction_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  product_source text;
  product_status text;
  product_seller uuid;
  product_partner uuid;
  product_stock_verified timestamptz;
begin
  select p.source, p.status, p.seller_id, p.stock_partner_id, p.stock_verified_at
    into product_source, product_status, product_seller, product_partner,
         product_stock_verified
  from public.products p where p.id = new.product_id;
  if product_status not in ('draft', 'published') then
    raise exception 'auction product must be an active listing';
  end if;
  if new.host_type = 'lilam' then
    if not public.lilam_bazar_is_staff() or product_source <> 'lilam'
       or product_partner is not null or product_stock_verified is null then
      raise exception 'Lilam auction requires Lilam staff and Lilam-held stock';
    end if;
  elsif new.host_type = 'partner' then
    if not public.lilam_bazar_is_approved_partner(new.partner_id)
       or product_source <> 'partner'
       or product_partner is distinct from new.partner_id
       or product_stock_verified is null
       or not exists (
         select 1 from public.partners p
         where p.id = new.partner_id and p.user_id = product_seller
       ) then
      raise exception 'approved partner and partner-held stock required';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists lilam_bazar_auctions_guard_write on public.auctions;
create trigger lilam_bazar_auctions_guard_write
  before insert or update on public.auctions
  for each row execute function public.lilam_bazar_guard_auction_write();

create or replace function public.lilam_bazar_touch_conversation_on_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.conversations set updated_at = now()
  where id = new.conversation_id;
  return new;
end;
$$;
drop trigger if exists lilam_bazar_messages_touch_conversation on public.messages;
create trigger lilam_bazar_messages_touch_conversation
  after insert on public.messages
  for each row execute function public.lilam_bazar_touch_conversation_on_message();

drop trigger if exists lilam_bazar_profiles_touch_updated_at on public.profiles;
create trigger lilam_bazar_profiles_touch_updated_at
  before update on public.profiles
  for each row execute function public.lilam_bazar_touch_updated_at();
drop trigger if exists lilam_bazar_partners_touch_updated_at on public.partners;
create trigger lilam_bazar_partners_touch_updated_at
  before update on public.partners
  for each row execute function public.lilam_bazar_touch_updated_at();

alter table public.profiles enable row level security;
alter table public.marketplace_roles enable row level security;
alter table public.marketplace_settings enable row level security;
alter table public.products enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.partners enable row level security;
alter table public.partner_cities enable row level security;
alter table public.auction_settings enable row level security;
alter table public.auctions enable row level security;
alter table public.auction_bids enable row level security;
alter table public.product_publication_events enable row level security;

drop policy if exists "lilam_bazar_owners_read_profile" on public.profiles;
create policy "lilam_bazar_owners_read_profile"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()) or public.lilam_bazar_is_staff());
drop policy if exists "lilam_bazar_owners_update_profile" on public.profiles;
create policy "lilam_bazar_owners_update_profile"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

drop policy if exists "lilam_bazar_public_reads_products" on public.products;
create policy "lilam_bazar_public_reads_products"
  on public.products for select to anon, authenticated
  using (status = 'published' or seller_id = (select auth.uid())
         or public.lilam_bazar_is_staff());
drop policy if exists "lilam_bazar_users_create_listings" on public.products;
create policy "lilam_bazar_users_create_listings"
  on public.products for insert to authenticated
  with check (
    seller_id = (select auth.uid())
    and source = 'seller'
    and verification_status = 'none'
    and status in ('draft', 'published')
  );
drop policy if exists "lilam_bazar_staff_create_listings" on public.products;
create policy "lilam_bazar_staff_create_listings"
  on public.products for insert to authenticated
  with check (public.lilam_bazar_is_staff());
drop policy if exists "lilam_bazar_update_products" on public.products;
create policy "lilam_bazar_update_products"
  on public.products for update to authenticated
  using (seller_id = (select auth.uid()) or public.lilam_bazar_is_staff())
  with check (seller_id = (select auth.uid()) or public.lilam_bazar_is_staff());
drop policy if exists "lilam_bazar_delete_products" on public.products;
create policy "lilam_bazar_delete_products"
  on public.products for delete to authenticated
  using (seller_id = (select auth.uid()) or public.lilam_bazar_is_staff());

drop policy if exists "lilam_bazar_conversation_participants_read" on public.conversations;
create policy "lilam_bazar_conversation_participants_read"
  on public.conversations for select to authenticated
  using (buyer_id = (select auth.uid()) or seller_id = (select auth.uid()));
drop policy if exists "lilam_bazar_buyers_start_conversations" on public.conversations;
create policy "lilam_bazar_buyers_start_conversations"
  on public.conversations for insert to authenticated
  with check (buyer_id = (select auth.uid()));
drop policy if exists "lilam_bazar_participants_update_conversation" on public.conversations;

drop policy if exists "lilam_bazar_participants_read_messages" on public.messages;
create policy "lilam_bazar_participants_read_messages"
  on public.messages for select to authenticated
  using (exists (
    select 1 from public.conversations c
    where c.id = conversation_id
      and (c.buyer_id = (select auth.uid()) or c.seller_id = (select auth.uid()))
  ));
drop policy if exists "lilam_bazar_participants_send_messages" on public.messages;
create policy "lilam_bazar_participants_send_messages"
  on public.messages for insert to authenticated
  with check (sender_id = (select auth.uid()) and exists (
    select 1 from public.conversations c
    where c.id = conversation_id
      and (c.buyer_id = (select auth.uid()) or c.seller_id = (select auth.uid()))
  ));
drop policy if exists "lilam_bazar_participants_mark_messages_read" on public.messages;

drop policy if exists "lilam_bazar_partners_read" on public.partners;
create policy "lilam_bazar_partners_read"
  on public.partners for select to authenticated
  using (user_id = (select auth.uid()) or public.lilam_bazar_is_staff());
drop policy if exists "lilam_bazar_staff_manage_partners" on public.partners;
create policy "lilam_bazar_staff_manage_partners"
  on public.partners for all to authenticated
  using (public.lilam_bazar_has_role('head_office'))
  with check (public.lilam_bazar_has_role('head_office'));
drop policy if exists "lilam_bazar_partner_city_access" on public.partner_cities;
create policy "lilam_bazar_partner_city_access"
  on public.partner_cities for select to authenticated
  using (
    public.lilam_bazar_is_staff()
    or exists (
      select 1 from public.partners p
      where p.id = partner_id and p.user_id = (select auth.uid())
        and p.status = 'approved' and p.contract_signed_at is not null
    )
  );
drop policy if exists "lilam_bazar_staff_manage_partner_cities" on public.partner_cities;
create policy "lilam_bazar_staff_manage_partner_cities"
  on public.partner_cities for all to authenticated
  using (public.lilam_bazar_has_role('head_office'))
  with check (public.lilam_bazar_has_role('head_office'));

drop policy if exists "lilam_bazar_staff_read_auction_settings" on public.auction_settings;
create policy "lilam_bazar_staff_read_auction_settings"
  on public.auction_settings for select to authenticated
  using (public.lilam_bazar_is_staff());
drop policy if exists "lilam_bazar_auction_staff_partner_read" on public.auctions;
create policy "lilam_bazar_auction_staff_partner_read"
  on public.auctions for select to authenticated
  using (
    public.lilam_bazar_is_staff()
    or (host_type = 'partner' and public.lilam_bazar_is_approved_partner(partner_id))
  );
drop policy if exists "lilam_bazar_auction_staff_partner_manage" on public.auctions;
create policy "lilam_bazar_auction_staff_partner_manage"
  on public.auctions for all to authenticated
  using (
    public.lilam_bazar_is_staff()
    or (host_type = 'partner' and public.lilam_bazar_is_approved_partner(partner_id))
  )
  with check (
    public.lilam_bazar_is_staff()
    or (host_type = 'partner' and public.lilam_bazar_is_approved_partner(partner_id))
  );
drop policy if exists "lilam_bazar_auction_host_reads_bids" on public.auction_bids;
create policy "lilam_bazar_auction_host_reads_bids"
  on public.auction_bids for select to authenticated
  using (public.lilam_bazar_is_staff() or exists (
    select 1 from public.auctions a
    where a.id = auction_id
      and (a.host_type = 'partner'
           and public.lilam_bazar_is_approved_partner(a.partner_id))
  ));

-- Anonymous clients may view settings needed to show the publishing policy;
-- writes are available only through the guarded administrator RPC.
drop policy if exists "lilam_bazar_read_publish_settings" on public.marketplace_settings;
create policy "lilam_bazar_read_publish_settings"
  on public.marketplace_settings for select to anon, authenticated using (true);

revoke all on public.marketplace_roles from anon, authenticated;
revoke all on public.product_publication_events from anon, authenticated;
revoke all on public.auction_settings from anon, authenticated;
revoke all on public.marketplace_settings from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (full_name, phone) on public.profiles to authenticated;
grant select on public.products to anon, authenticated;
grant insert, update, delete on public.products to authenticated;
grant select, insert on public.conversations to authenticated;
grant select, insert on public.messages to authenticated;
grant select, insert, update, delete on public.partners to authenticated;
grant select, insert, update, delete on public.partner_cities to authenticated;
grant select, insert, update, delete on public.auctions to authenticated;
grant select on public.auction_bids to authenticated;
grant select on public.auction_settings to authenticated;
grant select on public.marketplace_settings to anon, authenticated;
grant execute on function public.lilam_bazar_has_role(text) to anon, authenticated;
grant execute on function public.lilam_bazar_is_staff() to anon, authenticated;
grant execute on function public.lilam_bazar_public_seller_profile(uuid) to anon, authenticated;
grant execute on function public.lilam_bazar_is_approved_partner(uuid) to authenticated;
grant execute on function public.lilam_bazar_set_daily_publish_limit(integer) to authenticated;
grant execute on function public.lilam_bazar_set_auction_commission(numeric) to authenticated;
grant execute on function public.lilam_bazar_set_partner_commission(uuid, numeric) to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'product-images',
  'product-images',
  true,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do nothing;

drop policy if exists "lilam_bazar_public_read_product_images" on storage.objects;
create policy "lilam_bazar_public_read_product_images"
  on storage.objects for select to anon, authenticated
  using (bucket_id = 'product-images');
drop policy if exists "lilam_bazar_users_upload_own_product_images" on storage.objects;
create policy "lilam_bazar_users_upload_own_product_images"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
drop policy if exists "lilam_bazar_users_update_own_product_images" on storage.objects;
create policy "lilam_bazar_users_update_own_product_images"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
drop policy if exists "lilam_bazar_users_delete_own_product_images" on storage.objects;
create policy "lilam_bazar_users_delete_own_product_images"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
