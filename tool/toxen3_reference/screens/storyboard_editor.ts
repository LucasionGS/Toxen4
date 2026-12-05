/**
 * Storyboard editor screens (P7.1a): Toxen3's `StoryboardEditor` mode on the playing fixture song.
 */
import type { ScreenDriver, ScreenSteps } from "./driver.ts";

const SONG = "pGlassOrchard004";

/**
 * Switches to the storyboard editor on the fixture song, as Edit song's "Edit storyboard" does. The fixture's media is
 * a `.wav`, so the "Storyboard Warning" opens; it stays unless [keepWarning] is false, when Continue closes it.
 */
const openEditor = (keepWarning: boolean): ScreenSteps => async (driver) => {
  await driver.toxen(({ Toxen }, songUid: string) => {
    // deno-lint-ignore no-explicit-any
    const song = Toxen.songList.find((item: any) => item.uid === songUid);
    Toxen.setMode("StoryboardEditor", song);
  }, SONG);
  await driver.settle(1500);
  if (!keepWarning) await driver.click("button", { text: "Continue" });
  await driver.settle(800);
  await driver.dismissToasts();
};

/**
 * Presses and releases the left button on the canvas at canvas pixel ([x], [y]) (the canvas is 1920 by 200). The
 * editor reads the buttons once per frame, so the press is held for a few frames.
 */
async function clickCanvas(driver: ScreenDriver, x: number, y: number): Promise<void> {
  const point = await driver.page.evaluate(({ x, y }) => {
    const canvas = document.querySelector<HTMLCanvasElement>(".canvas-container canvas");
    if (!canvas) throw new Error("The storyboard canvas isn't mounted.");
    const box = canvas.getBoundingClientRect();
    return { x: box.left + x / canvas.width * box.width, y: box.top + y / canvas.height * box.height };
  }, { x, y });
  const dispatch = (type: string, buttons: number) =>
    driver.page.evaluate(({ type, buttons, point }) => {
      const canvas = document.querySelector<HTMLCanvasElement>(".canvas-container canvas")!;
      canvas.dispatchEvent(
        new MouseEvent(type, {
          bubbles: true,
          cancelable: true,
          clientX: point.x,
          clientY: point.y,
          button: 0,
          buttons,
        }),
      );
    }, { type, buttons, point });
  await dispatch("mousemove", 0);
  await driver.settle(150);
  await dispatch("mousedown", 1);
  await driver.settle(150);
  await dispatch("mouseup", 0);
  await driver.settle(800);
}

export const STORYBOARD_EDITOR_SCREENS: Record<string, ScreenSteps> = {
  "j-storyboard-editor": openEditor(false),
  "x-storyboard-warning": openEditor(true),
  // The first event's row, in the middle of the event (the text)
  "x-event-dialog": async (driver) => {
    await openEditor(false)(driver);
    await clickCanvas(driver, 960, 25);
  },
  "m-storyboard-editor": openEditor(false),
};
