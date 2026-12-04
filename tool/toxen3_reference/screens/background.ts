/**
 * Background stack screens (P12). The song and settings come from `parity_screens.json`: Copper Skyline has a centred,
 * underlined floating title that replaces the visualizer; Glass Orchard's storyboard runs a text, a pulse and a corner
 * pulse from 1:00 to 2:00; the dim screen sets `backgroundDim` 75 with background pulse on.
 */
import type { ScreenSteps } from "./driver.ts";

const playerOnly: ScreenSteps = async (driver) => {
  await driver.closePanel();
};

export const BACKGROUND_SCREENS: Record<string, ScreenSteps> = {
  "x-floating-title": playerOnly,
  "x-storyboard": playerOnly,
  "x-background-dim": playerOnly,
};
