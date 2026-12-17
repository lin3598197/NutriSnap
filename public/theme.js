// Christmas theme. Loaded as a blocking script in <head> so the page never flashes the wrong colors.
// The theme is on by default; the user can turn it off in Settings.
window.christmasTheme = {
  isOn() {
    let saved = null;
    try { saved = localStorage.getItem("christmas"); } catch { /* storage blocked: use the default */ }
    return saved !== "off";
  },
  set(on) {
    // Save only a real change, so untouched devices keep following the default.
    if (on !== this.isOn()) localStorage.setItem("christmas", on ? "on" : "off");
    this.apply();
  },
  apply() { document.documentElement.classList.toggle("christmas", this.isOn()); },
};
window.christmasTheme.apply();
