# 🍽️ NutriSnap (merryshipmas)

Snap a photo of your food → AI estimates calories and nutrients → log what you eat each day → see whether your diet is balanced.

## Features
- 📷 Take or upload a food photo; a Claude vision model estimates calories, protein, carbs, fat and fiber
- ⚖️ Adjust the portion, then add to today's log (breakfast / lunch / dinner / snack)
- 📊 Daily calorie progress plus macro and fiber progress bars
- 💯 Balance score with tips (macro ratio, fiber, calorie goal)
- 📅 Last 7 days calorie chart
- 🔒 Client-side only; data stays in your device (localStorage / shared preferences)

## Web version (Cloudflare Worker)
The web app lives in `public/`; `src/worker.js` serves it and proxies `/api/analyze` to the Anthropic API, so the API key stays on the server.

```
npm install -g wrangler   # or use npx
npx wrangler login
npx wrangler secret put ANTHROPIC_API_KEY
npx wrangler deploy
```

Local dev: create `.dev.vars` containing `ANTHROPIC_API_KEY=sk-ant-...`, then run `npx wrangler dev`.
Without a key configured, the "Try demo" button still works.

> Tip: the endpoint is public, so add rate limiting or Cloudflare Turnstile before sharing widely to avoid API cost abuse.

## Flutter / Android APK
The Flutter version lives in `flutter_app/`. The `Build APK` GitHub Actions workflow builds it:
open the **Actions** tab → latest run → download the `nutrisnap-apk` artifact → install `app-debug.apk` on an Android phone.

> The Flutter app still asks for your API key in Settings (stored on-device only).
> Nutrition values are AI estimates, for reference only, not medical advice.
