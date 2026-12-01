# Google Play Console Chiqarish Bosqichlari (Checklist)

## 1. Ilova Yaratish
- [ ] Google Play Console -> **Create App** -> **Game** -> **Free** ni tanlang.
- [ ] Default language va App name (**Tiny Ride**) ni kiriting, Developer Program Policies ni tasdiqlang.

## 2. Do‘kon Sahifasi (Store Listing)
Tayyor grafik resurslar [`store_assets/`](../store_assets/) papkasida yaratilgan:
- [ ] **App Icon:** `512 x 512 px` (24-bit opaque PNG, shaffof fonsiz) -> [`store_assets/icon_512x512.png`](../store_assets/icon_512x512.png)
- [ ] **Feature Graphic:** `1024 x 500 px` (PNG, "Tiny Ride" nomi va sakrayotgan mashina tasviri) -> [`store_assets/feature_graphic_1024x500.png`](../store_assets/feature_graphic_1024x500.png)
- [ ] **Gorizontal Skrinshotlar (kamida 4 ta, `1280 x 720 px`):**
  1. [`store_assets/screenshot_1_garage.png`](../store_assets/screenshot_1_garage.png) — Garaj va mashina tanlash
  2. [`store_assets/screenshot_2_valley.png`](../store_assets/screenshot_2_valley.png) — Green Valley trassasida haydash va HUD
  3. [`store_assets/screenshot_3_desert.png`](../store_assets/screenshot_3_desert.png) — Desert Canyon biomida sakrash va Nitro
  4. [`store_assets/screenshot_4_arctic.png`](../store_assets/screenshot_4_arctic.png) — Arctic Glacier biomida tryuk (Backflip)

## 3. Maxfiylik Siyosati (Privacy Policy) va Data Safety
- [ ] Statik sahifa tayyor: [`web/privacy.html`](../web/privacy.html)
- [ ] Vercel / Netlify’ga deploy qilgandan so‘ng `https://<sizning-domeningiz>/privacy.html` manzilini **App Content -> Privacy Policy** ga kiriting.
- [ ] **Data Safety** bo‘limida belgilang:
  - **Device or other IDs:** Collected (App functionality — `device_id` Cloud Save/Leaderboard uchun; Advertising — AdMob orqali).
  - **App activity / Interactions & Diagnostics:** Collected via AdMob SDK (Advertising or marketing, Analytics).
  - **Data is encrypted in transit:** Yes (HTTPS / TLS).

## 4. AdMob & Production Kalitlar
- [ ] [`config/services.cfg`](../config/services.cfg) ichiga real Supabase (`url`, `anon_key`) va AdMob (`app_id_android`, `banner_id_android`, `interstitial_id_android`, `rewarded_id_android`) ID larni kiriting, `simulate_ads_when_no_plugin=false` qiling.
- [ ] Poing Godot AdMob v3.x plaginini `addons/admob` ga o‘rnating va [`export_presets.cfg`](../export_presets.cfg) da `gradle_build/use_gradle_build=true` qiling.
- [ ] Google Play App Signing uchun release keystore yarating va imzolangan `.aab` (`<= 35 MB`) eksport qiling.

## 5. Testing Track (Internal & Closed Testing)
- [ ] **Internal Testing** ga birinchi `.aab` ni yuklab, asosiy qurilmada reklama, xaridlar va saqlashni tekshiring.
- [ ] Yangi shaxsiy Google Play akkauntlari talabiga ko‘ra **Closed Testing** trekini oching: kamida **12–20 nafar tester** ni ro‘yxatga qo‘shing va **14 kun** uzluksiz sinovdan o‘tkazing.
- [ ] 14 kunlik Closed Testing yakunlangach **Production** ga o‘tkazing!
