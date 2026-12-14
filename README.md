# 🍽️ NutriSnap (merryshipmas)

Snap a photo of your food → AI estimates calories and nutrients → log what you eat each day → see whether your diet is balanced.

## Features
- 📷 Take or upload a food photo; a Claude vision model estimates calories, protein, carbs, fat and fiber
- ⚖️ Adjust the portion, then add to today's log (breakfast / lunch / dinner / snack)
- 📊 Daily calorie progress plus macro and fiber progress bars
- 💯 Balance score with tips (macro ratio, fiber, calorie goal)
- 📅 Last 7 days calorie chart
- 🔒 Client-side only; data stays in your device (localStorage / shared preferences)

## Web version (Cloudflare Workers + Workers AI)
The web app lives in `public/`; `src/worker.js` serves it and runs photo analysis on Cloudflare **Workers AI** (`@cf/meta/llama-3.2-11b-vision-instruct`) through the `AI` binding. No API key is needed.

```
npx wrangler login
npx wrangler deploy
```

Local dev: `npx wrangler dev` (Workers AI calls run against your Cloudflare account and may incur usage; the free tier has a daily allowance).
The first request automatically accepts Meta's Llama license for your account. "Try demo" works without AI.

> Tip: the endpoint is public, so add rate limiting or Cloudflare Turnstile before sharing widely to avoid usage abuse.
> Estimates from a small vision model are rougher than larger models; treat them as approximate.

## Flutter / Android APK
The Flutter version lives in `flutter_app/`. The `Build APK` GitHub Actions workflow builds it:
open the **Actions** tab → latest run → download the `nutrisnap-apk` artifact → install `app-debug.apk` on an Android phone.

> The Flutter app still asks for your API key in Settings (stored on-device only).
> Nutrition values are AI estimates, for reference only, not medical advice.
