# Shared social backend: Supabase plan

Decided 2026-12-04. Supabase (Postgres + Storage + Auth + Edge Functions)
replaces the **CloudKit public database only**, so iOS and Android users can be
friends. Personal data does not move:

| Data | iOS | Android |
|---|---|---|
| Drink history, badges, state cans | private iCloud (unchanged) | on device + Android Auto Backup |
| Identity, profile, leaderboard stats, friends, feed, cheers, reports, shared photos | **Supabase** | **Supabase** |

## Identity without sign-in

- Each install creates a **Supabase anonymous user** silently.
- iOS keeps that session's refresh token in the **iCloud Keychain** (`kSecAttrSynchronizable`), so
  a new iPhone/iPad or a reinstall restores the same account, matching today's iCloud behaviour.
- Android keeps it in **Block Store** (restored during device setup from a Google backup).
- Optional later: "Link Apple/Google account" in Settings (Supabase can upgrade an anonymous
  user in place) for people moving between platforms.

## Migrating existing iOS users (invisible to them)

1. One-off export (server-side script with a CloudKit server-to-server key) of public
   `UserIdentity`, `UserProfile`, `FriendConnection`, `ActivityItem` records.
   Friend connections go into `legacy_friend_connections` keyed by legacy user IDs.
2. New iOS build on first launch: creates the anonymous Supabase user, writes a random
   `claimNonce` into **its own** CloudKit `UserIdentity` record (only the creator can modify it),
   then calls the `claim-legacy-identity` edge function with `{legacyUserId, nonce}`.
3. The function reads the record via CloudKit Web Services, checks the nonce, sets
   `profiles.legacy_cloudkit_user_id`, and `adopt_legacy_connections` materialises every friendship
   whose two sides have both claimed. Friends who haven't updated yet appear once they do.
4. Keep the CloudKit public DB readable for a release or two, then retire it.

Files:
- Project: **FridgeCig** (`xxhnejegeyxyxwxfxhyq`, us-east-2). Linked via `supabase link`; apply new
  migrations with `supabase db push --remote`.
- `supabase/migrations/20261204000000_public_social_schema.sql`: tables, RLS, leaderboard RPC,
  storage buckets, legacy staging. `20261207000000_private_helpers.sql` moves the friendship helpers
  to a non-API `private` schema. **Both applied 2026-12-07**, and verified live with 32 RLS checks
  (throwaway anonymous users: profile ownership, private profiles, friend request/accept/block,
  block can't be undone by the blocked side, photo-path hijack, reports write-only, staging closed).
- `supabase/functions/claim-legacy-identity/index.ts`: scaffold, not yet deployed or run against CloudKit.

## Security model (RLS) in short

- Profiles: readable if public or a friend, never if blocked; writable only by the owner.
  `legacy_cloudkit_user_id` can't be set by clients (trigger).
- Friend connections: only the requester creates (pending); only the target accepts; endpoints are
  immutable (trigger), so accepting can't be turned into forging someone else's friendship.
- Activities: own; friends for Friends/Public; everyone for `Public` + `is_global_photo`.
- Activity photos: private bucket, readable only if you can read the activity referencing them.
- Reports: insert-only for clients.

## Open questions for you

- Blocks record `blocked_by`; only the blocker can lift a block.
- `is_premium` can't be set by clients. A RevenueCat webhook → edge function should set it.
- Push: needs APNs key + FCM project; a DB webhook on `activities`/`friend_connections` → edge function.
- Global photo moderation: iOS runs Vision on-device; for Android either ML Kit on-device or an edge
  function with a moderation API before `is_global_photo` posts are visible.
- Leaderboard anti-cheat is still client-reported (same as CloudKit today). A server-side recompute
  would need drink history on the server, which is out of scope by design.

## Order of work

1. Create the Supabase project, apply the migration, deploy the edge function (needs CloudKit S2S key).
2. iOS: `SupabaseSocialService` behind the existing service protocols; dual-write during rollout.
3. Export + backfill legacy data; ship the iOS build that claims identities.
4. Android: Supabase Kotlin client (`io.github.jan-tennert.supabase`) for the Social tab.

## Status (2026-12-15)

- **Android social is built** (`android/.../social/`): anonymous session, profile + leaderboard mirror,
  friend codes, requests/accept/remove/block, friends leaderboard, feed (drinks, badges, 7/30/100/365
  streaks) with cheers, delete and report. Posts use the iOS `ActivityPayload` keys. Tested end to end
  against a local stack. Not yet: global photo feed, photo posts, push, Block Store.
- **iOS still reads friends and the feed from CloudKit** (it only mirrors its profile). Until step 2
  lands, an Android user can find an iPhone user's code and send a request, but the iPhone app can't
  see or accept it.
- Local testing: `supabase start` (move `supabase/.temp/rest-version` aside if PostgREST fails to pull),
  then `./gradlew installDebug -PsupabaseUrl=http://10.0.2.2:54321 -PsupabaseKey=<local publishable key>`.
