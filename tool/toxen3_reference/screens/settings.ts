/**
 * Settings screens (P15). The tab comes from Toxen3's tab memory in `localStorage` (`settings-tab-index`,
 * `settings-visuals-tab`), set before the panel mounts.
 */
import type { ScreenSteps } from "./driver.ts";

function settingsTab(tab: string, visualsTab?: string): ScreenSteps {
  return async (driver) => {
    await driver.setLocalStorage("settings-tab-index", tab);
    if (visualsTab) await driver.setLocalStorage("settings-visuals-tab", visualsTab);
    await driver.openSection("settings");
  };
}

export const SETTINGS_SCREENS: Record<string, ScreenSteps> = {
  "d-settings-general": settingsTab("General"),
  "d-settings-sidepanel": settingsTab("Sidepanel"),
  "d-settings-controls": settingsTab("Controls"),
  "d-settings-window": settingsTab("Window"),
  "d-settings-visuals-theme": settingsTab("Visuals", "theme"),
  "d-settings-visuals-background": settingsTab("Visuals", "background"),
  "d-settings-visuals-visualizer": settingsTab("Visuals", "visualizer"),
  "d-settings-visuals-effects": settingsTab("Visuals", "effects"),
  "d-settings-performance": settingsTab("Performance"),
  "d-settings-advanced": settingsTab("Advanced"),
};
