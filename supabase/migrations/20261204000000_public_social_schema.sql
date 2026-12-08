-- FridgeCig public/social data, replacing the CloudKit public database.
-- Scope: identity, profiles (incl. leaderboard summary stats), friends, activity
-- feed, cheers, content reports, photos. Private drink history is NOT here: it
-- stays in iCloud on iOS and on-device (+ Android backup) on Android.
--
-- Every user is a Supabase anonymous auth user (no sign-in screen). auth.uid()
-- is the identity; legacy CloudKit user IDs are kept for the migration claim.

create extension if not exists pg_trgm with schema extensions;

-- ---------------------------------------------------------------------------
-- Profiles (CloudKit UserIdentity + UserProfile, merged)
-- ---------------------------------------------------------------------------
create table public.profiles (
    id                       uuid primary key references auth.users(id) on delete cascade,
    display_name             text not null check (char_length(display_name) between 1 and 40),
    friend_code              text not null unique check (friend_code ~ '^[A-Z0-9]{6,10}$'),
    username                 text unique check (username ~ '^[a-z0-9_]{3,20}$'),
    is_public                boolean not null default true,
    platform                 text not null default 'ios' check (platform in ('ios', 'android')),

    -- Leaderboard summary, written by the owning app after each change.
    current_streak           int    not null default 0 check (current_streak >= 0),
    weekly_drinks            int    not null default 0 check (weekly_drinks >= 0),
    weekly_ounces            double precision not null default 0 check (weekly_ounces >= 0),
    monthly_drinks           int    not null default 0 check (monthly_drinks >= 0),
    monthly_ounces           double precision not null default 0 check (monthly_ounces >= 0),
    all_time_drinks          int    not null default 0 check (all_time_drinks >= 0),
    all_time_ounces          double precision not null default 0 check (all_time_ounces >= 0),
    entry_count              int    not null default 0,
    average_ounces_per_entry double precision not null default 0,
    stats_updated_at         timestamptz not null default now(),

    -- Anti-abuse flags from the client-side EntryValidator pattern check.
    is_suspicious            boolean not null default false,
    suspicious_flags         text[]  not null default '{}',

    is_premium               boolean not null default false,
    share_photos_globally    boolean not null default false,
    earned_badge_ids         text[]  not null default '{}',
    profile_photo_path       text,
    profile_emoji            text check (char_length(profile_emoji) <= 8),

    -- Migration: the CloudKit-era userID (UUID string) this profile claimed.
    legacy_cloudkit_user_id  text unique,

    created_at               timestamptz not null default now(),
    updated_at               timestamptz not null default now()
);

create index profiles_display_name_trgm on public.profiles using gin (display_name extensions.gin_trgm_ops);
create index profiles_weekly on public.profiles (weekly_drinks desc) where is_public and not is_suspicious;
create index profiles_monthly on public.profiles (monthly_drinks desc) where is_public and not is_suspicious;
create index profiles_all_time on public.profiles (all_time_drinks desc) where is_public and not is_suspicious;
create index profiles_streak on public.profiles (current_streak desc) where is_public and not is_suspicious;

-- ---------------------------------------------------------------------------
-- Friend connections
-- ---------------------------------------------------------------------------
create type public.friend_status as enum ('pending', 'accepted', 'blocked');

create table public.friend_connections (
    id            uuid primary key default gen_random_uuid(),
    requester_id  uuid not null references public.profiles(id) on delete cascade,
    target_id     uuid not null references public.profiles(id) on delete cascade,
    status        public.friend_status not null default 'pending',
    created_at    timestamptz not null default now(),
    accepted_at   timestamptz,
    blocked_by    uuid references public.profiles(id) on delete cascade,
    check (requester_id <> target_id),
    check ((status = 'blocked') = (blocked_by is not null))
);
-- One connection per pair, whichever direction it was made in.
create unique index friend_pair on public.friend_connections (least(requester_id, target_id), greatest(requester_id, target_id));
create index friend_target on public.friend_connections (target_id, status);

create or replace function public.are_friends(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
    select exists (
        select 1 from friend_connections
        where status = 'accepted'
          and ((requester_id = a and target_id = b) or (requester_id = b and target_id = a))
    );
$$;

create or replace function public.is_blocked(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
    select exists (
        select 1 from friend_connections
        where status = 'blocked'
          and ((requester_id = a and target_id = b) or (requester_id = b and target_id = a))
    );
$$;

-- ---------------------------------------------------------------------------
-- Activity feed (badge unlocks, streak milestones, drink logs)
-- ---------------------------------------------------------------------------
create type public.activity_type as enum ('badgeUnlock', 'streakMilestone', 'drinkLog');
create type public.post_visibility as enum ('Only Me', 'Friends', 'Public');

create table public.activities (
    id               uuid primary key default gen_random_uuid(),
    user_id          uuid not null references public.profiles(id) on delete cascade,
    type             public.activity_type not null,
    visibility       public.post_visibility not null default 'Friends',
    is_global_photo  boolean not null default false,
    -- ActivityPayload as JSON (badgeID/title/icon/rarity, streakDays, drinkType,
    -- note, rating, ounces, specialEdition, brand, stateCode, drinkEntryID).
    payload          jsonb not null default '{}',
    photo_path       text,
    created_at       timestamptz not null default now()
);
create index activities_user_time on public.activities (user_id, created_at desc);
create index activities_global on public.activities (created_at desc) where is_global_photo;

create table public.cheers (
    activity_id uuid not null references public.activities(id) on delete cascade,
    user_id     uuid not null references public.profiles(id) on delete cascade,
    created_at  timestamptz not null default now(),
    primary key (activity_id, user_id)
);

-- ---------------------------------------------------------------------------
-- Content reports
-- ---------------------------------------------------------------------------
create type public.report_reason as enum ('inappropriate', 'spam', 'offensive', 'other');
create type public.report_status as enum ('pending', 'reviewed', 'dismissed', 'actioned');

create table public.content_reports (
    id                    uuid primary key default gen_random_uuid(),
    reported_activity_id  uuid references public.activities(id) on delete set null,
    reported_user_id      uuid not null references public.profiles(id) on delete cascade,
    reporter_user_id      uuid not null references public.profiles(id) on delete cascade,
    reason                public.report_reason not null,
    details               text check (char_length(details) <= 500),
    status                public.report_status not null default 'pending',
    created_at            timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Push tokens (APNs / FCM) for friend activity notifications
-- ---------------------------------------------------------------------------
create table public.push_tokens (
    token       text primary key,
    user_id     uuid not null references public.profiles(id) on delete cascade,
    platform    text not null check (platform in ('apns', 'fcm')),
    updated_at  timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Row-level security
-- ---------------------------------------------------------------------------
alter table public.profiles          enable row level security;
alter table public.friend_connections enable row level security;
alter table public.activities        enable row level security;
alter table public.cheers            enable row level security;
alter table public.content_reports   enable row level security;
alter table public.push_tokens       enable row level security;

-- Profiles: anyone signed in can read public, non-blocked profiles (search by
-- friend code / leaderboards); friends can read each other even if private.
create policy profiles_read on public.profiles for select to authenticated using (
    id = auth.uid()
    or ((is_public or public.are_friends(id, auth.uid())) and not public.is_blocked(id, auth.uid()))
);
create policy profiles_insert on public.profiles for insert to authenticated with check (id = auth.uid());
create policy profiles_update on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
create policy profiles_delete on public.profiles for delete to authenticated using (id = auth.uid());

-- Clients may not set the migration claim or premium flag themselves; the
-- service role (edge functions / RevenueCat webhook) owns those.
create or replace function public.protect_profile_columns() returns trigger
language plpgsql as $$
begin
    if auth.role() = 'authenticated' then
        if tg_op = 'INSERT' then
            new.legacy_cloudkit_user_id := null;
            new.is_premium := false;
        else
            new.legacy_cloudkit_user_id := old.legacy_cloudkit_user_id;
            new.is_premium := old.is_premium;
        end if;
    end if;
    new.updated_at := now();
    return new;
end $$;
create trigger profiles_protect before insert or update on public.profiles
    for each row execute function public.protect_profile_columns();

-- Friend connections: visible to both sides. Only the requester creates; only
-- the target accepts; either side can delete (unfriend / decline) or block.
create policy friends_read on public.friend_connections for select to authenticated
    using (auth.uid() in (requester_id, target_id));
create policy friends_insert on public.friend_connections for insert to authenticated
    with check (requester_id = auth.uid() and status = 'pending');
create policy friends_update on public.friend_connections for update to authenticated
    using (auth.uid() in (requester_id, target_id) and (status <> 'blocked' or blocked_by = auth.uid()))
    with check (
        (status = 'accepted' and target_id = auth.uid())
        or (status = 'blocked' and blocked_by = auth.uid())
    );
-- Either side can unfriend/decline; only the blocker can lift a block.
create policy friends_delete on public.friend_connections for delete to authenticated
    using (auth.uid() in (requester_id, target_id) and (status <> 'blocked' or blocked_by = auth.uid()));

-- The update policy checks the new row, so without this the target of a request
-- could rewrite requester_id and "accept" a friendship for someone else.
create or replace function public.freeze_friend_pair() returns trigger
language plpgsql as $$
begin
    if new.requester_id <> old.requester_id or new.target_id <> old.target_id then
        raise exception 'friend connection endpoints are immutable';
    end if;
    -- Accepting is only valid from a pending request; a block can't be turned into a friendship.
    if new.status = 'accepted' and old.status <> 'accepted' then
        if old.status <> 'pending' then
            raise exception 'only pending requests can be accepted';
        end if;
        new.accepted_at := now();
    end if;
    if new.status <> 'blocked' then
        new.blocked_by := null;
    end if;
    return new;
end $$;
create trigger friend_connections_freeze before update on public.friend_connections
    for each row execute function public.freeze_friend_pair();

-- Activities: own always; friends for Friends/Public; everyone for global photos.
create policy activities_read on public.activities for select to authenticated using (
    user_id = auth.uid()
    or (not public.is_blocked(user_id, auth.uid()) and (
        (visibility in ('Friends', 'Public') and public.are_friends(user_id, auth.uid()))
        or (visibility = 'Public' and is_global_photo)
    ))
);
-- photo_path must be in the poster's own folder, or a post could point at someone
-- else's private photo and make it readable via the storage policy below.
create policy activities_write on public.activities for insert to authenticated with check (
    user_id = auth.uid()
    and (photo_path is null or photo_path like auth.uid()::text || '/%')
);
create policy activities_delete on public.activities for delete to authenticated using (user_id = auth.uid());

create policy cheers_read on public.cheers for select to authenticated using (
    exists (select 1 from public.activities a where a.id = activity_id)  -- inherits activity visibility
);
create policy cheers_write on public.cheers for insert to authenticated with check (
    user_id = auth.uid() and exists (select 1 from public.activities a where a.id = activity_id)
);
create policy cheers_delete on public.cheers for delete to authenticated using (user_id = auth.uid());

-- Reports: write-only for clients; reviewed with the service role.
create policy reports_insert on public.content_reports for insert to authenticated with check (reporter_user_id = auth.uid());

create policy push_tokens_own on public.push_tokens for all to authenticated
    using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------------------------------------------------------------------------
-- Leaderboard: friends + self, one call per period.
-- ---------------------------------------------------------------------------
create or replace function public.friends_leaderboard(period text)
returns table (id uuid, display_name text, profile_emoji text, profile_photo_path text, value double precision, is_me boolean)
language sql stable security invoker set search_path = public as $$
    select p.id, p.display_name, p.profile_emoji, p.profile_photo_path,
           case period
               when 'weekly'  then p.weekly_drinks::double precision
               when 'monthly' then p.monthly_drinks::double precision
               when 'allTime' then p.all_time_drinks::double precision
               when 'streak'  then p.current_streak::double precision
               when 'weeklyOunces' then p.weekly_ounces
               else p.all_time_ounces
           end as value,
           p.id = auth.uid()
    from profiles p
    where (p.id = auth.uid() or public.are_friends(p.id, auth.uid())) and not p.is_suspicious
    order by value desc
    limit 100;
$$;

-- ---------------------------------------------------------------------------
-- Storage: photos (profile + activity). Path convention: <user_id>/<file>.jpg
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public) values ('profile-photos', 'profile-photos', true)
    on conflict (id) do nothing;
insert into storage.buckets (id, name, public) values ('activity-photos', 'activity-photos', false)
    on conflict (id) do nothing;

create policy "own profile photo write" on storage.objects for all to authenticated
    using (bucket_id = 'profile-photos' and (storage.foldername(name))[1] = auth.uid()::text)
    with check (bucket_id = 'profile-photos' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "own activity photo write" on storage.objects for insert to authenticated
    with check (bucket_id = 'activity-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own activity photo delete" on storage.objects for delete to authenticated
    using (bucket_id = 'activity-photos' and (storage.foldername(name))[1] = auth.uid()::text);
-- Read an activity photo if you can read the activity that points at it.
create policy "activity photo read" on storage.objects for select to authenticated using (
    bucket_id = 'activity-photos'
    and exists (select 1 from public.activities a where a.photo_path = storage.objects.name)
);

-- ---------------------------------------------------------------------------
-- Legacy migration staging: friend connections exported from CloudKit, keyed
-- by legacy user IDs, adopted as each side claims their identity.
-- ---------------------------------------------------------------------------
create table public.legacy_friend_connections (
    legacy_connection_id  text primary key,
    requester_legacy_id   text not null,
    target_legacy_id      text not null,
    status                public.friend_status not null,
    created_at            timestamptz not null,
    accepted_at           timestamptz
);
alter table public.legacy_friend_connections enable row level security;  -- service role only

create or replace function public.adopt_legacy_connections(p_user uuid, p_legacy text) returns void
language plpgsql security definer set search_path = public as $$
begin
    -- Materialise every legacy connection where both sides have now claimed.
    insert into friend_connections (requester_id, target_id, status, created_at, accepted_at)
    select r.id, t.id, l.status, l.created_at, l.accepted_at
    from legacy_friend_connections l
    join profiles r on r.legacy_cloudkit_user_id = l.requester_legacy_id
    join profiles t on t.legacy_cloudkit_user_id = l.target_legacy_id
    where p_legacy in (l.requester_legacy_id, l.target_legacy_id)
    on conflict do nothing;
end $$;
revoke execute on function public.adopt_legacy_connections(uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Grants. RLS decides rows; these decide which roles reach the tables at all.
-- Anonymous *auth* users have the `authenticated` role; the `anon` role
-- (no session) gets nothing.
-- ---------------------------------------------------------------------------
revoke all on public.profiles, public.friend_connections, public.activities, public.cheers,
    public.content_reports, public.push_tokens, public.legacy_friend_connections from anon;
revoke all on public.legacy_friend_connections from authenticated;
grant select, insert, update, delete on public.profiles, public.friend_connections,
    public.activities, public.cheers, public.push_tokens to authenticated;
grant insert on public.content_reports to authenticated;
revoke execute on function public.are_friends(uuid, uuid), public.is_blocked(uuid, uuid),
    public.friends_leaderboard(text) from public, anon;
grant execute on function public.are_friends(uuid, uuid), public.is_blocked(uuid, uuid),
    public.friends_leaderboard(text) to authenticated;
