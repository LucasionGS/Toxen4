#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <memory>
#include <string>
#include <vector>

#include "single_instance.h"
#include "taskbar_controls.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // |launch_arguments| are handed to Dart over the instance channel.
  FlutterWindow(const flutter::DartProject& project,
                std::vector<std::string> launch_arguments);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // This launch's arguments, until the instance channel takes them.
  std::vector<std::string> launch_arguments_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Launch and forwarded arguments for Dart (DSK-04, DL-02).
  std::unique_ptr<InstanceChannel> instance_channel_;

  // Thumbnail toolbar buttons and taskbar progress (DSK-13, DSK-14).
  std::unique_ptr<TaskbarControls> taskbar_controls_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
