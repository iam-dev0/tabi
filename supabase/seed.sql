-- Simple Subscription Tracker — catalog seed
-- =========================================================================
-- IMPORTANT: Run supabase/schema.sql FIRST. This file assumes the
-- public.services table (and its RLS policies) already exist.
--
-- This seed is IDEMPOTENT: every row uses
--   INSERT ... ON CONFLICT (id) DO UPDATE SET ...
-- so re-running it inserts new services and refreshes existing ones in place
-- (matched by primary key `id`). It never deletes rows.
--
-- The ids, categories, icon shapes and brand colors here are kept identical
-- to Resources/services.json (the bundle that ships inside the iOS app) so the
-- bundled catalog and the remote Supabase catalog stay in sync.
--
-- Column reference:
--   id              text   primary key, stable slug (matches services.json)
--   name            text   display name
--   category        text   one of SubscriptionCategory raw values:
--                          streaming | music | cloud | software | gaming |
--                          fitness | food | education | finance | other
--   icon_type       text   one of IconType raw values: symbol | remote | monogram
--   symbol_name     text   SF Symbol fallback (used when icon_url is null/unreachable)
--   icon_url        text   remote logo URL (nullable)
--   brand_color_hex text   "#RRGGBB" brand color used as the icon badge background
--   website_url     text   bare domain, e.g. "netflix.com"
--   popular         bool   surfaced in the "Popular" section of the picker
--   aliases         text[] alternate search terms
-- =========================================================================

insert into public.services
    (id, name, category, icon_type, symbol_name, icon_url, brand_color_hex, website_url, popular, aliases)
values
    -- Streaming -----------------------------------------------------------
    ('netflix',        'Netflix',        'streaming', 'remote', 'play.tv.fill',          'https://logo.clearbit.com/netflix.com',        '#E50914', 'netflix.com',        true,  ARRAY['netflix']),
    ('disney-plus',    'Disney+',        'streaming', 'remote', 'play.tv.fill',          'https://logo.clearbit.com/disneyplus.com',     '#113CCF', 'disneyplus.com',     true,  ARRAY['disney','disney plus','disney+']),
    ('hbo-max',        'Max',            'streaming', 'remote', 'play.tv.fill',          'https://logo.clearbit.com/max.com',            '#0046FF', 'max.com',            true,  ARRAY['max','hbo','hbo max']),
    ('hulu',           'Hulu',           'streaming', 'remote', 'play.tv.fill',          'https://logo.clearbit.com/hulu.com',           '#1CE783', 'hulu.com',           true,  ARRAY['hulu']),
    ('amazon-prime',   'Amazon Prime',   'streaming', 'remote', 'play.tv.fill',          'https://logo.clearbit.com/amazon.com',         '#00A8E1', 'amazon.com',         true,  ARRAY['prime','amazon prime','prime video']),
    ('youtube-premium','YouTube Premium','streaming', 'remote', 'play.rectangle.fill',   'https://logo.clearbit.com/youtube.com',        '#FF0000', 'youtube.com',        true,  ARRAY['youtube','youtube premium','yt premium']),
    ('paramount-plus', 'Paramount+',     'streaming', 'remote', 'play.tv.fill',          'https://logo.clearbit.com/paramountplus.com',  '#0064FF', 'paramountplus.com',  false, ARRAY['paramount','paramount plus','paramount+']),
    ('apple-tv-plus',  'Apple TV+',      'streaming', 'remote', 'play.tv.fill',          'https://logo.clearbit.com/apple.com',          '#000000', 'tv.apple.com',       false, ARRAY['apple tv','apple tv+','appletv']),

    -- Music ---------------------------------------------------------------
    ('spotify',        'Spotify',        'music',     'remote', 'music.note',            'https://logo.clearbit.com/spotify.com',        '#1DB954', 'spotify.com',        true,  ARRAY['spotify']),
    ('apple-music',    'Apple Music',    'music',     'remote', 'music.note',            'https://logo.clearbit.com/apple.com',          '#FA243C', 'music.apple.com',    true,  ARRAY['apple music']),
    ('youtube-music',  'YouTube Music',  'music',     'remote', 'music.note',            'https://logo.clearbit.com/music.youtube.com',  '#FF0000', 'music.youtube.com',  false, ARRAY['youtube music','yt music']),
    ('tidal',          'Tidal',          'music',     'remote', 'music.note',            'https://logo.clearbit.com/tidal.com',          '#000000', 'tidal.com',          false, ARRAY['tidal']),

    -- Cloud Storage -------------------------------------------------------
    ('icloud',         'iCloud+',        'cloud',     'remote', 'cloud.fill',            'https://logo.clearbit.com/icloud.com',         '#3693F3', 'icloud.com',         true,  ARRAY['icloud','icloud+','apple icloud']),
    ('google-one',     'Google One',     'cloud',     'remote', 'cloud.fill',            'https://logo.clearbit.com/one.google.com',     '#4285F4', 'one.google.com',     true,  ARRAY['google one','google drive','gdrive']),
    ('dropbox',        'Dropbox',        'cloud',     'remote', 'cloud.fill',            'https://logo.clearbit.com/dropbox.com',        '#0061FF', 'dropbox.com',        false, ARRAY['dropbox']),
    ('onedrive',       'Microsoft OneDrive','cloud',  'remote', 'cloud.fill',            'https://logo.clearbit.com/onedrive.com',       '#0078D4', 'onedrive.com',       false, ARRAY['onedrive','one drive','microsoft onedrive']),

    -- Software ------------------------------------------------------------
    ('icloud-software','Microsoft 365',  'software',  'remote', 'app.badge.fill',        'https://logo.clearbit.com/microsoft.com',      '#D83B01', 'microsoft365.com',   true,  ARRAY['microsoft 365','office 365','office','m365']),
    ('adobe-cc',       'Adobe Creative Cloud','software','remote','app.badge.fill',      'https://logo.clearbit.com/adobe.com',          '#FF0000', 'adobe.com',          true,  ARRAY['adobe','creative cloud','adobe cc']),
    ('notion',         'Notion',         'software',  'remote', 'app.badge.fill',        'https://logo.clearbit.com/notion.so',          '#000000', 'notion.so',          true,  ARRAY['notion']),
    ('chatgpt-plus',   'ChatGPT Plus',   'software',  'remote', 'app.badge.fill',        'https://logo.clearbit.com/openai.com',         '#10A37F', 'openai.com',         true,  ARRAY['chatgpt','chatgpt plus','openai','gpt']),
    ('github',         'GitHub',         'software',  'remote', 'chevron.left.forwardslash.chevron.right', 'https://logo.clearbit.com/github.com', '#181717', 'github.com',  false, ARRAY['github','github pro','github copilot']),
    ('1password',      '1Password',      'software',  'remote', 'lock.fill',             'https://logo.clearbit.com/1password.com',      '#1A8CFF', '1password.com',      false, ARRAY['1password','one password']),

    -- Gaming --------------------------------------------------------------
    ('xbox-game-pass', 'Xbox Game Pass', 'gaming',    'remote', 'gamecontroller.fill',   'https://logo.clearbit.com/xbox.com',           '#107C10', 'xbox.com',           true,  ARRAY['xbox','game pass','xbox game pass']),
    ('playstation-plus','PlayStation Plus','gaming',  'remote', 'gamecontroller.fill',   'https://logo.clearbit.com/playstation.com',    '#003791', 'playstation.com',    true,  ARRAY['playstation','ps plus','psn','playstation plus']),
    ('nintendo-online','Nintendo Switch Online','gaming','remote','gamecontroller.fill', 'https://logo.clearbit.com/nintendo.com',       '#E60012', 'nintendo.com',       false, ARRAY['nintendo','switch online','nintendo online']),

    -- Fitness -------------------------------------------------------------
    ('apple-fitness',  'Apple Fitness+', 'fitness',   'remote', 'figure.run',            'https://logo.clearbit.com/apple.com',          '#A1FF00', 'apple.com',          false, ARRAY['apple fitness','fitness+','fitness plus']),
    ('strava',         'Strava',         'fitness',   'remote', 'figure.run',            'https://logo.clearbit.com/strava.com',         '#FC4C02', 'strava.com',         false, ARRAY['strava']),
    ('peloton',        'Peloton',        'fitness',   'remote', 'figure.run',            'https://logo.clearbit.com/onepeloton.com',     '#181818', 'onepeloton.com',     false, ARRAY['peloton']),

    -- Food & Drink --------------------------------------------------------
    ('hellofresh',     'HelloFresh',     'food',      'remote', 'fork.knife',            'https://logo.clearbit.com/hellofresh.com',     '#91C11E', 'hellofresh.com',     false, ARRAY['hellofresh','hello fresh']),
    ('doordash-dashpass','DoorDash DashPass','food',  'remote', 'fork.knife',            'https://logo.clearbit.com/doordash.com',       '#FF3008', 'doordash.com',       false, ARRAY['doordash','dashpass','door dash']),

    -- Education -----------------------------------------------------------
    ('duolingo',       'Duolingo',       'education', 'remote', 'graduationcap.fill',    'https://logo.clearbit.com/duolingo.com',       '#58CC02', 'duolingo.com',       true,  ARRAY['duolingo','duolingo plus','super duolingo']),
    ('audible',        'Audible',        'education', 'remote', 'graduationcap.fill',    'https://logo.clearbit.com/audible.com',        '#F8991C', 'audible.com',        false, ARRAY['audible']),
    ('masterclass',    'MasterClass',    'education', 'remote', 'graduationcap.fill',    'https://logo.clearbit.com/masterclass.com',    '#E5163F', 'masterclass.com',    false, ARRAY['masterclass','master class'])

on conflict (id) do update set
    name            = excluded.name,
    category        = excluded.category,
    icon_type       = excluded.icon_type,
    symbol_name     = excluded.symbol_name,
    icon_url        = excluded.icon_url,
    brand_color_hex = excluded.brand_color_hex,
    website_url     = excluded.website_url,
    popular         = excluded.popular,
    aliases         = excluded.aliases;
