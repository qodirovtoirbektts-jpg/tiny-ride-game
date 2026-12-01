# Tiny Ride — Tech Stack & Production Deployment Guide

## 1. Tech Stack

| Qatlam (Layer) | Texnologiya / Vosita | Versiya / Standart | Vazifasi |
| --- | --- | --- | --- |
| **Game Engine** | Godot Engine | 4.3+ (Forward Mobile) | Asosiy 2D/2.5D o‘yin dvigateli, fizika (`RigidBody2D`), animatsiya va UI |
| **Dasturlash Tili** | GDScript 2.0 | Strict Typing (`< 250` qator/fayl) | O‘yin mantiqi, protsedurali audio va trassa generatsiyasi |
| **Backend & DB** | Supabase | PostgreSQL 15+ / Deno | Cloud Save, Global Leaderboard, Remote Config va Anti-Cheat Edge Function |
| **Android Build SDK** | OpenJDK + Android SDK | JDK 17 / API 34–35 | `.apk` (test) va `.aab` (Google Play) paketlarini kompilatsiya qilish |
| **Monetizatsiya** | Poing Godot AdMob | v3.x (Godot 4.3 mos) | Banner, Interstitial va Rewarded reklamalarni ulash |
| **Web Hosting** | Vercel / Netlify | Static + COOP/COEP Headers | Brauzer versiyasini (HTML5/WebGL) tezkor tarqatish va sinash |
| **CI/CD Avtomatika** | GitHub Actions | `ubuntu-latest` | Har bir `git push` da testlar, build va GitHub Release yaratish |

---

## 2. Supabase (Backend & Anti-Cheat)

1. Supabase loyihasida **SQL Editor** ni ochib, [`supabase/schema.sql`](../supabase/schema.sql) faylini ishga tushiring (`player_profiles`, `leaderboard`, `remote_config` va `upsert_player_progress` RPC yaratiladi).
2. Supabase CLI orqali Edge Function ni deploy qiling:
   ```bash
   supabase functions deploy submit-score
   ```
3. [`config/services.cfg`](../config/services.cfg) ichiga `url` va `anon_key` ni kiriting.

---

## 3. Poing Godot AdMob v3.x (Android Monetizatsiya)

[`scripts/autoload/ad_service.gd`](../scripts/autoload/ad_service.gd) allaqachon `Engine.has_singleton("PoingGodotAdMob")` ni avtomatik aniqlaydi va internet yo‘q bo‘lsa tugmalarni (`2X COINS`, `REVIVE`) kulrang (`disabled`) qiladi.

Production Android build uchun:
1. Godot AssetLib yoki GitHub’dan **Poing Godot AdMob v3.x** (Godot 4.3 mos) plaginini `addons/admob` ga o‘rnating va **Project Settings -> Plugins** da yoqing.
2. **Project -> Install Android Build Template** ni bajaring va [`export_presets.cfg`](../export_presets.cfg) da `gradle_build/use_gradle_build=true` qiling.
3. [`config/services.cfg`](../config/services.cfg) ga `app_id_android`, `banner_id_android`, `interstitial_id_android`, `rewarded_id_android` qiymatlarini kiriting (`simulate_ads_when_no_plugin=false`).

---

## 4. Android Build (OpenJDK 17 + API 34–35)

[`export_presets.cfg`](../export_presets.cfg) da ikkita Android profili tayyor:
- **Android** -> `build/android/tiny_ride.aab` (Google Play uchun, `min_sdk=24`, `target_sdk=35`, `arm64-v8a`)
- **Android APK** -> `build/android/tiny_ride.apk` (qurilmada tezkor test uchun)

Lokal buyruqlar:
```bash
godot --headless --path . --export-debug "Android APK" build/android/tiny_ride.apk
godot --headless --path . --export-release "Android" build/android/tiny_ride.aab
```

---

## 5. Web Hosting (Vercel / Netlify)

Ikkala hosting uchun **COOP/COEP** sarlavhalari tayyorlangan:
- [`vercel.json`](../vercel.json)
- [`netlify.toml`](../netlify.toml)

Eksport va deploy:
```bash
godot --headless --path . --export-release "Web" build/web/index.html
vercel --prod
# yoki: netlify deploy --prod --dir=build/web
```

---

## 6. CI/CD (GitHub Actions)

[`.github/workflows/build.yml`](../.github/workflows/build.yml) har bir `push` va `pull_request` da:
1. Barcha `scripts/**/*.gd` fayllar `< 250` qator ekanini va `tests/test_suite.gd` ni tekshiradi.
2. `Web` (`tiny_ride_web.zip`) hamda `Android` (`tiny_ride.apk` + `tiny_ride.aab`, `< 35 MB` tekshiruvi bilan) paketlarini yig‘adi.
3. `main`/`master` yoki `v*` tegiga push bo‘lganda avtomatik GitHub Release yaratadi.
