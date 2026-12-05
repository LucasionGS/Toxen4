#ifndef RUNNER_TASKBAR_CONTROLS_H_
#define RUNNER_TASKBAR_CONTROLS_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>
#include <shobjidl.h>

#include <memory>

// The taskbar button of the main window (DSK-13, DSK-14): previous,
// play/pause and next in the thumbnail toolbar, and the progress bar over the
// icon, through ITaskbarList3.
//
// The dev.ionnet.toxen/taskbar method channel:
// setPlaying     Dart -> runner: {playing: bool, hasSong: bool}
// setProgress    Dart -> runner: {state: "none" | "normal" | "paused",
//                value: double 0 to 1}
// buttonPressed  runner -> Dart: "previous", "playPause" or "next"
//
// The taskbar takes buttons only after it sent "TaskbarButtonCreated", and
// sends it again when Explorer restarts, so the state is kept and applied
// each time.
class TaskbarControls {
 public:
  TaskbarControls(flutter::BinaryMessenger* messenger, HWND window);
  ~TaskbarControls();

  TaskbarControls(const TaskbarControls&) = delete;
  TaskbarControls& operator=(const TaskbarControls&) = delete;

  // Handles the taskbar's messages to the window. Returns true, with
  // |result| set, when the message was one of them.
  bool HandleMessage(UINT message, WPARAM wparam, LPARAM lparam,
                     LRESULT* result);

 private:
  enum class ProgressState { kNone, kNormal, kPaused };

  // Connects to the taskbar and adds the buttons.
  void Attach();
  void UpdateButtons();
  void ApplyProgress();
  void FillButtons(THUMBBUTTON* buttons) const;

  HWND window_;
  UINT taskbar_created_message_;
  ITaskbarList3* taskbar_ = nullptr;
  bool buttons_added_ = false;
  HICON icon_previous_;
  HICON icon_play_;
  HICON icon_pause_;
  HICON icon_next_;

  bool playing_ = false;
  bool has_song_ = false;
  ProgressState progress_state_ = ProgressState::kNone;
  double progress_ = 0;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_TASKBAR_CONTROLS_H_
