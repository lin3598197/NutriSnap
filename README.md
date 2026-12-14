# 🍽️ NutriSnap (merryshipmas)

Snap a photo of your food → AI estimates calories and nutrients → log what you eat each day → see whether your diet is balanced.

## Features
- 📷 Take or upload a food photo; a Claude vision model estimates calories, protein, carbs, fat and fiber
- ⚖️ Adjust the portion, then add to today's log (breakfast / lunch / dinner / snack)
- 📊 Daily calorie progress plus macro and fiber progress bars
- 💯 Balance score with tips (macro ratio, fiber, calorie goal)
- 📅 Last 7 days calorie chart
- 🔒 Client-side only; data stays in your device (localStorage / shared preferences)

## Web version
Open `index.html` (or run `python -m http.server`). Enter your Anthropic API key under ⚙️ Settings to analyze photos; without a key, tap "Try demo".

## Flutter / Android APK
The Flutter version lives in `flutter_app/`. The `Build APK` GitHub Actions workflow builds it:
open the **Actions** tab → latest run → download the `nutrisnap-apk` artifact → install `app-debug.apk` on an Android phone.

> The API key is stored only on your device; for production, call the API through a backend proxy.
> Nutrition values are AI estimates, for reference only, not medical advice.
