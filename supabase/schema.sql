-- Unified Supabase Schema for Tiny Ride (Cloud Save, Per-Track Leaderboard, Remote Config, Anti-Cheat RPC)

-- 1. O'yinchi profili va saqlangan progress (Cloud Save)
CREATE TABLE IF NOT EXISTS public.player_profiles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    device_id TEXT UNIQUE NOT NULL,
    username TEXT NOT NULL DEFAULT 'Racer',
    coins INTEGER NOT NULL DEFAULT 0 CHECK (coins >= 0),
    selected_vehicle TEXT NOT NULL DEFAULT 'buggy',
    unlocked_vehicles JSONB NOT NULL DEFAULT '["buggy"]'::jsonb,
    upgrades JSONB NOT NULL DEFAULT '{
        "buggy": {"engine": 1, "suspension": 1, "tires": 1, "fuel": 1},
        "rally": {"engine": 1, "suspension": 1, "tires": 1, "fuel": 1},
        "monster": {"engine": 1, "suspension": 1, "tires": 1, "fuel": 1},
        "cyber": {"engine": 1, "suspension": 1, "tires": 1, "fuel": 1},
        "formula": {"engine": 1, "suspension": 1, "tires": 1, "fuel": 1}
    }'::jsonb,
    no_ads BOOLEAN NOT NULL DEFAULT FALSE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. Global reyting jadvali (Har bir xarita uchun alohida rekord)
CREATE TABLE IF NOT EXISTS public.leaderboard (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    device_id TEXT NOT NULL REFERENCES public.player_profiles(device_id) ON DELETE CASCADE,
    username TEXT NOT NULL,
    track_id TEXT NOT NULL DEFAULT 'valley_01',
    best_distance INTEGER NOT NULL DEFAULT 0 CHECK (best_distance >= 0),
    best_score INTEGER NOT NULL DEFAULT 0 CHECK (best_score >= 0),
    vehicle_used TEXT NOT NULL DEFAULT 'buggy',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(device_id, track_id)
);

-- 3. O'yin konfiguratsiyasi (Serverdan turib narx va aksiyalarni boshqarish)
CREATE TABLE IF NOT EXISTS public.remote_config (
    key TEXT PRIMARY KEY,
    value JSONB NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.remote_config (key, value) VALUES
('ad_settings', '{"interstitial_frequency": 3, "reward_multiplier": 2}'::jsonb),
('daily_bonus', '{"coins": 250}'::jsonb)
ON CONFLICT (key) DO NOTHING;

-- Tezkor qidiruv indekslari (TOP-50 reyting uchun)
CREATE INDEX IF NOT EXISTS idx_leaderboard_rank
    ON public.leaderboard (track_id, best_score DESC, best_distance DESC);

-- Xavfsizlik siyosati (Row Level Security - RLS)
ALTER TABLE public.player_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.leaderboard ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.remote_config ENABLE ROW LEVEL SECURITY;

-- O'qish ruxsatlari (Data API uchun aniq GRANT va RLS)
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT ON public.player_profiles, public.leaderboard, public.remote_config TO anon, authenticated;

CREATE POLICY "Public read profiles" ON public.player_profiles FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Public read leaderboard" ON public.leaderboard FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Public read config" ON public.remote_config FOR SELECT TO anon, authenticated USING (true);

-- Profil yozuvi anti-cheat tekshiruvli SECURITY DEFINER RPC orqali (faqat player_profiles)
-- Leaderboard faqat submit-score Edge Function orqali yangilanadi (dublikat yozishni oldini olish uchun)
CREATE OR REPLACE FUNCTION public.upsert_player_progress(
    p_device_id TEXT,
    p_username TEXT,
    p_coins INTEGER,
    p_selected_vehicle TEXT,
    p_unlocked_vehicles JSONB,
    p_upgrades JSONB,
    p_no_ads BOOLEAN
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF length(trim(coalesce(p_device_id, ''))) < 8 THEN
        RAISE EXCEPTION 'Invalid device_id';
    END IF;

    INSERT INTO public.player_profiles (
        device_id, username, coins, selected_vehicle, unlocked_vehicles, upgrades, no_ads, updated_at
    )
    VALUES (
        p_device_id,
        left(trim(p_username), 18),
        GREATEST(p_coins, 0),
        p_selected_vehicle,
        coalesce(p_unlocked_vehicles, '["buggy"]'::jsonb),
        coalesce(p_upgrades, '{}'::jsonb),
        coalesce(p_no_ads, false),
        NOW()
    )
    ON CONFLICT (device_id) DO UPDATE SET
        username = EXCLUDED.username,
        coins = EXCLUDED.coins,
        selected_vehicle = EXCLUDED.selected_vehicle,
        unlocked_vehicles = EXCLUDED.unlocked_vehicles,
        upgrades = EXCLUDED.upgrades,
        no_ads = public.player_profiles.no_ads OR EXCLUDED.no_ads,
        updated_at = NOW();
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_player_progress(TEXT, TEXT, INTEGER, TEXT, JSONB, JSONB, BOOLEAN) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.upsert_player_progress(TEXT, TEXT, INTEGER, TEXT, JSONB, JSONB, BOOLEAN) TO anon, authenticated;
