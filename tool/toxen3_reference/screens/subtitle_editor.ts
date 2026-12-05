/**
 * Subtitle editor screens (P7): Toxen3's `SubtitlesEditor` mode on the playing fixture song.
 */
import type { ScreenSteps } from "./driver.ts";

/**
 * Switches to the subtitle editor on the fixture song [uid], as the Subtitles section's "Open Subtitle Editor" does,
 * and waits for the file to be read and the cue list to render.
 */
const openEditor = (uid: string): ScreenSteps => async (driver) => {
  await driver.toxen(async ({ Toxen }, songUid: string) => {
    // deno-lint-ignore no-explicit-any
    const song = Toxen.songList.find((item: any) => item.uid === songUid);
    Toxen.setMode("SubtitlesEditor", song);
    await Toxen.subtitleEditor.start(song);
  }, uid);
  await driver.settle(1200);
  await driver.dismissToasts();
};

export const SUBTITLE_EDITOR_SCREENS: Record<string, ScreenSteps> = {
  "k-subtitle-editor": openEditor("pNeonTidepool003"),
  "k-subtitle-editor-empty": openEditor("pAuroraDrift0001"),
  "m-subtitle-editor": openEditor("pNeonTidepool003"),
};
