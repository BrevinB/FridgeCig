-- Restaurant guide: which places pour real Diet Coke ("allies") and which call it
-- Diet Coke but serve Diet Pepsi or a store cola ("imposters").
--
-- Two levels:
--   chains        a default for the whole chain (Taco Bell pours Pepsi), seeded by us.
--   places        a specific location, keyed by name + coordinates so iOS (Apple
--                 Maps) and Android (any provider) land on the same row.
--   place_reports one per user per place; a user changing their mind updates it.
--
-- Clients never read raw reports (that would expose who reported what). They
-- call the RPCs at the bottom, which return per-place counts only.

-- ---------------------------------------------------------------------------
-- What came out of the tap when you ordered a Diet Coke.
-- ---------------------------------------------------------------------------
create type public.diet_pour as enum ('dietCoke', 'dietPepsi', 'otherDiet', 'noDiet');

-- ---------------------------------------------------------------------------
-- Chains
-- ---------------------------------------------------------------------------
create table public.chains (
    id            text primary key check (id ~ '^[a-z0-9-]{2,40}$'),
    name          text not null,
    -- Lower-case names this chain goes by in map results ("mcdonald's", "mcdonalds").
    aliases       text[] not null default '{}',
    default_pour  public.diet_pour not null,
    note          text,
    updated_at    timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Places
-- ---------------------------------------------------------------------------
create table public.places (
    id              uuid primary key default gen_random_uuid(),
    name            text not null check (char_length(name) between 1 and 120),
    address         text check (char_length(address) <= 240),
    latitude        double precision not null check (latitude between -90 and 90),
    longitude       double precision not null check (longitude between -180 and 180),
    chain_id        text references public.chains(id) on delete set null,
    apple_place_id  text unique,
    google_place_id text unique,
    created_by      uuid references auth.users(id) on delete set null,
    created_at      timestamptz not null default now()
);
create index places_lat_lng on public.places (latitude, longitude);
create index places_name_trgm on public.places using gin (name extensions.gin_trgm_ops);

-- ---------------------------------------------------------------------------
-- Reports
-- ---------------------------------------------------------------------------
create table public.place_reports (
    place_id     uuid not null references public.places(id) on delete cascade,
    user_id      uuid not null references auth.users(id) on delete cascade,
    pour         public.diet_pour not null,
    -- The menu, screen or staff called it "Diet Coke".
    claimed_diet_coke boolean not null default false,
    note         text check (char_length(note) <= 280),
    created_at   timestamptz not null default now(),
    updated_at   timestamptz not null default now(),
    primary key (place_id, user_id)
);
create index place_reports_user on public.place_reports (user_id, updated_at desc);

alter table public.chains        enable row level security;
alter table public.places        enable row level security;
alter table public.place_reports enable row level security;

-- Chains and places are public reference data for signed-in (incl. anonymous) users.
create policy chains_read on public.chains for select to authenticated using (true);
create policy places_read on public.places for select to authenticated using (true);
-- Your own reports only; everyone else's arrive as counts via the RPCs.
create policy place_reports_read_own on public.place_reports for select to authenticated
    using (user_id = auth.uid());
create policy place_reports_delete_own on public.place_reports for delete to authenticated
    using (user_id = auth.uid());

revoke all on public.chains, public.places, public.place_reports from anon;
grant select on public.chains, public.places to authenticated;
grant select, delete on public.place_reports to authenticated;
-- Writes go through submit_place_report so places are de-duplicated.

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
-- Great-circle distance in metres.
create or replace function private.distance_m(lat1 double precision, lng1 double precision,
                                               lat2 double precision, lng2 double precision)
returns double precision language sql immutable set search_path = '' as $$
    select 2 * 6371000 * asin(sqrt(
        power(sin(radians(lat2 - lat1) / 2), 2)
        + cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)
    ));
$$;

-- Lower-case letters and digits only, so "McDonald’s" (curly apostrophe) = "mcdonalds".
create or replace function private.squash(p text) returns text
language sql immutable set search_path = '' as $$
    select regexp_replace(lower(coalesce(p, '')), '[^a-z0-9]', '', 'g');
$$;

-- "McDonald's #1234" → the mcdonalds chain, by name or alias prefix.
create or replace function private.match_chain(p_name text) returns text
language sql stable set search_path = '' as $$
    select c.id from public.chains c
    where private.squash(p_name) like private.squash(c.name) || '%'
       or exists (select 1 from unnest(c.aliases) a where private.squash(p_name) like private.squash(a) || '%')
    order by char_length(c.name) desc
    limit 1;
$$;

grant execute on function private.distance_m(double precision, double precision, double precision, double precision),
    private.squash(text), private.match_chain(text) to authenticated;
revoke execute on function private.distance_m(double precision, double precision, double precision, double precision),
    private.squash(text), private.match_chain(text) from public, anon;

-- ---------------------------------------------------------------------------
-- RPC: submit (or change) your report for a place, creating the place if needed.
-- A place matches an existing row by provider ID, or by a similar name within 120 m.
-- ---------------------------------------------------------------------------
create or replace function public.submit_place_report(
    p_name text,
    p_latitude double precision,
    p_longitude double precision,
    p_pour public.diet_pour,
    p_claimed_diet_coke boolean default false,
    p_address text default null,
    p_apple_place_id text default null,
    p_google_place_id text default null,
    p_note text default null
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
    v_user uuid := auth.uid();
    v_place uuid;
    v_recent int;
begin
    if v_user is null then
        raise exception 'not signed in' using errcode = '42501';
    end if;
    if char_length(coalesce(trim(p_name), '')) = 0 then
        raise exception 'name required' using errcode = '22023';
    end if;

    -- Light abuse limit: 40 new or changed reports a day per user.
    select count(*) into v_recent from public.place_reports
    where user_id = v_user and updated_at > now() - interval '1 day';
    if v_recent >= 40 then
        raise exception 'daily report limit reached' using errcode = '54000';
    end if;

    select id into v_place from public.places
    where (p_apple_place_id is not null and apple_place_id = p_apple_place_id)
       or (p_google_place_id is not null and google_place_id = p_google_place_id)
    limit 1;

    if v_place is null then
        select id into v_place from public.places
        where latitude between p_latitude - 0.0015 and p_latitude + 0.0015
          and longitude between p_longitude - 0.0020 and p_longitude + 0.0020
          and private.distance_m(latitude, longitude, p_latitude, p_longitude) < 120
          and extensions.similarity(lower(name), lower(p_name)) > 0.45
        order by private.distance_m(latitude, longitude, p_latitude, p_longitude)
        limit 1;
    end if;

    if v_place is null then
        insert into public.places (name, address, latitude, longitude, chain_id, apple_place_id, google_place_id, created_by)
        values (trim(p_name), p_address, p_latitude, p_longitude, private.match_chain(p_name),
                p_apple_place_id, p_google_place_id, v_user)
        returning id into v_place;
    else
        -- Fill in a provider ID the row didn't have yet.
        update public.places set
            apple_place_id = coalesce(apple_place_id, p_apple_place_id),
            google_place_id = coalesce(google_place_id, p_google_place_id)
        where id = v_place
          and ((apple_place_id is null and p_apple_place_id is not null
                and not exists (select 1 from public.places where apple_place_id = p_apple_place_id))
            or (google_place_id is null and p_google_place_id is not null
                and not exists (select 1 from public.places where google_place_id = p_google_place_id)));
    end if;

    insert into public.place_reports (place_id, user_id, pour, claimed_diet_coke, note)
    values (v_place, v_user, p_pour, p_claimed_diet_coke, nullif(trim(p_note), ''))
    on conflict (place_id, user_id) do update set
        pour = excluded.pour,
        claimed_diet_coke = excluded.claimed_diet_coke,
        note = excluded.note,
        updated_at = now();

    return v_place;
end $$;

-- ---------------------------------------------------------------------------
-- RPC: reported places near a point, with counts. Unreported places come from
-- the map provider on the client; their verdict falls back to the chain default.
-- ---------------------------------------------------------------------------
create or replace function public.nearby_places(
    p_latitude double precision,
    p_longitude double precision,
    p_radius_m double precision default 8000
) returns table (
    id uuid, name text, address text, latitude double precision, longitude double precision,
    chain_id text, chain_name text, chain_default public.diet_pour,
    diet_coke_count int, diet_pepsi_count int, other_diet_count int, no_diet_count int,
    imposter_count int, report_count int, last_report_at timestamptz,
    my_pour public.diet_pour, distance_m double precision
)
language sql stable security definer set search_path = '' as $$
    with box as (
        select least(p_radius_m, 50000) / 111000.0 as dlat,
               least(p_radius_m, 50000) / (111000.0 * greatest(cos(radians(p_latitude)), 0.05)) as dlng
    )
    select p.id, p.name, p.address, p.latitude, p.longitude,
           c.id, c.name, c.default_pour,
           count(*) filter (where r.pour = 'dietCoke')::int,
           count(*) filter (where r.pour = 'dietPepsi')::int,
           count(*) filter (where r.pour = 'otherDiet')::int,
           count(*) filter (where r.pour = 'noDiet')::int,
           count(*) filter (where r.claimed_diet_coke and r.pour in ('dietPepsi', 'otherDiet'))::int,
           count(r.user_id)::int,
           max(r.updated_at),
           (max(r.pour::text) filter (where r.user_id = auth.uid()))::public.diet_pour,
           private.distance_m(p.latitude, p.longitude, p_latitude, p_longitude)
    from public.places p
    cross join box
    left join public.chains c on c.id = p.chain_id
    left join public.place_reports r on r.place_id = p.id
    where auth.uid() is not null
      and p.latitude between p_latitude - box.dlat and p_latitude + box.dlat
      and p.longitude between p_longitude - box.dlng and p_longitude + box.dlng
    group by p.id, c.id
    having private.distance_m(p.latitude, p.longitude, p_latitude, p_longitude) <= least(p_radius_m, 50000)
    order by 17
    limit 300;
$$;

-- ---------------------------------------------------------------------------
-- RPC: the signed-in user's own reports, newest first (Pro "My reports").
-- ---------------------------------------------------------------------------
create or replace function public.my_place_reports()
returns table (place_id uuid, name text, address text, latitude double precision, longitude double precision,
               pour public.diet_pour, claimed_diet_coke boolean, note text, updated_at timestamptz)
language sql stable security invoker set search_path = '' as $$
    select p.id, p.name, p.address, p.latitude, p.longitude, r.pour, r.claimed_diet_coke, r.note, r.updated_at
    from public.place_reports r join public.places p on p.id = r.place_id
    where r.user_id = auth.uid()
    order by r.updated_at desc
    limit 500;
$$;

revoke execute on function public.submit_place_report(text, double precision, double precision, public.diet_pour, boolean, text, text, text, text),
    public.nearby_places(double precision, double precision, double precision),
    public.my_place_reports() from public, anon;
grant execute on function public.submit_place_report(text, double precision, double precision, public.diet_pour, boolean, text, text, text, text),
    public.nearby_places(double precision, double precision, double precision),
    public.my_place_reports() to authenticated;

-- ---------------------------------------------------------------------------
-- Chain defaults. Only chains with a well-known, nationwide fountain deal; local
-- reports override these for any single location. Review before relying on it.
-- ---------------------------------------------------------------------------
insert into public.chains (id, name, aliases, default_pour) values
    ('mcdonalds',     'McDonald''s',     '{}',                         'dietCoke'),
    ('chick-fil-a',   'Chick-fil-A',     '{}',                         'dietCoke'),
    ('wendys',        'Wendy''s',        '{}',                         'dietCoke'),
    ('burger-king',   'Burger King',     '{}',                         'dietCoke'),
    ('five-guys',     'Five Guys',       '{}',                         'dietCoke'),
    ('popeyes',       'Popeyes',         '{}',                         'dietCoke'),
    ('raising-canes', 'Raising Cane''s', '{}',                         'dietCoke'),
    ('in-n-out',      'In-N-Out',        '{}',                         'dietCoke'),
    ('whataburger',   'Whataburger',     '{}',                         'dietCoke'),
    ('dominos',       'Domino''s',       '{}',                         'dietCoke'),
    ('taco-bell',     'Taco Bell',       '{}',                         'dietPepsi'),
    ('kfc',           'KFC',             '{"kentucky fried chicken"}', 'dietPepsi'),
    ('pizza-hut',     'Pizza Hut',       '{}',                         'dietPepsi'),
    ('panera',        'Panera Bread',    '{Panera}',                   'dietPepsi')
on conflict (id) do nothing;
