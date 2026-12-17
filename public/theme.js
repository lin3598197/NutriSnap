// Christmas theme. Loaded as a blocking script in <head> so the page never flashes the wrong colors.
// Until the user chooses in Settings, the theme is on during December (device date).
window.christmasTheme = {
  isOn() {
    let saved = null;
    try { saved = localStorage.getItem("christmas"); } catch { /* storage blocked: follow the date */ }
    return saved ? saved === "on" : new Date().getMonth() === 11;
  },
  set(on) {
    // Keep following the calendar unless the user actually changed the setting.
    if (on !== this.isOn()) localStorage.setItem("christmas", on ? "on" : "off");
    this.apply();
  },
  apply() { document.documentElement.classList.toggle("christmas", this.isOn()); },
};
window.christmasTheme.apply();
