/**
 * Mobile screens (P17): Toxen3's web build at 412x915, which is under its 768 px breakpoint.
 */
import type { ScreenSteps } from "./driver.ts";

export const MOBILE_SCREENS: Record<string, ScreenSteps> = {
  "m-player": async (driver) => {
    await driver.closePanel();
  },
  "m-panel": async (driver) => {
    await driver.openSection("songPanel");
  },
  "m-more-sheet": async (driver) => {
    await driver.closePanel();
    await driver.click(".mobile-navbar-tab", { text: "More" });
  },
  "m-hero": async (driver) => {
    await driver.closePanel();
    await driver.click(".mobile-mini-player");
  },
};
