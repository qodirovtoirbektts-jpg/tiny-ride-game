# Tiny Ride 3D

Togʻ yoʻllarida poyga: mashinani tepaliklar, tunnellar va koʻpriklardan oʻtkazasiz, tanga va yoqilgʻi kanistrlarini yigʻasiz. Mashina agʻdarilsa yoki yoqilgʻi tugasa — poyga tugaydi.

Oʻyin brauzerda ishlaydi (Three.js). Repo ichida Godot versiyasi ham bor (`project.godot`, `scenes/`, `scripts/`) — u Android uchun.

## Boshqarish

- Gaz / tormoz — `↑` / `↓` yoki ekrandagi tugmalar
- Rul — `←` / `→`
- Kamera — `C`
- Qayta boshlash — `R`

## Brauzer versiyasini ishga tushirish

```bash
cd web3d
npm install
npm run dev      # http://localhost:5173
npm run build    # build/web papkasiga
```

## Joylash

`vercel.json` va `netlify.toml` repo ildizidan `web3d` papkasini build qiladi — Vercelʼda Root Directory boʻsh qoladi.

Android uchun Godot versiyasi: `DEPLOYMENT.md` va `GOOGLE_PLAY_CHECKLIST.md`.
