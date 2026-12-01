# MUKAMMAL TEXNIK TOPSHIRIQ (MASTER TZ / GDD)

**Loyiha:** "Tiny Ride" darajasidagi 2D/2.5D Physics Arcade Racing & Stunt o‘yini

**Dvigatel:** Godot 4.3+ (GDScript 2.0, Strict Typing)

**Maqsadli platformalar:** Android (Google Play — AAB, API 24–35) va Web (HTML5 / WebGL 2.0)

---

## 1. Tizim Arxitekturasi va Loyiha Standartlari

### 1.1. Displey va Kamera Sozlamalari

* **Baza ruxsati (Viewport):** `1280 x 720 px` (16:9 Landscape).
* **Stretch Mode:** `canvas_items`, **Aspect:** `expand` (har qanday telefon ekraniga — 16:9, 19.5:9, 20:9, planshetlarga qora chiziqlarsiz moslashadi).
* **Rendering:** Mobile Renderer (Forward Mobile), MSAA 2x, V-Sync yoqilgan (60 FPS maqsadli ko‘rsatkich).
* **Kamera dinamikasi (`Camera2D`):**
  * Mashina kuzoviga yumshoq ergashish (`position_smoothing_enabled = true`, `smoothing_speed = 8.0`).
  * Tezlikka bog‘liq Zoom: `target_zoom = lerp(1.0, 0.72, clamp(speed / max_speed, 0.0, 1.0))`. Tezlik oshganda kamera uzoqlashib, oldindagi to‘siqni 1.5–2 soniya oldin ko‘rsatadi.
  * **Screen Shake (Ekran titrashi):** Kuchli sakrashdan keyin yerga tushganda (`impact_velocity > 450 px/s`) kamera `0.15` soniya davomida `4–8 px` amplitudada titraydi.

### 1.2. O‘yin Holatlari Mashinasi (Game State Machine)

`GameManager` quyidagi 6 ta qat’iy holatni boshqaradi:

1. `BOOT`: Saqlangan fayllarni o‘qish, audio va tarmoqni ishga tushirish.
2. `MENU`: Garaj, mashina tanlash, upgrade va do‘kon oynasi.
3. `COUNTDOWN`: Trassa yuklangandan keyin `3 - 2 - 1 - GO!` (1.5 soniya).
4. `PLAYING`: Faol poyga, fizika, yonilg‘i sarfi va ball hisoblash.
5. `PAUSED`: O‘yin daraxti to‘xtatilgan (`get_tree().paused = true`), faqat UI ishlaydi.
6. `GAME_OVER`: Mag‘lubiyat sababi (`CRASH` yoki `OUT_OF_FUEL`), natijalar hisobi, "Revive" (reklama orqali qayta tirilish) taklifi.

---

## 2. Fizika va Transport Modeli (Aniq Parametrlar)

### 2.1. Mashina Tuzilishi (Node Hierarchy)

Barcha 5 ta transport vositasi yagona parametrik sahna ([VehicleBase.tscn](../scenes/vehicle/VehicleBase.tscn)) va [vehicle_catalog.gd](../scripts/data/vehicle_catalog.gd) katalogi asosida (`120 Hz` fizika qadamida) yig‘iladi:

* `Chassis` (`RigidBody2D`): Asosiy kuzov. `continuous_cd = CCD_MODE_CAST_RAY` (yuqori tezlikda yer ichiga kirib ketishni oldini oladi).
* `RoofSensor` (`Area2D` — kuzovning yuqori qismida): Yerga (`Terrain` layer) tegsa va tezlik `< 120 px/s` bo‘lsa yoki `0.4` soniya davomida tegib tursa -> `CRASH` signali ishga tushadi.
* `FrontWheel` & `RearWheel` (`RigidBody2D`): Aylana kollektor (`CircleShape2D`), `continuous_cd = CCD_MODE_CAST_RAY`, yuqori ishqalanish (`PhysicsMaterial.friction = 1.2–2.0`), kuzov qatlami bilan to‘qnashmaydi.
* `FrontSpring` & `RearSpring` (`DampedSpringJoint2D`): Amortizatorlar (`stiffness = 550–800`, `damping = 18–35`, `rest_length = 28 px`).
* `FrontPin` & `RearPin` (`PinJoint2D`): G‘ildirak o‘qi (`softness = 0.05`).
* `GroundRayFront` & `GroundRayRear` (`RayCast2D`): G‘ildirak yerdan uzilganini aniqlash uchun (`target_position = Vector2(0, wheel_radius + 12)`).

### 2.2. Boshqaruv va Harakat Formulalari

* **Gaz (`gas` action — O‘ng strelka / `D`, hamda `TouchScreenButton`):**
  * Agar kamida bitta g‘ildirak yerda bo‘lsa: g‘ildiraklarga `angular_velocity` va `apply_torque_impulse(engine_torque * delta)` beriladi.
  * Agar ikkala g‘ildirak havoda bo‘lsa (`!front_grounded and !rear_grounded`): kuzovga soat strelkasi bo‘yicha aylanish beriladi (`Chassis.apply_torque(air_rotation_power)`).
* **Tormoz (`brake` action — Chap strelka / `A`, hamda `TouchScreenButton`):**
  * Yerda: g‘ildirak aylanishini sekinlashtiradi (`angular_damp = 8.0`), orqaga yurish esa maksimal `max_ang * 0.55` bilan cheklanadi.
  * Havoda: kuzovga soat strelkasiga qarshi aylanish beriladi (`Chassis.apply_torque(-air_rotation_power)`).
* **Ikkala pedal birga bosilganda:** Tormoz ustuvor hisoblanib, mashina silliq sekinlashtiriladi (`angular_damp = 10.0`).

### 2.3. Tryuklar (Stunt System) va Ball Hisoblash

| Tryuk Nomi | Sharti | Mukofot | Vizual va Audio Effekt |
| --- | --- | --- | --- |
| **Frontflip / Backflip** | Havoda kuzov burchagi yig‘indisi `>= 330°` ga yetsa va g‘ildiraklarda qo‘nsa | `+100` ball, `+25` tanga | Ekranda `"BACKFLIP! +25"` yozuvi, oltin uchqunlar |
| **Combo Multiplier** | Bitta sakrashda 2 yoki undan ortiq salto qilinsa | Mukofot `x2`, `x3`, `x4` ga ko‘payadi | Har bir saltoning ovoz toni (pitch) ko‘tariladi |
| **Perfect Landing** | `air_time > 0.8s`, kuzov va yer burchagi farqi `< 12°`, ikkala g‘ildirak bir vaqtda tegsa | `+50` ball, `1.2s` davomida `+30%` Nitro tezlik | G‘ildiraklardan ko‘k olov (Boost), `"PERFECT!"` |
| **Airtime** | Har ikkala g‘ildirak yerda bo‘lmagan vaqt `> 1.2s` | Har `0.5s` uchun `+20` ball | Shamol ovozi kuchayadi |

---

## 3. Dinamik Trassa Generator (Terrain Generation)

Trassa xotirani to‘ldirmaslik va cheksiz davom etish uchun **Chunk (Bo‘lak) tizimi** asosida quriladi:

* **Chunk o‘lchami:** Har bir chunk `2400 px` (taxminan `40 metr`) uzunlikda, nuqtalar orasidagi qadam `60 px`.
* **Xotira boshqaruvi:** Ekranda bir vaqtda faqat 3 ta chunk mavjud bo‘ladi (`Oldingi`, `Joriy`, `Keyingi`). Mashina `Keyingi` chunkka o‘tganda, `Oldingi` chunk xotiradan o‘chiriladi (`queue_free()`) va oldinda yangisi generatsiya qilinadi.
* **Qiyinlik egri chizig‘i (Difficulty Curve):**
  * `0 – 500m`: Silliq tepaliklar (amplituda `60–140 px`), o‘rganish zonasi.
  * `500 – 1500m`: Tik ko‘tarilishlar, tramplinlar, chuqurliklar (amplituda `150–280 px`).
  * `1500m+`: Ekstremal tepaliklar, tor ko‘priklar va ketma-ket tramplinlar (amplituda `250–380 px`).
* **Yuzalar (Biomes / Friction Zones):**
  1. **Yashil vodiy (Valley):** Oddiy tuproq/o‘t (`friction = 1.4`).
  2. **Cho‘l kanyoni (Desert):** Qumli tepaliklar, sirpanish ko‘proq (`friction = 1.05`).
  3. **Muzlik (Arctic):** Muz qoplami (`friction = 0.65`, yuqori darajadagi g‘ildirak shinalari talab qilinadi).

---

## 4. O‘yin Iqtisodiyoti va Balans Jadvali

### 4.1. Transport Vositalari (5 ta model)

| ID | Nomi | Narxi (Tanga) | Bazaviy Tezlik | Og‘irlik (Mass) | Havoda Aylanish | Maxsus Xususiyati |
| --- | --- | --- | --- | --- | --- | --- |
| `buggy` | Starter Buggy | `0` (Ochiq) | `900` | `1.0` | O‘rtacha | Barcha trassalar uchun muvozanatli |
| `rally` | Rally Hatchback | `2,500` | `1,150` | `0.9` | Tez | Sakrashlarda uzoq uchadi |
| `monster` | Monster Truck | `7,500` | `1,050` | `1.6` | Sekin | Katta g‘ildiraklar, chuqurliklardan oson o‘tadi |
| `cyber` | Cyber Rover | `15,000` | `1,300` | `1.1` | Juda tez | Keng podveska, ag‘darilish ehtimoli kam |
| `formula` | Hyper Formula | `30,000` | `1,650` | `0.85` | O‘rtacha | Maksimal tezlik, past klirens |

### 4.2. Upgrade (Kuchaytirish) Formulasi (1–20 daraja)

Har bir bo‘lim (`Engine`, `Suspension`, `Tires`, `Fuel`) uchun narx va o‘sish formulasi:

* **Narx formulasi:** `upgrade_cost(level) = round(150 * pow(1.38, level - 1))`
  *(1-daraja: 150, 5-daraja: 545, 10-daraja: 2,720, 20-daraja: 68,500 tanga).*
* **Yonilg‘i (Fuel) tizimi:**
  * Bazaviy bak sig‘imi: `30 soniya` to‘liq gazda yurishga yetadi. Har bir `Fuel` darajasi `+1.5 soniya` qo‘shadi (20-darajada `58.5 soniya`).
  * Yonilg‘i kanistrasi (Fuel Can) har `180 metr`da paydo bo‘ladi va bakni `100%` to‘ldiradi.

---

## 5. UI/UX va Interfeys Spetsifikatsiyasi

### 5.1. Safe Area va Ergonomika

* Barcha UI elementlari mobil telefonlarning kamera tirqishi (Notch / Dynamic Island) va pastki navigatsiya chizig‘idan himoyalanish uchun `DisplayServer.get_display_safe_area()` chegaralari ichida joylashadi.
* Barcha bosiladigan tugmalar minimal o‘lchami: `64 x 64 px` (Gaz va Tormoz pedallari: `180 x 160 px`).

### 5.2. Oynalar Ro‘yxati

1. **Main Menu & Garage (`MainMenu.tscn`):**
   * Yuqori panel: Profil nomi (tahrirlash mumkin), Tanga hisoblagich (`+` tugmasi do‘konga olib o‘tadi), Reyting (`LeaderboardModal.tscn`) kubogi, Sozlamalar (`SettingsModal.tscn` — SFX, Music, Vibration toggle).
   * Markaz: Tanlangan mashinaning jonli ko‘rinishi (g‘ildiraklari aylanib turadi), chap/o‘ng o‘qlar orqali mashina almashtirish, 4 ta ko‘rsatkich shkalasi (Progress Bars).
   * Pastki panel: 4 ta Upgrade kartochkasi (`Icon + Nomi + Lvl X/20 + Narx`) va o‘ng burchakda yorqin yashil **`PLAY`** tugmasi.
2. **Gameplay HUD (`GameplayHUD.tscn`):**
   * Yuqori chap: Yonilg‘i shkalasi (`0–100%`, `25%` dan pastga tushganda qizil rangda pulsatsiya qiladi va ogohlantiruvchi signal chalinadi) + joriy yig‘ilgan tangalar.
   * Yuqori markaz: Masofa (`142 m`) va eng yaxshi rekord belgisi (`BEST: 850 m`).
   * Yuqori o‘ng: Pauza (`||` -> `PauseModal.tscn`) tugmasi.
   * Pastki burchaklar: Chapda — Qizil **BRAKE** pedali, O‘ngda — Yashil **GAS** pedali (`TouchScreenButton`, `passby_press = true`, bosilganda ichki vizual `scale = 0.92` ga kichrayadi).
3. **Game Over / Results Modal (`GameOverModal.tscn`):**
   * Sarlavha (`DRIVER DOWN!` yoki `OUT OF FUEL!`).
   * Statistika: Masofa, Tanga, Tryuklar bonusi, Jami mukofot.
   * **`2X COINS (Watch Ad)`** tugmasi (bir marta bosish mumkin).
   * **`REVIVE (Watch Ad)`** — faqat bitta o‘yinda 1 marta, mashinani tekis joyga qo‘yib, bakni `50%` to‘ldirib davom ettiradi.
   * **`RESTART`** va **`GARAGE`** tugmalari.

---

## 6. Audio Dizayn (Procedural & SFX)

* **Protsedurali Motor Ovozi:** `AudioStreamPlayer` pitch ko‘rsatkichi mashina tezligi va gaz bosilishiga qarab real vaqtda o‘zgaradi:
  `engine_pitch = lerp(0.65, 2.2, clamp(abs(wheel_rpm) / max_rpm, 0.0, 1.0))`.
* **SFX Ro‘yxati:**
  * Tanga olish (ketma-ket olinsa pitch `1.0` dan `1.5` gacha ko‘tariladi).
  * Yonilg‘i olish (`glug-glug` + quvvatlanish ovozi).
  * Sakrashdan keyin yerga urilish (zarba kuchiga qarab balandligi o‘zgaradi).
  * Crash (metall urilishi + signal).

---

## 7. Backend, Saqlash va Monetizatsiya

### 7.1. Offline-First & Anti-Cheat

* Saqlash fayli: `user://save_data.bin` (Godot `FileAccess.open_encrypted_with_pass()` orqali shifrlanadi, oddiy matn muharririda tanga sonini o‘zgartirib bo‘lmaydi).
* Supabase sinxronizatsiyasi (`BackendService` — `backend_service.gd`): Garaj va do‘kon o‘zgarishlari `upsert_player_progress` RPC orqali faqat `player_profiles` jadvalini yangilaydi; poyga natijalari (`score`, `distance`) esa `submit-score` Edge Function orqali `leaderboard` jadvaliga yoziladi (dublikat yozishsiz).
* Server validatsiyasi: `best_distance` va `best_score` nisbati (`max = max(distance, 10) * 120 + 2500`), `device_id` formati va `5` soniyalik rate-limit (`429 Too Many Requests`) tekshiriladi.

### 7.2. Reklama Integratsiyasi (AdMob)

* **Banner Ad:** Faqat `MENU` va `GAME_OVER` oynalarining eng yuqori qismida (o‘yin vaqtida o‘chiriladi, tasodifiy bosishlarni oldini olish uchun).
* **Interstitial Ad:** Har 3-mag‘lubiyatdan keyin `RESTART` bosilganda (agar `No Ads` sotib olinmagan bo‘lsa).
* **Rewarded Ad:** `2x Coins` va `Revive` tugmalari uchun. Internet yo‘q bo‘lsa, tugmalar kulrang (`disabled`) holatga o‘tadi.

---

## 8. Edge Cases (Kutilmagan Holatlar va Himoya)

1. **Mashina tiqilib qolishi (Soft-lock):** Agar mashina g‘ildiraklari yerga tegib tursa-yu, lekin chuqurda qolib `5 soniya` davomida oldinga ham, orqaga ham siljimasa va yonilg‘isi bo‘lsa — ekranda `"STUCK? TAP TO NUDGE"` kichik tugmasi chiqadi va mashinani biroz yuqoriga silkitadi.
2. **Ilova fonga o‘tishi (Minimize / Kiruvchi qo‘ng‘iroq):** `NOTIFICATION_APPLICATION_PAUSED` signali kelganda o‘yin avtomatik `PAUSED` holatiga o‘tadi va progress saqlanadi.
3. **Web va Android mosligi:** Web versiyada `OS.get_unique_id()` bo‘sh qaytgani uchun `localStorage` orqali doimiy UUID yaratilib saqlanadi, shunda sahifa yangilanganda ham o‘yinchi reytingi yo‘qolmaydi.

---

## 9. Qabul Qilish va Sinov Mezonlari (QA Checklist)

* [ ] **60 FPS Barqarorlik:** Bir vaqtda 50 ta tanga va zarralar (particles) ekranda bo‘lganda ham FPS `55` dan tushmasligi kerak.
* [ ] **Zero Tunneling:** Maksimal tezlikda (`Hyper Formula + Nitro`) tik tepalikka urilganda mashina yer ostiga tushib ketmasligi shart.
* [ ] **Offline Play:** Wi-Fi va mobil internet to‘liq o‘chirilganda ham o‘yin ochilishi, saqlanishi va barcha funksiyalari ishlashi kerak.
* [ ] **AAB Eksport Hajmi:** Tayyor Android `.aab` fayli hajmi `35 MB` dan oshmasligi lozim.
