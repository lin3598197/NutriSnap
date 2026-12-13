"use strict";
const $ = (id) => document.getElementById(id);
const store = {
  get(k, d) { try { return JSON.parse(localStorage.getItem(k)) ?? d; } catch { return d; } },
  set(k, v) { localStorage.setItem(k, JSON.stringify(v)); },
};
const MODEL = "claude-sonnet-5-5";
const GOALS = { fiber: 25 }; // g/day
const DEMOS = [
  { name: "雞腿便當", items: ["滷雞腿", "白飯", "炒青菜", "滷蛋"], kcal: 820, protein: 38, carbs: 98, fat: 28, fiber: 4, note: "碳水與油脂偏高，蔬菜偏少。" },
  { name: "鮭魚沙拉", items: ["烤鮭魚", "生菜", "番茄", "酪梨"], kcal: 480, protein: 31, carbs: 16, fat: 32, fiber: 9, note: "蛋白質與好油脂充足，纖維佳。" },
  { name: "牛肉麵", items: ["牛腱", "麵條", "青菜", "湯"], kcal: 700, protein: 32, carbs: 92, fat: 22, fiber: 5, note: "湯頭鈉含量可能偏高。" },
];

let current = null; // last analysis (per 1 serving)
let imageData = null; // data URL (resized)

const today = () => new Date().toLocaleDateString("sv"); // YYYY-MM-DD
const getLog = () => store.get("log", {});
const getSettings = () => ({ key: "", kcal: 2000, ...store.get("settings", {}) });

function resize(file, max = 1024) {
  return new Promise((res, rej) => {
    const img = new Image();
    img.onload = () => {
      const s = Math.min(1, max / Math.max(img.width, img.height));
      const c = document.createElement("canvas");
      c.width = Math.round(img.width * s); c.height = Math.round(img.height * s);
      c.getContext("2d").drawImage(img, 0, 0, c.width, c.height);
      res(c.toDataURL("image/jpeg", 0.8));
    };
    img.onerror = rej;
    img.src = URL.createObjectURL(file);
  });
}

async function analyze(dataUrl, key) {
  const prompt = `你是營養師。分析這張食物照片，估計「一份」的營養。只輸出 JSON，不要其他文字：
{"name":"料理名稱(繁體中文)","items":["食材1","食材2"],"kcal":數字,"protein":克,"carbs":克,"fat":克,"fiber":克,"note":"一句話營養評語(繁體中文)"}
若照片不是食物，回傳 {"error":"不是食物"}。`;
  const r = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-api-key": key,
      "anthropic-version": "2023-06-01",
      "anthropic-dangerous-direct-browser-access": "true",
    },
    body: JSON.stringify({
      model: MODEL, max_tokens: 600,
      messages: [{ role: "user", content: [
        { type: "image", source: { type: "base64", media_type: "image/jpeg", data: dataUrl.split(",")[1] } },
        { type: "text", text: prompt },
      ] }],
    }),
  });
  if (!r.ok) throw new Error(`API 錯誤 ${r.status}：${(await r.text()).slice(0, 120)}`);
  const txt = (await r.json()).content.map((b) => b.text || "").join("");
  const m = txt.match(/\{[\s\S]*\}/);
  if (!m) throw new Error("無法解析回應");
  const j = JSON.parse(m[0]);
  if (j.error) throw new Error(j.error);
  return j;
}

function setStatus(msg, err) { const s = $("status"); s.textContent = msg; s.className = err ? "err" : ""; }

function showResult(a) {
  current = a;
  $("result").hidden = false;
  $("r-name").textContent = a.name;
  $("r-note").textContent = (a.items?.length ? "食材：" + a.items.join("、") + "。 " : "") + (a.note || "");
  renderResultTable();
}
function scaled(a, k) {
  return { kcal: Math.round(a.kcal * k), protein: +(a.protein * k).toFixed(1), carbs: +(a.carbs * k).toFixed(1), fat: +(a.fat * k).toFixed(1), fiber: +(a.fiber * k).toFixed(1) };
}
function renderResultTable() {
  const s = scaled(current, +$("r-scale").value || 1);
  $("r-table").innerHTML = `<tr><th>營養素</th><th>含量</th></tr>
    <tr><td>熱量</td><td>${s.kcal} kcal</td></tr><tr><td>蛋白質</td><td>${s.protein} g</td></tr>
    <tr><td>碳水化合物</td><td>${s.carbs} g</td></tr><tr><td>脂肪</td><td>${s.fat} g</td></tr>
    <tr><td>膳食纖維</td><td>${s.fiber} g</td></tr>`;
}

function addEntry() {
  const k = +$("r-scale").value || 1;
  const log = getLog(); const d = today();
  (log[d] ||= []).push({ id: Date.now(), meal: $("r-meal").value, name: current.name, img: imageData ? thumb : null, ...scaled(current, k) });
  store.set("log", log);
  $("result").hidden = true; setStatus("已加入今日紀錄 ✅");
  render();
}
let thumb = null;
async function makeThumb(dataUrl) {
  return new Promise((res) => {
    const i = new Image();
    i.onload = () => { const c = document.createElement("canvas"); c.width = c.height = 96;
      const s = Math.min(i.width, i.height); c.getContext("2d").drawImage(i, (i.width - s) / 2, (i.height - s) / 2, s, s, 0, 0, 96, 96);
      res(c.toDataURL("image/jpeg", 0.6)); };
    i.src = dataUrl;
  });
}

function totals(entries) {
  return entries.reduce((t, e) => ({ kcal: t.kcal + e.kcal, protein: t.protein + e.protein, carbs: t.carbs + e.carbs, fat: t.fat + e.fat, fiber: t.fiber + e.fiber }), { kcal: 0, protein: 0, carbs: 0, fat: 0, fiber: 0 });
}

// Balance score: macro energy split vs ideal, fiber, calories vs goal.
function balance(t, goal) {
  if (!t.kcal) return { score: null, tips: ["先記錄第一餐吧！"] };
  const e = { p: t.protein * 4, c: t.carbs * 4, f: t.fat * 9 };
  const sum = e.p + e.c + e.f || 1;
  const pct = { p: e.p / sum * 100, c: e.c / sum * 100, f: e.f / sum * 100 };
  const range = { p: [15, 25], c: [45, 60], f: [20, 35] };
  let score = 100; const tips = [];
  const name = { p: "蛋白質", c: "碳水", f: "脂肪" };
  for (const k of ["p", "c", "f"]) {
    const [lo, hi] = range[k];
    const off = pct[k] < lo ? lo - pct[k] : pct[k] > hi ? pct[k] - hi : 0;
    score -= off * 1.2;
    if (off) tips.push(`${name[k]}佔 ${Math.round(pct[k])}%，${pct[k] < lo ? "偏低" : "偏高"}（建議 ${lo}-${hi}%）`);
  }
  if (t.fiber < GOALS.fiber * 0.6) { score -= 10; tips.push(`纖維僅 ${t.fiber.toFixed(0)}g，多吃蔬菜、全穀`); }
  const r = t.kcal / goal;
  if (r > 1.1) { score -= Math.min(20, (r - 1.1) * 50); tips.push("熱量已超過目標"); }
  if (!tips.length) tips.push("目前很均衡，繼續保持 👍");
  return { score: Math.max(0, Math.round(score)), tips };
}

function render() {
  const st = getSettings(); const log = getLog(); const entries = log[today()] || [];
  const t = totals(entries);
  $("today-label").textContent = new Date().toLocaleDateString("zh-TW", { month: "long", day: "numeric", weekday: "long" });
  $("kcal-now").textContent = Math.round(t.kcal); $("kcal-goal").textContent = st.kcal;
  const kb = $("kcal-bar"); kb.style.width = Math.min(100, t.kcal / st.kcal * 100) + "%"; kb.className = t.kcal > st.kcal ? "over" : "";
  const goals = { protein: Math.round(st.kcal * 0.2 / 4), carbs: Math.round(st.kcal * 0.5 / 4), fat: Math.round(st.kcal * 0.3 / 9), fiber: GOALS.fiber };
  const defs = [["蛋白質", "protein", "--p"], ["碳水", "carbs", "--c"], ["脂肪", "fat", "--f"], ["纖維", "fiber", "--fi"]];
  $("macros").innerHTML = defs.map(([n, k, c]) => `<div class="m"><span>${n}</span><div class="bar"><i style="width:${Math.min(100, t[k] / goals[k] * 100)}%;background:var(${c})"></i></div><span>${Math.round(t[k])} / ${goals[k]} g</span></div>`).join("");
  const b = balance(t, st.kcal);
  const sc = $("score"); sc.textContent = b.score ?? "--"; sc.className = "score" + (b.score == null ? "" : b.score < 50 ? " low" : b.score < 75 ? " mid" : "");
  $("tips").innerHTML = b.tips.map((x) => `<li>${x}</li>`).join("");
  $("meals").innerHTML = entries.length ? entries.map((e) => `<li>${e.img ? `<img src="${e.img}" alt="">` : `<img alt="">`}<div class="t"><b>${e.meal}｜${e.name}</b><small>${e.kcal} kcal · 蛋白 ${e.protein}g · 碳水 ${e.carbs}g · 脂 ${e.fat}g</small></div><button data-id="${e.id}" aria-label="刪除">✕</button></li>`).join("") : `<li class="empty">還沒有紀錄</li>`;
  const days = [...Array(7)].map((_, i) => { const d = new Date(); d.setDate(d.getDate() - 6 + i); return d; });
  const vals = days.map((d) => Math.round(totals(log[d.toLocaleDateString("sv")] || []).kcal));
  const mx = Math.max(st.kcal, ...vals);
  $("week").innerHTML = days.map((d, i) => `<div>${vals[i]}<i style="height:${vals[i] / mx * 100}%"></i>${d.getMonth() + 1}/${d.getDate()}</div>`).join("");
}

$("file").addEventListener("change", async (ev) => {
  const f = ev.target.files[0]; if (!f) return;
  imageData = await resize(f); thumb = await makeThumb(imageData);
  $("preview").src = imageData; $("preview").hidden = false; $("drop-hint").hidden = true;
  $("btn-analyze").disabled = false; $("result").hidden = true; setStatus("");
});
$("btn-analyze").addEventListener("click", async () => {
  const key = getSettings().key;
  if (!key) { setStatus("請先在 ⚙️ 設定填入 API Key，或按「試用範例」", true); return; }
  $("btn-analyze").disabled = true; setStatus("分析中…");
  try { showResult(await analyze(imageData, key)); setStatus("完成，可調整份量後加入紀錄"); }
  catch (e) { setStatus(e.message, true); }
  finally { $("btn-analyze").disabled = false; }
});
$("btn-demo").addEventListener("click", () => {
  const d = DEMOS[Math.floor(Math.random() * DEMOS.length)];
  imageData = null; thumb = null; showResult(d); setStatus("示範模式：以下為範例資料");
});
$("r-scale").addEventListener("input", () => current && renderResultTable());
$("btn-add").addEventListener("click", addEntry);
$("meals").addEventListener("click", (ev) => {
  const id = ev.target.dataset.id; if (!id) return;
  const log = getLog(); log[today()] = (log[today()] || []).filter((e) => String(e.id) !== id); store.set("log", log); render();
});
$("btn-settings").addEventListener("click", () => { const s = getSettings(); $("s-key").value = s.key; $("s-kcal").value = s.kcal; $("dlg").showModal(); });
$("s-save").addEventListener("click", () => { store.set("settings", { key: $("s-key").value.trim(), kcal: +$("s-kcal").value || 2000 }); setTimeout(render); });
render();
