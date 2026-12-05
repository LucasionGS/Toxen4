#include "single_instance.h"

#include <flutter/standard_method_codec.h>

#include <utility>

#include "utils.h"

namespace {

constexpr wchar_t kMutexName[] = L"Local\\dev.ionnet.toxen.single-instance";
constexpr wchar_t kWindowProperty[] = L"dev.ionnet.toxen.instance-window";
constexpr wchar_t kMultiInstanceVariable[] = L"TOXEN_MULTI_INSTANCE";
constexpr char kChannelName[] = "dev.ionnet.toxen/instance";
// Marks a WM_COPYDATA as a forwarded launch ("Toxn")
constexpr ULONG_PTR kCopyDataId = 0x546F786E;
// Larger messages aren't a launch's arguments
constexpr DWORD kMaxCopyDataSize = 1 << 20;
// A later launch waits up to 5 seconds for the first one's window
constexpr int kFindWindowAttempts = 50;
constexpr DWORD kFindWindowDelayMs = 100;
constexpr UINT kSendTimeoutMs = 5000;

// Held for the life of the process; Windows releases it on exit
HANDLE g_instance_mutex = nullptr;

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int size = static_cast<int>(utf8.size());
  const int length = ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                           utf8.data(), size, nullptr, 0);
  if (length <= 0) return std::wstring();
  std::wstring utf16(length, L'\0');
  ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8.data(), size,
                        &utf16[0], length);
  return utf16;
}

BOOL CALLBACK FindMarkedWindow(HWND window, LPARAM found) {
  if (::GetPropW(window, kWindowProperty) == nullptr) return TRUE;
  *reinterpret_cast<HWND*>(found) = window;
  return FALSE;
}

// The first instance's window, waiting while it starts up.
HWND FindInstanceWindow() {
  for (int attempt = 0; attempt < kFindWindowAttempts; attempt++) {
    HWND found = nullptr;
    ::EnumWindows(FindMarkedWindow, reinterpret_cast<LPARAM>(&found));
    if (found != nullptr) return found;
    ::Sleep(kFindWindowDelayMs);
  }
  return nullptr;
}

flutter::EncodableValue ToList(const std::vector<std::string>& strings) {
  flutter::EncodableList list;
  for (const std::string& value : strings) {
    list.push_back(flutter::EncodableValue(value));
  }
  return flutter::EncodableValue(list);
}

}  // namespace

std::vector<std::string> ResolveLaunchArguments(
    const std::vector<std::string>& arguments) {
  std::vector<std::string> resolved;
  for (const std::string& argument : arguments) {
    if (argument.empty()) continue;
    if (argument[0] == '-' || argument.find("://") != std::string::npos) {
      resolved.push_back(argument);
      continue;
    }
    const std::wstring path = Utf16FromUtf8(argument);
    const DWORD length = ::GetFullPathNameW(path.c_str(), 0, nullptr, nullptr);
    if (path.empty() || length == 0) {
      resolved.push_back(argument);
      continue;
    }
    std::wstring full(length, L'\0');
    const DWORD written =
        ::GetFullPathNameW(path.c_str(), length, &full[0], nullptr);
    if (written == 0 || written >= length) {
      resolved.push_back(argument);
      continue;
    }
    full.resize(written);
    resolved.push_back(Utf8FromUtf16(full.c_str()));
  }
  return resolved;
}

bool AcquireSingleInstance(const std::vector<std::string>& arguments) {
  if (::GetEnvironmentVariableW(kMultiInstanceVariable, nullptr, 0) > 0) {
    return true;
  }
  g_instance_mutex = ::CreateMutexW(nullptr, FALSE, kMutexName);
  // Without the mutex there is no telling, so run as usual
  if (g_instance_mutex == nullptr) return true;
  if (::GetLastError() != ERROR_ALREADY_EXISTS) return true;

  // Toxen already runs: hand it this launch, even an empty one, which only
  // brings its window forward
  HWND window = FindInstanceWindow();
  if (window == nullptr) return false;

  std::string payload;
  for (const std::string& argument : arguments) {
    payload.append(argument);
    payload.push_back('\0');
  }
  COPYDATASTRUCT data = {};
  data.dwData = kCopyDataId;
  data.cbData = static_cast<DWORD>(payload.size());
  data.lpData = payload.empty() ? nullptr : &payload[0];

  // Lets the first instance take the foreground, which Windows only allows
  // the process the user just started
  DWORD process_id = 0;
  ::GetWindowThreadProcessId(window, &process_id);
  if (process_id != 0) ::AllowSetForegroundWindow(process_id);

  DWORD_PTR result = 0;
  ::SendMessageTimeoutW(window, WM_COPYDATA, 0,
                        reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG,
                        kSendTimeoutMs, &result);
  return false;
}

void MarkInstanceWindow(HWND window) {
  ::SetPropW(window, kWindowProperty,
             reinterpret_cast<HANDLE>(static_cast<INT_PTR>(1)));
  // Also accept launches from a less privileged process
  ::ChangeWindowMessageFilterEx(window, WM_COPYDATA, MSGFLT_ALLOW, nullptr);
}

void UnmarkInstanceWindow(HWND window) {
  ::RemovePropW(window, kWindowProperty);
}

bool ReadForwardedArguments(const COPYDATASTRUCT* data,
                            std::vector<std::string>* arguments) {
  if (data == nullptr || data->dwData != kCopyDataId) return false;
  if (data->cbData > kMaxCopyDataSize) return false;
  if (data->cbData > 0 && data->lpData == nullptr) return false;
  const char* bytes = static_cast<const char*>(data->lpData);
  std::string current;
  for (DWORD i = 0; i < data->cbData; i++) {
    if (bytes[i] != '\0') {
      current.push_back(bytes[i]);
      continue;
    }
    if (!current.empty()) arguments->push_back(current);
    current.clear();
  }
  if (!current.empty()) arguments->push_back(current);
  return true;
}

void FocusInstanceWindow(HWND window) {
  if (::IsIconic(window)) {
    ::ShowWindow(window, SW_RESTORE);
  } else if (!::IsWindowVisible(window)) {
    ::ShowWindow(window, SW_SHOW);
  }
  ::SetForegroundWindow(window);
}

InstanceChannel::InstanceChannel(flutter::BinaryMessenger* messenger,
                                 std::vector<std::string> launch_arguments)
    : channel_(std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, kChannelName,
          &flutter::StandardMethodCodec::GetInstance())),
      launch_arguments_(std::move(launch_arguments)) {
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() != "getLaunchArguments") {
          result->NotImplemented();
          return;
        }
        result->Success(ToList(launch_arguments_));
        if (dart_ready_) return;
        // Launches forwarded during startup follow the launch arguments
        dart_ready_ = true;
        for (const std::vector<std::string>& arguments : pending_) {
          Send(arguments);
        }
        pending_.clear();
      });
}

InstanceChannel::~InstanceChannel() {
  channel_->SetMethodCallHandler(nullptr);
}

void InstanceChannel::Forward(std::vector<std::string> arguments) {
  if (dart_ready_) {
    Send(arguments);
  } else {
    pending_.push_back(std::move(arguments));
  }
}

void InstanceChannel::Send(const std::vector<std::string>& arguments) {
  channel_->InvokeMethod(
      "forwardArguments",
      std::make_unique<flutter::EncodableValue>(ToList(arguments)));
}
