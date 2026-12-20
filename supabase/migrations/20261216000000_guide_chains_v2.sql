-- Restaurant guide v2: a researched chain list (Dec 2026), scheduled switches
-- (KFC and Regal move to Coca-Cola in 2027), a confidence level per chain, and
-- whole-word chain matching so short names like "AMC" don't match "Amchi Grill".

alter table public.chains
    add column confidence   text not null default 'high' check (confidence in ('high', 'low')),
    add column source_url   text,
    add column checked_on   date,
    -- A known switch: from switch_starts the chain is changing over to switch_pour
    -- (locations vary), and from switch_ends it's switch_pour everywhere.
    add column switch_pour   public.diet_pour,
    add column switch_starts date,
    add column switch_ends   date,
    add constraint chains_switch_complete check (
        (switch_pour is null and switch_starts is null and switch_ends is null)
        or (switch_pour is not null and switch_starts is not null and switch_ends is not null
            and switch_ends >= switch_starts));

-- "Raising Cane's Chicken Fingers" → raising-canes: the place name's first one or
-- more whole words, squashed, must equal the chain name or an alias.
create or replace function private.match_chain(p_name text) returns text
language sql stable set search_path = '' as $$
    with words as (
        select regexp_split_to_array(trim(lower(coalesce(p_name, ''))), '\s+') as w
    ), prefixes as (
        select private.squash(array_to_string(w[1:j], ' ')) as prefix
        from words, generate_series(1, least(coalesce(array_length(w, 1), 0), 6)) as j
    )
    select c.id from public.chains c
    where exists (
        select 1 from prefixes p
        where p.prefix <> ''
          and (p.prefix = private.squash(c.name)
               or exists (select 1 from unnest(c.aliases) a where p.prefix = private.squash(a))))
    order by char_length(c.name) desc
    limit 1;
$$;

-- Sources (checked Dec 2026):
--   tt  = tastingtable.com/2229348 (Aug 2026, chains serving Coke in 2026)
--   to  = thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235 (Jun 2026)
--   en  = enlivenllc.com/2022/08/18/top-50-qsrs-coke-pepsi-or-dr-pepper (2022)
insert into public.chains (id, name, aliases, default_pour, confidence, source_url, checked_on, note) values
    -- Real Diet Coke
    ('mcdonalds',       'McDonald''s',           '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('burger-king',     'Burger King',           '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('wendys',          'Wendy''s',              '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('chick-fil-a',     'Chick-fil-A',           '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('popeyes',         'Popeyes',               '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('raising-canes',   'Raising Cane''s',       '{}',                                  'dietCoke', 'high', 'https://raisingcanes-menu.us/drinks-menu/', '2026-12-15', null),
    ('five-guys',       'Five Guys',             '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('in-n-out',        'In-N-Out',              '{"In-N-Out Burger"}',                 'dietCoke', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('whataburger',     'Whataburger',           '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('arbys',           'Arby''s',               '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('sonic',           'Sonic',                 '{"Sonic Drive-In"}',                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('jack-in-the-box', 'Jack in the Box',       '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('culvers',         'Culver''s',             '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', 'Switched from Pepsi in 2023.'),
    ('hardees',         'Hardee''s',             '{}',                                  'dietCoke', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('white-castle',    'White Castle',          '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('shake-shack',     'Shake Shack',           '{}',                                  'dietCoke', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('zaxbys',          'Zaxby''s',              '{}',                                  'dietCoke', 'low',  'https://enlivenllc.com/2022/08/18/top-50-qsrs-coke-pepsi-or-dr-pepper/', '2026-12-15', null),
    ('dominos',         'Domino''s',             '{"Domino''s Pizza"}',                 'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('chipotle',        'Chipotle',              '{"Chipotle Mexican Grill"}',          'dietCoke', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('panda-express',   'Panda Express',         '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('wingstop',        'Wingstop',              '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('jimmy-johns',     'Jimmy John''s',         '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('firehouse-subs',  'Firehouse Subs',        '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('cheesecake-factory', 'The Cheesecake Factory', '{"Cheesecake Factory"}',          'dietCoke', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('tgi-fridays',     'TGI Fridays',           '{"TGI Friday''s","T.G.I. Friday''s"}', 'dietCoke', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('dennys',          'Denny''s',              '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2134272/chains-free-drink-refills/', '2026-12-15', null),
    ('cracker-barrel',  'Cracker Barrel',        '{}',                                  'dietCoke', 'high', 'https://www.tastingtable.com/2134272/chains-free-drink-refills/', '2026-12-15', null),
    ('chilis',          'Chili''s',              '{"Chili''s Grill & Bar"}',            'dietCoke', 'low',  'https://www.tastingtable.com/2134272/chains-free-drink-refills/', '2026-12-15', null),
    ('amc',             'AMC',                   '{"AMC Theatres","AMC Dine-In"}',      'dietCoke', 'high', 'https://www.amctheatres.com/food-and-drink', '2026-12-15', null),
    ('cinemark',        'Cinemark',              '{}',                                  'dietCoke', 'high', 'https://www.cinemark.com/food-drink/concessions/', '2026-12-15', null),
    ('costco',          'Costco',                '{"Costco Wholesale"}',                'dietCoke', 'high', 'https://www.yahoo.com/lifestyle/fast-food-restaurants-serve-pepsi-134500679.html', '2026-12-15', 'Food court. Switched from Pepsi in 2025.'),
    -- Diet Pepsi
    ('taco-bell',       'Taco Bell',             '{}',                                  'dietPepsi', 'high', 'https://www.cnbc.com/2026/10/22/pepsico-taco-bell-beverage-deal.html', '2026-12-15', 'Pepsi deal renewed through 2036.'),
    ('pizza-hut',       'Pizza Hut',             '{}',                                  'dietPepsi', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('subway',          'Subway',                '{}',                                  'dietPepsi', 'high', 'https://www.nrn.com/top-500-restaurants/subway-to-shift-beverages-from-coke-to-pepsi-jan-', '2026-12-15', 'Switched from Coke in 2025.'),
    ('papa-johns',      'Papa Johns',            '{"Papa John''s","Papa John''s Pizza"}', 'dietPepsi', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('little-caesars',  'Little Caesars',        '{"Little Caesars Pizza"}',            'dietPepsi', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('jersey-mikes',    'Jersey Mike''s',        '{"Jersey Mike''s Subs"}',             'dietPepsi', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('bojangles',       'Bojangles',             '{"Bojangles''"}',                     'dietPepsi', 'high', 'https://www.tastingtable.com/2229348/american-fast-food-chains-serve-coke-not-pepsi-2026/', '2026-12-15', null),
    ('buffalo-wild-wings', 'Buffalo Wild Wings', '{"BWW","B-Dubs"}',                    'dietPepsi', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('hooters',         'Hooters',               '{}',                                  'dietPepsi', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('ihop',            'IHOP',                  '{}',                                  'dietPepsi', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('red-lobster',     'Red Lobster',           '{}',                                  'dietPepsi', 'high', 'https://www.thetakeout.com/every-fast-food-restaurant-drink-menu-coke-vs-pepsi-1850018235/', '2026-12-15', null),
    ('panera',          'Panera Bread',          '{"Panera"}',                          'dietPepsi', 'high', 'https://www.panerabread.com/en-us/press/press-room/panera-pepsi-and-starry-team-up-with-rugby-star-ilona-maher-for-summer-of-free-sips.html', '2026-12-15', null),
    ('dunkin',          'Dunkin''',              '{"Dunkin","Dunkin'' Donuts","Dunkin Donuts"}', 'dietPepsi', 'high', 'https://enlivenllc.com/2022/08/18/top-50-qsrs-coke-pepsi-or-dr-pepper/', '2026-12-15', null),
    -- Switching to Coca-Cola in 2027
    ('kfc',             'KFC',                   '{"Kentucky Fried Chicken"}',          'dietPepsi', 'high', 'https://www.cnbc.com/2026/10/15/kfc-coca-cola-pepsi-switch.html', '2026-12-15', 'Switching from Pepsi to Coca-Cola in 2027.'),
    ('regal',           'Regal',                 '{"Regal Cinemas"}',                   'dietPepsi', 'high', 'https://www.kbtx.com/2026/12/03/coca-cola-replaces-pepsi-beverage-provider-movie-theater-chain-regal-cinemas/', '2026-12-15', 'Switching from Pepsi to Coca-Cola in 2027.')
on conflict (id) do update set
    name = excluded.name,
    aliases = excluded.aliases,
    default_pour = excluded.default_pour,
    confidence = excluded.confidence,
    source_url = excluded.source_url,
    checked_on = excluded.checked_on,
    note = excluded.note,
    updated_at = now();

-- KFC: rollout from January, done by spring. Regal: from January, varies by theater.
update public.chains set switch_pour = 'dietCoke', switch_starts = '2027-01-01', switch_ends = '2027-05-31' where id = 'kfc';
update public.chains set switch_pour = 'dietCoke', switch_starts = '2027-01-01', switch_ends = '2027-06-30' where id = 'regal';

-- Places reported before these chains existed (or under the old matcher) pick them up now.
update public.places set chain_id = private.match_chain(name)
where chain_id is distinct from private.match_chain(name);
