/// <reference lib="dom" />
/// <reference lib="deno.ns" />
/**
 * Window screens (P6). Mini-player and fullscreen exist only in the desktop app, so these are emulated in the web build
 * with Toxen3's own body attributes at the right viewport (`docs/phase4-parcels.md`, "Defaults taken" 4).
 */
import type { ScreenDriver, ScreenSteps } from "./driver.ts";

/**
 * Removes the web build's `max-width: 768px` rules. The desktop build compiles without them (`ToxenIsWeb()` is false),
 * so a 300 px desktop window never gets the mobile layout.
 */
async function dropMobileRules(driver: ScreenDriver): Promise<void> {
  await driver.page.evaluate(() => {
    for (const sheet of [...document.styleSheets]) {
      const rules = sheet.cssRules;
      for (let i = rules.length - 1; i >= 0; i--) {
        const rule = rules[i];
        if (rule instanceof CSSMediaRule && /max-width:\s*768px/.test(rule.conditionText)) sheet.deleteRule(i);
      }
    }
  });
}

export const WINDOW_SCREENS: Record<string, ScreenSteps> = {
  // `Toxen.toggleMiniplayer` without the Electron window calls: the window is the 300x168 viewport
  "g-miniplayer": async (driver) => {
    await dropMobileRules(driver);
    await driver.closePanel();
    await driver.toxen(({ Toxen }) => {
      document.body.toggleAttribute("miniplayer", true);
      Toxen.musicControls?.forceUpdate?.();
      Toxen.musicControls?.update?.();
    });
    await driver.settle();
  },
  // `Toxen.toggleFullscreen` without the Electron window call
  "h-fullscreen": async (driver) => {
    await driver.closePanel();
    await driver.page.evaluate(() => document.body.toggleAttribute("fullscreen", true));
    await driver.settle();
  },
};
