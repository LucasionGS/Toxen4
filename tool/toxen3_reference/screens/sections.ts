/// <reference lib="dom" />
/// <reference lib="deno.ns" />
/**
 * Import, About, Changes and What's New screens (P18). The change notes are Toxen3's own `changenotes.md`, served in
 * place of the GitHub URL.
 */
import type { ScreenSteps } from "./driver.ts";

export const SECTIONS_SCREENS: Record<string, ScreenSteps> = {
  "d-import": async (driver) => {
    await driver.openSection("importSong");
  },
  // Nothing plays, so the play-time counter stays at 0 and the statistics are the same every run
  "d-about": async (driver) => {
    await driver.openSection("stats");
  },
  "d-changes": async (driver) => {
    await driver.openSection("changelogs");
    await driver.page.waitForFunction(() => document.querySelectorAll("h1, h2").length > 2, null, { timeout: 10000 });
    await driver.settle();
  },
  // Shown at startup because `lastShownChangeNotesVersion` is empty
  "x-whats-new": async (driver) => {
    await driver.closePanel();
    await driver.page.waitForSelector(".mantine-Modal-content", { timeout: 10000 });
    await driver.settle();
  },
};
