-- Move the friendship helpers out of the API-exposed `public` schema so clients
-- can't call them as RPCs to probe who is friends with / blocked by whom.
-- RLS policies still use them (authenticated needs USAGE + EXECUTE).

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create or replace function private.are_friends(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
    select exists (
        select 1 from public.friend_connections
        where status = 'accepted'
          and ((requester_id = a and target_id = b) or (requester_id = b and target_id = a))
    );
$$;

create or replace function private.is_blocked(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
    select exists (
        select 1 from public.friend_connections
        where status = 'blocked'
          and ((requester_id = a and target_id = b) or (requester_id = b and target_id = a))
    );
$$;

revoke execute on function private.are_friends(uuid, uuid), private.is_blocked(uuid, uuid) from public, anon;
grant execute on function private.are_friends(uuid, uuid), private.is_blocked(uuid, uuid) to authenticated;

-- Repoint everything that used the public versions.
drop policy profiles_read on public.profiles;
create policy profiles_read on public.profiles for select to authenticated using (
    id = auth.uid()
    or ((is_public or private.are_friends(id, auth.uid())) and not private.is_blocked(id, auth.uid()))
);

drop policy activities_read on public.activities;
create policy activities_read on public.activities for select to authenticated using (
    user_id = auth.uid()
    or (not private.is_blocked(user_id, auth.uid()) and (
        (visibility in ('Friends', 'Public') and private.are_friends(user_id, auth.uid()))
        or (visibility = 'Public' and is_global_photo)
    ))
);

create or replace function public.friends_leaderboard(period text)
returns table (id uuid, display_name text, profile_emoji text, profile_photo_path text, value double precision, is_me boolean)
language sql stable security invoker set search_path = '' as $$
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
    from public.profiles p
    where (p.id = auth.uid() or private.are_friends(p.id, auth.uid())) and not p.is_suspicious
    order by value desc
    limit 100;
$$;

drop function public.are_friends(uuid, uuid);
drop function public.is_blocked(uuid, uuid);

-- Pin search_path on the trigger functions (advisor 0011).
alter function public.protect_profile_columns() set search_path = '';
alter function public.freeze_friend_pair() set search_path = '';
