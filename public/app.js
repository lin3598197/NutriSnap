import { analyzePhoto, defaultModel, defaultBaseUrl, providerEndpoint } from "./nutrition.js";
const $ = (id) => document.getElementById(id);
const store = {
  get(k, d) { try { return JSON.parse(localStorage.getItem(k)) ?? d; } catch { return d; } },
  set(k, v) { localStorage.setItem(k, JSON.stringify(v)); },
};
const GOALS = { fiber: 25 }; // g/day
const escapeHtml = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
const DEMOS = [
  { name: "Chicken Drumstick Bento", items: ["braised chicken leg", "white rice", "stir-fried greens", "braised egg"], kcal: 820, protein: 38, carbs: 98, fat: 28, fiber: 4, note: "High in carbs and fat, light on vegetables." },
  { name: "Salmon Salad", items: ["grilled salmon", "lettuce", "tomato", "avocado"], kcal: 480, protein: 31, carbs: 16, fat: 32, fiber: 9, note: "Plenty of protein and healthy fats; good fiber." },
  { name: "Beef Noodle Soup", items: ["beef shank", "noodles", "greens", "broth"], kcal: 700, protein: 32, carbs: 92, fat: 22, fiber: 5, note: "Broth may be high in sodium." },
];

let current = null; // last analysis (per 1 serving)
let imageData = null; // data URL (resized)

const today = () => new Date().toLocaleDateString("sv"); // YYYY-MM-DD
const getLog = () => store.get("log", {});
const getSettings = () => ({ kcal: 2000, ...store.get("settings", {}) });

function resize(file, max = 1024) {
  return new Promise((res, rej) => {
    const img = new Image();
    img.onload = () => {
      URL.revokeObjectURL(img.src);
      const s = Math.min(1, max / Math.max(img.width, img.height));
      const c = document.createElement("canvas");
      c.width = Math.round(img.width * s); c.height = Math.round(img.height * s);
      c.getContext("2d").drawImage(img, 0, 0, c.width, c.height);
      res(c.toDataURL("image/jpeg", 0.8));
    };
    img.onerror = () => { URL.revokeObjectURL(img.src); rej(); };
    img.src = URL.createObjectURL(file);
  });
}

function setBusy(busy) {
  for (const id of ["file", "btn-demo", "btn-settings", "btn-source"]) $(id).disabled = busy;
  $("btn-analyze").disabled = busy || !imageData;
}

function setStatus(msg, err) { const s = $("status"); s.textContent = msg; s.className = err ? "err" : ""; }

function showResult(a) {
  current = a;
  $("r-scale").value = "1";
  $("result").hidden = false;
  $("r-name").textContent = a.name;
  $("r-note").textContent = (a.items?.length ? "Ingredients: " + a.items.join(", ") + ". " : "") + (a.note || "");
  renderResultTable();
}
function scaled(a, k) {
  return { kcal: Math.round(a.kcal * k), protein: +(a.protein * k).toFixed(1), carbs: +(a.carbs * k).toFixed(1), fat: +(a.fat * k).toFixed(1), fiber: +(a.fiber * k).toFixed(1) };
}
function renderResultTable() {
  const s = scaled(current, +$("r-scale").value || 1);
  $("r-table").innerHTML = `<tr><th>Nutrient</th><th>Amount</th></tr>
    <tr><td>Calories</td><td>${s.kcal} kcal</td></tr><tr><td>Protein</td><td>${s.protein} g</td></tr>
    <tr><td>Carbohydrates</td><td>${s.carbs} g</td></tr><tr><td>Fat</td><td>${s.fat} g</td></tr>
    <tr><td>Fiber</td><td>${s.fiber} g</td></tr>`;
}

function addEntry() {
  const k = +$("r-scale").value || 1;
  const log = getLog(); const d = today();
  (log[d] ||= []).push({ id: Date.now(), meal: $("r-meal").value, name: current.name, img: imageData ? thumb : null, ...scaled(current, k) });
  store.set("log", log);
  $("result").hidden = true; setStatus("Added to today's log ✅");
  render();
}
let thumb = null;
async function makeThumb(dataUrl) {
  return new Promise((res, rej) => {
    const i = new Image();
    i.onerror = rej;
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
  if (!t.kcal) return { score: null, tips: ["Log your first meal to get started!"] };
  const e = { p: t.protein * 4, c: t.carbs * 4, f: t.fat * 9 };
  const sum = e.p + e.c + e.f || 1;
  const pct = { p: e.p / sum * 100, c: e.c / sum * 100, f: e.f / sum * 100 };
  const range = { p: [15, 25], c: [45, 60], f: [20, 35] };
  let score = 100; const tips = [];
  const name = { p: "Protein", c: "Carbs", f: "Fat" };
  for (const k of ["p", "c", "f"]) {
    const [lo, hi] = range[k];
    const off = pct[k] < lo ? lo - pct[k] : pct[k] > hi ? pct[k] - hi : 0;
    score -= off * 1.2;
    if (off) tips.push(`${name[k]} is ${Math.round(pct[k])}% of calories, ${pct[k] < lo ? "low" : "high"} (aim for ${lo}-${hi}%)`);
  }
  if (t.fiber < GOALS.fiber * 0.6) { score -= 10; tips.push(`Only ${t.fiber.toFixed(0)}g fiber; eat more vegetables and whole grains`); }
  const r = t.kcal / goal;
  if (r > 1.1) { score -= Math.min(20, (r - 1.1) * 50); tips.push("Calories are over your goal"); }
  if (!tips.length) tips.push("Well balanced so far, keep it up 👍");
  return { score: Math.max(0, Math.round(score)), tips };
}

function render() {
  const st = getSettings(); const log = getLog(); const entries = log[today()] || [];
  $("btn-source").textContent = st.aiMode === "byok"
    ? (sessionStorage.getItem("anthropicKey") ? "Custom provider · " + (st.model || defaultModel) : "Custom provider · Add key or switch AI")
    : "NutriSnap · Ready to use";
  const t = totals(entries);
  $("today-label").textContent = new Date().toLocaleDateString("en-US", { month: "long", day: "numeric", weekday: "long" });
  $("kcal-now").textContent = Math.round(t.kcal); $("kcal-goal").textContent = st.kcal;
  const kb = $("kcal-bar"); kb.style.width = Math.min(100, t.kcal / st.kcal * 100) + "%"; kb.className = t.kcal > st.kcal ? "over" : "";
  const goals = { protein: Math.round(st.kcal * 0.2 / 4), carbs: Math.round(st.kcal * 0.5 / 4), fat: Math.round(st.kcal * 0.3 / 9), fiber: GOALS.fiber };
  const defs = [["Protein", "protein", "--p"], ["Carbs", "carbs", "--c"], ["Fat", "fat", "--f"], ["Fiber", "fiber", "--fi"]];
  $("macros").innerHTML = defs.map(([n, k, c]) => `<div class="m"><span>${n}</span><div class="bar"><i style="width:${Math.min(100, t[k] / goals[k] * 100)}%;background:var(${c})"></i></div><span>${Math.round(t[k])} / ${goals[k]} g</span></div>`).join("");
  const b = balance(t, st.kcal);
  const sc = $("score"); sc.textContent = b.score ?? "--"; sc.className = "score" + (b.score == null ? "" : b.score < 50 ? " low" : b.score < 75 ? " mid" : "");
  $("tips").innerHTML = b.tips.map((x) => `<li>${x}</li>`).join("");
  $("meals").innerHTML = entries.length ? entries.map((e) => `<li>${e.img ? `<img src="${escapeHtml(e.img)}" alt="">` : `<img alt="">`}<div class="t"><b>${escapeHtml(e.meal)} | ${escapeHtml(e.name)}</b><small>${e.kcal} kcal · P ${e.protein}g · C ${e.carbs}g · F ${e.fat}g</small></div><button data-id="${escapeHtml(e.id)}" aria-label="Delete">✕</button></li>`).join("") : `<li class="empty">No entries yet</li>`;
  const days = [...Array(7)].map((_, i) => { const d = new Date(); d.setDate(d.getDate() - 6 + i); return d; });
  const vals = days.map((d) => Math.round(totals(log[d.toLocaleDateString("sv")] || []).kcal));
  const mx = Math.max(st.kcal, ...vals);
  $("week").innerHTML = days.map((d, i) => `<div>${vals[i]}<i style="height:${vals[i] / mx * 100}%"></i>${d.getMonth() + 1}/${d.getDate()}</div>`).join("");
}

$("file").addEventListener("change", async (ev) => {
  const f = ev.target.files[0]; if (!f) return;
  ev.target.value = "";
  imageData = null;
  current = null;
  $("result").hidden = true;
  $("preview").hidden = true;
  $("drop-hint").hidden = false;
  setBusy(true);
  try {
    const resized = await resize(f);
    thumb = await makeThumb(resized);
    imageData = resized;
    $("preview").src = resized;
    $("preview").hidden = false;
    $("drop-hint").hidden = true;
    setStatus("");
  } catch { setStatus("Could not open this photo. Try another image.", true); }
  finally { setBusy(false); }
});
$("btn-analyze").addEventListener("click", async () => {
  if (!imageData) return;
  const settings = getSettings();
  const key = settings.aiMode === "byok" ? sessionStorage.getItem("anthropicKey") : null;
  if (settings.aiMode === "byok" && !key) {
    openSettings();
    $("s-key").focus();
    return;
  }
  setBusy(true);
  $("result").hidden = true;
  setStatus("Analyzing…");
  try {
    showResult(await analyzePhoto(imageData.split(",")[1], settings, key));
    setStatus("Done. Adjust the portion, then add to your log");
  } catch (e) {
    setStatus(e.name === "TimeoutError" ? "Analysis timed out. Try again." : e.message, true);
  } finally { setBusy(false); }
});
$("btn-demo").addEventListener("click", () => {
  const d = DEMOS[Math.floor(Math.random() * DEMOS.length)];
  imageData = null; thumb = null;
  $("preview").hidden = true; $("drop-hint").hidden = false;
  setBusy(false); showResult(d); setStatus("Demo mode: sample data below");
});
$("r-scale").addEventListener("input", () => current && renderResultTable());
$("btn-add").addEventListener("click", addEntry);
$("meals").addEventListener("click", (ev) => {
  const id = ev.target.dataset.id; if (!id) return;
  const log = getLog(); log[today()] = (log[today()] || []).filter((e) => String(e.id) !== id); store.set("log", log); render();
});
const BYOK_HTML = `
      <label>API format <select id="s-format"><option value="anthropic">Anthropic Messages</option><option value="openai">OpenAI-compatible</option></select></label>
      <label>Base URL <input type="url" id="s-base" placeholder="https://api.anthropic.com" spellcheck="false" autocomplete="off"></label>
      <label>Credential <input type="text" id="s-key" class="secret" autocomplete="off" autocapitalize="off" spellcheck="false"></label>
      <label>Model ID <input type="text" id="s-model" placeholder="claude-sonnet-5-5" spellcheck="false"></label>
      <p class="note">Your photo goes directly to this provider and uses your own quota. It must accept image input. Your credential stays in this tab until you close it or switch back to NutriSnap.</p>`;
// The custom-provider fields are created on first use, so the page has no credential field until then.
function ensureByok() {
  if ($("s-key")) return;
  $("s-byok").innerHTML = BYOK_HTML;
  $("s-key").addEventListener("input", () => $("s-key").setCustomValidity(""));
  $("s-base").addEventListener("input", () => $("s-base").setCustomValidity(""));
}
function updateMode() {
  ensureByok();
  const byok = $("s-mode").value === "byok";
  $("s-byok").hidden = !byok;
  $("s-backend").hidden = byok;
  $("s-key").required = byok;
  $("s-base").required = byok;
  $("s-key").setCustomValidity("");
  $("s-base").setCustomValidity("");
}
function openSettings() {
  ensureByok();
  const s = getSettings();
  $("s-kcal").value = s.kcal;
  $("s-mode").value = s.aiMode === "byok" ? "byok" : "backend";
  $("s-key").value = sessionStorage.getItem("anthropicKey") || "";
  $("s-model").value = s.model || defaultModel;
  $("s-format").value = s.format === "openai" ? "openai" : "anthropic";
  $("s-base").value = s.baseUrl || defaultBaseUrl;
  $("s-christmas").checked = window.christmasTheme.isOn();
  updateMode();
  $("s-key").type = "password";
  $("dlg").showModal();
}
$("s-mode").addEventListener("change", updateMode);
$("btn-settings").addEventListener("click", openSettings);
$("btn-source").addEventListener("click", openSettings);
$("s-cancel").addEventListener("click", () => $("dlg").close());
$("dlg").addEventListener("close", () => { $("s-key").value = ""; $("s-key").type = "text"; });
$("settings-form").addEventListener("submit", (event) => {
  const aiMode = $("s-mode").value;
  const key = $("s-key").value.trim();
  if (aiMode === "byok" && !key) {
    event.preventDefault();
    $("s-key").setCustomValidity("Enter a key or choose NutriSnap.");
    $("s-key").reportValidity();
    return;
  }
  const format = $("s-format").value;
  const baseUrl = $("s-base").value.trim();
  if (aiMode === "byok") {
    try { providerEndpoint(baseUrl, format); }
    catch (e) {
      event.preventDefault();
      $("s-base").setCustomValidity(e.message);
      $("s-base").reportValidity();
      return;
    }
  }
  if (aiMode === "byok") sessionStorage.setItem("anthropicKey", key);
  else sessionStorage.removeItem("anthropicKey");
  store.set("settings", {
    kcal: +$("s-kcal").value, aiMode, format, baseUrl: baseUrl || defaultBaseUrl,
    model: $("s-model").value.trim() || defaultModel,
  });
  window.christmasTheme.set($("s-christmas").checked);
  setStatus("");
  render();
});
window.addEventListener("storage", (event) => {
  if (event.key === "christmas") window.christmasTheme.apply();
  if (event.key === "settings") {
    if (getSettings().aiMode !== "byok") sessionStorage.removeItem("anthropicKey");
    render();
  }
});
render();
