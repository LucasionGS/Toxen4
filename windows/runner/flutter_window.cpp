#include "flutter_window.h"

#include <optional>
#include <utility>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             std::vector<std::string> launch_arguments)
    : project_(project), launch_arguments_(std::move(launch_arguments)) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  flutter::BinaryMessenger* messenger =
      flutter_controller_->engine()->messenger();
  instance_channel_ = std::make_unique<InstanceChannel>(
      messenger, std::move(launch_arguments_));
  taskbar_controls_ = std::make_unique<TaskbarControls>(messenger, GetHandle());
  MarkInstanceWindow(GetHandle());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  UnmarkInstanceWindow(GetHandle());
  // The channels go before the engine they were made on
  taskbar_controls_ = nullptr;
  instance_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // A later launch's arguments (DSK-04)
  if (message == WM_COPYDATA && instance_channel_) {
    std::vector<std::string> arguments;
    if (ReadForwardedArguments(reinterpret_cast<const COPYDATASTRUCT*>(lparam),
                               &arguments)) {
      FocusInstanceWindow(hwnd);
      instance_channel_->Forward(std::move(arguments));
      return TRUE;
    }
  }
  if (taskbar_controls_) {
    LRESULT taskbar_result = 0;
    if (taskbar_controls_->HandleMessage(message, wparam, lparam,
                                         &taskbar_result)) {
      return taskbar_result;
    }
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
