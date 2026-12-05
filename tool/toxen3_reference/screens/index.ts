/**
 * Every screen's steps, by id. One file per area, matching `tool/parity_screens/screens/<area>_screens.dart`.
 */
import { ACCOUNT_SYNC_SCREENS } from "./account_sync.ts";
import { BACKGROUND_SCREENS } from "./background.ts";
import type { ScreenSteps } from "./driver.ts";
import { EDIT_SONG_SCREENS } from "./edit_song.ts";
import { MOBILE_SCREENS } from "./mobile.ts";
import { PANELS_SCREENS } from "./panels.ts";
import { SECTIONS_SCREENS } from "./sections.ts";
import { SETTINGS_SCREENS } from "./settings.ts";
import { SHELL_SCREENS } from "./shell.ts";
import { SONG_PANEL_SCREENS } from "./song_panel.ts";
import { STORYBOARD_EDITOR_SCREENS } from "./storyboard_editor.ts";
import { SUBTITLE_EDITOR_SCREENS } from "./subtitle_editor.ts";
import { SUBTITLES_SCREENS } from "./subtitles.ts";
import { WINDOW_SCREENS } from "./window.ts";

export const SCREEN_STEPS: Record<string, ScreenSteps> = {
  ...SHELL_SCREENS,
  ...WINDOW_SCREENS,
  ...SONG_PANEL_SCREENS,
  ...PANELS_SCREENS,
  ...SETTINGS_SCREENS,
  ...SECTIONS_SCREENS,
  ...SUBTITLES_SCREENS,
  ...SUBTITLE_EDITOR_SCREENS,
  ...STORYBOARD_EDITOR_SCREENS,
  ...ACCOUNT_SYNC_SCREENS,
  ...BACKGROUND_SCREENS,
  ...EDIT_SONG_SCREENS,
  ...MOBILE_SCREENS,
};
