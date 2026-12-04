/// <reference lib="dom" />
/// <reference lib="deno.ns" />
/**
 * Shell screens (P5): player, idle, panel sides, loading screen. On the web build Toxen3 starts with the Music panel
 * open; the desktop app starts with it closed, so the player screens close it.
 */
import type { ScreenSteps } from "./driver.ts";

export const SHELL_SCREENS: Record<string, ScreenSteps> = {
  "a-player": async (driver) => {
    await driver.closePanel();
  },
  "b-player-no-icons": async (driver) => {
    await driver.closePanel();
  },
  "c-inactive": async (driver) => {
    await driver.closePanel();
    await driver.goIdle();
  },
  "e-panel-right": async (driver) => {
    await driver.openSection("songPanel");
  },
  "f-panel-vertical": async (driver) => {
    await driver.openSection("songPanel");
  },
  // The library reload of "Reload Library", held after three of the eight songs: "Loading songs... 3/8"
  "i-loading": async (driver) => {
    await driver.closePanel();
    await driver.page.evaluate(() => {
      (globalThis as unknown as { __parityHoldLibrary: boolean }).__parityHoldLibrary = true;
    });
    await driver.toxen(({ Toxen }) => {
      Toxen.loadSongs();
    });
    await driver.page.waitForFunction(() => document.querySelector(".toxen-loading-screen-content")?.textContent?.includes("3/"));
    await driver.settle();
  },
};
