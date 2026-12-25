-- Global photos shared between iPhone and Android.
--
-- iPhone mirrors its Global photos here (image in the activity-photos bucket), and
-- Android posts its own. One report hides a photo from the Global feed for everyone,
-- the same rule as the iPhone's CloudKit feed.

-- Hidden by a report: off the Global feed, and the app can't switch it back on.
alter table public.activities
    add column hidden_by_report boolean not null default false;

drop policy activities_read on public.activities;
create policy activities_read on public.activities for select to authenticated using (
    user_id = auth.uid()
    or (not private.is_blocked(user_id, auth.uid()) and (
        (visibility in ('Friends', 'Public') and private.are_friends(user_id, auth.uid()))
        or (visibility = 'Public' and is_global_photo and not hidden_by_report)
    ))
);

-- Own posts can be updated (a post mirrored by 2.6.0 without its photo gets it later),
-- as long as the photo stays in the poster's own folder. The table-level update grant
-- stays: 2.6.0 mirrors with an upsert, which needs it. The trigger below keeps the
-- columns the app must not change.
create policy activities_update on public.activities for update to authenticated
    using (user_id = auth.uid())
    with check (
        user_id = auth.uid()
        and (photo_path is null or photo_path like auth.uid()::text || '/%')
    );

create or replace function private.guard_activity_update()
returns trigger language plpgsql set search_path = '' as $$
begin
    if current_user in ('authenticated', 'anon') then
        new.id := old.id;
        new.user_id := old.user_id;
        new.type := old.type;
        new.created_at := old.created_at;
        new.hidden_by_report := old.hidden_by_report;
    end if;
    -- Once a report hides it, it stays off the Global feed.
    if new.hidden_by_report then
        new.is_global_photo := false;
    end if;
    return new;
end $$;
revoke execute on function private.guard_activity_update() from public, anon, authenticated;

create trigger activities_guard_update before update on public.activities
    for each row execute function private.guard_activity_update();

-- One report hides it, whoever reports and whichever app they use.
create or replace function private.hide_reported_activity()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
    if new.reported_activity_id is not null then
        update public.activities
           set hidden_by_report = true, is_global_photo = false
         where id = new.reported_activity_id;
    end if;
    return new;
end $$;
revoke execute on function private.hide_reported_activity() from public, anon, authenticated;

create trigger content_reports_hide after insert on public.content_reports
    for each row execute function private.hide_reported_activity();

-- The Global feed, newest first, with each poster's name and emoji. Global photos
-- come from people who chose to share them publicly, so name and emoji show even
-- when the rest of their profile is private (as on the iPhone's Global feed).
create or replace function public.global_photos(before timestamptz default null, max_rows int default 60)
returns table (
    id uuid, user_id uuid, payload jsonb, photo_path text, created_at timestamptz,
    display_name text, profile_emoji text, is_premium boolean, platform text
)
language sql stable security definer set search_path = '' as $$
    select a.id, a.user_id, a.payload, a.photo_path, a.created_at,
           p.display_name, p.profile_emoji, p.is_premium, p.platform
      from public.activities a
      join public.profiles p on p.id = a.user_id
     where a.is_global_photo
       and not a.hidden_by_report
       and a.visibility = 'Public'
       and a.photo_path is not null
       and not p.is_suspicious
       and not private.is_blocked(a.user_id, auth.uid())
       and (before is null or a.created_at < before)
     order by a.created_at desc
     limit least(greatest(max_rows, 1), 100);
$$;
revoke execute on function public.global_photos(timestamptz, int) from public, anon;
grant execute on function public.global_photos(timestamptz, int) to authenticated;

-- Uploads replace an earlier try at the same path (a retried backfill), which needs
-- update and select on your own photos. Still only inside your own folder.
create policy "own activity photo update" on storage.objects for update to authenticated
    using (bucket_id = 'activity-photos' and (storage.foldername(name))[1] = auth.uid()::text)
    with check (bucket_id = 'activity-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own activity photo select" on storage.objects for select to authenticated
    using (bucket_id = 'activity-photos' and (storage.foldername(name))[1] = auth.uid()::text);
