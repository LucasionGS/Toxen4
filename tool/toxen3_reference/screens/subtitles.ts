/**
 * Subtitle screens (P7). Neon Tidepool plays at 01:21, inside the bold yellow cue of its `lyrics.tst`.
 */
import type { ScreenSteps } from "./driver.ts";

export const SUBTITLES_SCREENS: Record<string, ScreenSteps> = {
  "d-subtitles": async (driver) => {
    await driver.openSection("subtitleEditor");
  },
  "x-subtitles": async (driver) => {
    await driver.closePanel();
  },
};
