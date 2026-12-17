/// App languages. Until the user picks one, the app follows the device language.
enum AppLang { en, zh }

/// Replaces `{name}` placeholders in [text] with the matching values from [args].
String fillTemplate(String text, Map<String, Object?> args) {
  var out = text;
  args.forEach((key, value) => out = out.replaceAll('{$key}', '$value'));
  return out;
}

/// The English text is the key. Anything without a Chinese entry is shown in English,
/// so a missing translation never breaks the screen.
String translate(AppLang lang, String en, [Map<String, Object?> args = const {}]) =>
    fillTemplate(lang == AppLang.zh ? (zhStrings[en] ?? en) : en, args);

/// Traditional Chinese (Taiwan).
const zhStrings = <String, String>{
  // App bar
  'Settings': '設定',
  'Switch language': '切換語言',
  'Switch to dark mode': '切換為深色模式',
  'Switch to light mode': '切換為淺色模式',

  // Today's nutrition
  'Today\'s nutrition': '今日營養',
  'Protein': '蛋白質',
  'Carbs': '碳水',
  'Fat': '脂肪',
  'Fiber': '纖維',
  'Balance score': '均衡分數',
  'Log your first meal to get started!': '記錄你的第一餐就開始吧!',
  'No macronutrients recorded yet.': '還沒有營養素紀錄。',
  '{name} is {pct}% of calories, {dir} (aim for {lo}-{hi}%)': '{name}佔熱量的 {pct}%,偏{dir}(建議 {lo}-{hi}%)',
  'low': '低',
  'high': '高',
  'Only {n}g fiber; eat more vegetables and whole grains': '纖維只有 {n} 克,多吃蔬菜和全穀類',
  'Calories are over your goal': '熱量超過你的目標',
  'Well balanced so far, keep it up 👍': '目前很均衡,繼續保持 👍',

  // Analyze a photo
  'Analyze a photo': '分析餐點照片',
  'NutriSnap · No key needed': 'NutriSnap · 免填金鑰',
  'Custom provider · {model}': '自訂 AI 服務 · {model}',
  'Camera': '相機',
  'Gallery': '相簿',
  'Try demo': '試用範例',
  'Analyze photo': '開始分析',
  'Analyzing…': '分析中…',
  'Done. Adjust the portion, then add to your log': '完成。調整份量後加入紀錄',
  'Demo mode: sample data below': '範例模式:以下是範例資料',
  'Added to today\'s log ✅': '已加入今日紀錄 ✅',
  'Analysis timed out. Try again.': '分析逾時,請再試一次。',
  'Could not connect. Check your internet connection.': '無法連線,請檢查網路。',
  'Could not analyze this photo. Try another image.': '無法分析這張照片,請換一張試試。',
  'Servings': '份數',
  'Calories': '熱量',
  'Ingredients: {items}. ': '食材:{items}。',
  'Add to today\'s log': '加入今日紀錄',
  'Breakfast': '早餐',
  'Lunch': '午餐',
  'Dinner': '晚餐',
  'Snack': '點心',

  // Log and backup
  'What I ate today': '今天吃了什麼',
  'No entries yet': '還沒有紀錄',
  '{kcal} kcal · P {p}g · C {c}g · F {f}g': '{kcal} kcal · 蛋白質 {p}g · 碳水 {c}g · 脂肪 {f}g',
  'Import meal backup': '匯入餐點備份',
  'No new meals to import.': '沒有可匯入的新餐點。',
  'Could not save the meal backup.': '無法儲存餐點備份。',
  'Imported {n} meal(s).': '已匯入 {n} 筆餐點。',
  'Choose a valid NutriSnap meal backup.': '請選擇有效的 NutriSnap 餐點備份。',
  'Could not read the meal backup.': '無法讀取餐點備份。',
  'Last 7 days (kcal)': '最近 7 天(kcal)',

  // Settings dialog
  'AI source': 'AI 來源',
  'Custom provider': '自訂 AI 服務',
  'Photos go to the NutriSnap server, which asks Claude to estimate nutrition. No API key needed.':
      '照片會傳到 NutriSnap 伺服器,由 Claude 估算營養。不需要 API 金鑰。',
  'Forget saved API key': '清除已儲存的 API 金鑰',
  'API format': 'API 格式',
  'OpenAI-compatible': 'OpenAI 相容',
  'API key': 'API 金鑰',
  'Model ID': '模型 ID',
  'Photos go directly to this provider and use your account. The model must accept image input. Your key is stored securely on this device.':
      '照片會直接傳給這個服務,並使用你自己的帳號額度。模型必須支援圖片輸入。金鑰會安全地儲存在這台裝置上。',
  'Daily calorie goal (kcal)': '每日熱量目標(kcal)',
  'Christmas theme': '聖誕主題',
  'Enter a positive number.': '請輸入大於 0 的數字。',
  'Enter a key or choose NutriSnap.': '請輸入金鑰,或改選 NutriSnap。',
  'Cancel': '取消',
  'Save': '儲存',
  'Could not open secure storage. Check AI settings before analyzing.': '無法開啟安全儲存空間,分析前請先檢查 AI 設定。',
  'Could not save your AI settings. Please try again.': '無法儲存你的 AI 設定,請再試一次。',

  // Analysis errors (analysis.dart)
  'Base URL must start with https:// and contain no credentials or query.': 'Base URL 必須以 https:// 開頭,且不可包含帳號密碼或查詢參數。',
  'Choose a JPEG, PNG or WebP image.': '請選擇 JPEG、PNG 或 WebP 圖片。',
  'Enter your API key or select the NutriSnap backend.': '請輸入你的 API 金鑰,或改選 NutriSnap 後端。',
  'Choose a smaller photo.': '請選擇較小的照片。',
  'Invalid analysis server.': '分析伺服器無效。',
  'Check your API key, Base URL and model in Settings.': '請到設定檢查 API 金鑰、Base URL 和模型。',
  'No food detected. Try a clearer photo.': '沒有偵測到食物,請換一張更清楚的照片。',
  'Too many requests. Try again later.': '請求太頻繁,請稍後再試。',
  'Analysis failed ({code}). Try again.': '分析失敗({code}),請再試一次。',

  // Demo meals
  'Chicken Drumstick Bento': '雞腿便當',
  'braised chicken leg': '滷雞腿',
  'white rice': '白飯',
  'stir-fried greens': '炒青菜',
  'braised egg': '滷蛋',
  'High in carbs and fat, light on vegetables.': '碳水和脂肪偏高,蔬菜偏少。',
  'Salmon Salad': '鮭魚沙拉',
  'grilled salmon': '烤鮭魚',
  'lettuce': '生菜',
  'tomato': '番茄',
  'avocado': '酪梨',
  'Plenty of protein and healthy fats; good fiber.': '蛋白質和好脂肪充足,纖維也不錯。',
  'Beef Noodle Soup': '牛肉麵',
  'beef shank': '牛腱',
  'noodles': '麵條',
  'greens': '青菜',
  'broth': '湯頭',
  'Broth may be high in sodium.': '湯頭的鈉可能偏高。',
};
