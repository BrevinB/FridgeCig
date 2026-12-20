-- Reactions on posts: a cheer row now says which one (🎉 cheers is the original).
-- Older apps never send it, so their cheers stay 'cheers'. Changing your reaction is
-- delete + insert, so no update policy is needed.
alter table public.cheers
    add column reaction text not null default 'cheers'
    check (reaction in ('cheers', 'fire', 'love', 'lol', 'same'));
