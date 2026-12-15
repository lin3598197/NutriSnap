# 🍽️ NutriSnap (merryshipmas)

Snap a photo of your food → AI estimates calories and nutrients → log what you eat each day → see whether your diet is balanced.

## Features
- 📷 Take or upload a food photo; Cloudflare Workers AI or your own Anthropic key estimates nutrition
- ⚖️ Adjust the portion, then add to today's log (breakfast / lunch / dinner / snack)
- 📊 Daily calorie progress plus macro and fiber progress bars
- 💯 Balance score with tips (macro ratio, fiber, calorie goal)
- 📅 Last 7 days calorie chart
- 🔒 Meal logs and settings stay on your device; photos are sent to the selected AI provider

## Analyze a photo

[Open NutriSnap](https://nutrisnap-backend.lin3598197.workers.dev/), choose a photo, then select **Analyze photo**. Check the estimate and adjust the serving size before saving. **Try demo** uses sample data without sending a photo.

Select the AI source above the photo or open **Settings**.

- **Cloudflare AI** is the default for new users. Both the website and the Android app send the photo to NutriSnap's Worker. You do not need a key or a server address.
- **Anthropic (BYOK)** uses your own API key, model and account quota. The app sends the photo and key directly to Anthropic. A failed request never switches providers automatically.

The browser stores the key in this tab's session storage. Switching back to Cloudflare and saving clears it. Android uses secure storage and migrates keys saved by earlier versions. To remove an Android key, select Cloudflare AI, tap **Forget saved Anthropic key**, then save. Meal history stays on the device.

## Cloudflare deployment

`wrangler.toml` targets the `nutrisnap-backend` Worker. It deploys `public/` and `src/worker.js` together. Workers AI runs `@cf/google/gemma-4-26b-a4b-it` through the AI binding. No Anthropic secret is needed on Cloudflare.

```sh
node --test tests/analysis.test.mjs
npx wrangler login
npx wrangler deploy
```

For development, run `npx wrangler dev`. Workers AI calls use your Cloudflare account. The public endpoint accepts `POST /api/analyze` with a JSON body containing an `image` field (base64 JPEG, PNG or WebP, up to 5,000,000 base64 characters). Web clients use the same origin. The rate limit is approximately 12 analyses per minute per client IP at each Cloudflare location.

## Android APK

Download `nutrisnap-apk` from the latest successful [Build APK run](https://github.com/lin3598197/NutriSnap/actions/workflows/build-apk.yml), unzip it and install `app-debug.apk`. The workflow generates the Android scaffold and adds internet access.

Run `flutter pub get` and `flutter test` in `flutter_app/` to test the app. For a self-hosted Worker, supply `--dart-define=NUTRISNAP_WORKER_URL=https://your-worker.example.com` at build time. The default build uses the live NutriSnap Worker above.

Nutrition values are estimates.
