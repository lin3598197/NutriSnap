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

Download the APK from [GitHub Releases](https://github.com/lin3598197/NutriSnap/releases/latest). Release APKs share a signing certificate and the package name `com.nutrisnap.nutrisnap`. Install a newer Release APK over an earlier Release APK to keep your meals and settings.

If you have an APK from the old GitHub Actions artifacts, save your meal history before switching to Releases. The old debug builds used a different certificate.

1. Enable USB debugging and connect the Android device while the old APK is still installed. On Windows, with Android Platform Tools on your PATH, run `powershell -File scripts/export-legacy-meals.ps1` from the repository. The script exports only meal history to `NutriSnap-meals.json`. If you have multiple devices, pass `-Serial` with the device from `adb devices`.
2. Confirm the backup file exists and copy it to a folder on your phone such as Downloads. Keep a copy outside the app.
3. Uninstall the old debug app, install the Release APK, and select **Import meal backup** below the meal list to restore the file.

Maintainers create a Release by pushing a tag such as `v1.2.0` for a commit on `main`. Set `version` in `flutter_app/pubspec.yaml` to match the tag and use `major × 1,000,000 + minor × 1,000 + patch` as the build number. The workflow tests, signs and verifies the APK before publishing. It uses the existing `ANDROID_SIGNING_KEYSTORE` and `ANDROID_SIGNING_PASSWORD` Actions secrets. Keep a secure backup of the original keystore and its password for future builds.

Run `flutter pub get` and `flutter test` in `flutter_app/` to test the app. For a self-hosted Worker, supply `--dart-define=NUTRISNAP_WORKER_URL=https://your-worker.example.com` at build time. The default build uses the live NutriSnap Worker above.

Nutrition values are estimates.
