# 🍽️ NutriSnap（merryshipmas）

拍一張食物照片 → AI 分析熱量與營養素 → 記錄每天吃了什麼 → 自動評估營養是否均衡。

## 功能
- 📷 拍照／上傳食物照片，由 Claude 視覺模型估算熱量、蛋白質、碳水、脂肪、纖維
- ⚖️ 可調整份量後加入今日紀錄（早餐／午餐／晚餐／點心）
- 📊 今日熱量進度、三大營養素與纖維進度條
- 💯 營養均衡分數與建議（巨量營養素比例、纖維、熱量）
- 📅 近 7 天熱量圖表
- 🔒 純前端，資料只存在瀏覽器 localStorage

## 使用
直接開啟 `index.html`（或 `python -m http.server`）。
在 ⚙️ 設定填入 Anthropic API Key 即可分析照片；未填 Key 可按「試用範例」體驗。

> 注意：Key 只存在本機瀏覽器，正式上線建議改由後端代理呼叫 API。

> 營養數值為 AI 估算，僅供參考，非醫療建議。

## Flutter / Android APK
The Flutter version lives in `flutter_app/`. The `Build APK` GitHub Actions workflow builds it:
open the **Actions** tab → latest run → download the `nutrisnap-apk` artifact → install `app-release.apk` on an Android phone.
