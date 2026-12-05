#include "taskbar_controls.h"

#include <flutter/standard_method_codec.h>

#include <initializer_list>
#include <string>
#include <variant>

#include "resource.h"

namespace {

constexpr char kChannelName[] = "dev.ionnet.toxen/taskbar";
constexpr UINT kButtonPrevious = 1;
constexpr UINT kButtonPlayPause = 2;
constexpr UINT kButtonNext = 3;
constexpr UINT kButtonCount = 3;
// Steps of the progress bar
constexpr ULONGLONG kProgressTotal = 1000;

HICON LoadButtonIcon(int id) {
  return static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(id), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON),
      LR_DEFAULTCOLOR));
}

// The value of |key| in |map|, or nullptr when it is missing or not a |T|.
template <typename T>
const T* MapValue(const flutter::EncodableMap& map, const char* key) {
  auto entry = map.find(flutter::EncodableValue(std::string(key)));
  if (entry == map.end()) return nullptr;
  return std::get_if<T>(&entry->second);
}

}  // namespace

TaskbarControls::TaskbarControls(flutter::BinaryMessenger* messenger,
                                 HWND window)
    : window_(window),
      taskbar_created_message_(
          ::RegisterWindowMessageW(L"TaskbarButtonCreated")),
      icon_previous_(LoadButtonIcon(IDI_THUMB_PREVIOUS)),
      icon_play_(LoadButtonIcon(IDI_THUMB_PLAY)),
      icon_pause_(LoadButtonIcon(IDI_THUMB_PAUSE)),
      icon_next_(LoadButtonIcon(IDI_THUMB_NEXT)),
      channel_(std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, kChannelName,
          &flutter::StandardMethodCodec::GetInstance())) {
  // Explorer runs unelevated; let its messages through if Toxen is elevated
  if (taskbar_created_message_ != 0) {
    ::ChangeWindowMessageFilterEx(window_, taskbar_created_message_,
                                  MSGFLT_ALLOW, nullptr);
  }
  ::ChangeWindowMessageFilterEx(window_, WM_COMMAND, MSGFLT_ALLOW, nullptr);

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const auto* arguments =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (call.method_name() == "setPlaying") {
          if (arguments == nullptr) {
            result->Error("bad-arguments", "setPlaying needs a map.");
            return;
          }
          const bool* playing = MapValue<bool>(*arguments, "playing");
          const bool* has_song = MapValue<bool>(*arguments, "hasSong");
          playing_ = playing != nullptr && *playing;
          has_song_ = has_song != nullptr && *has_song;
          UpdateButtons();
          result->Success();
        } else if (call.method_name() == "setProgress") {
          if (arguments == nullptr) {
            result->Error("bad-arguments", "setProgress needs a map.");
            return;
          }
          const std::string* state = MapValue<std::string>(*arguments, "state");
          const double* value = MapValue<double>(*arguments, "value");
          if (state != nullptr && *state == "normal") {
            progress_state_ = ProgressState::kNormal;
          } else if (state != nullptr && *state == "paused") {
            progress_state_ = ProgressState::kPaused;
          } else {
            progress_state_ = ProgressState::kNone;
          }
          progress_ = value != nullptr ? *value : 0;
          if (progress_ < 0) progress_ = 0;
          if (progress_ > 1) progress_ = 1;
          ApplyProgress();
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
}

TaskbarControls::~TaskbarControls() {
  channel_->SetMethodCallHandler(nullptr);
  if (taskbar_ != nullptr) taskbar_->Release();
  for (HICON icon : {icon_previous_, icon_play_, icon_pause_, icon_next_}) {
    if (icon != nullptr) ::DestroyIcon(icon);
  }
}

bool TaskbarControls::HandleMessage(UINT message, WPARAM wparam,
                                    LPARAM lparam, LRESULT* result) {
  if (taskbar_created_message_ != 0 && message == taskbar_created_message_) {
    Attach();
    *result = 0;
    return true;
  }
  if (message != WM_COMMAND || HIWORD(wparam) != THBN_CLICKED) return false;
  const char* button = nullptr;
  switch (LOWORD(wparam)) {
    case kButtonPrevious:
      button = "previous";
      break;
    case kButtonPlayPause:
      button = "playPause";
      break;
    case kButtonNext:
      button = "next";
      break;
    default:
      return false;
  }
  channel_->InvokeMethod(
      "buttonPressed",
      std::make_unique<flutter::EncodableValue>(std::string(button)));
  *result = 0;
  return true;
}

void TaskbarControls::Attach() {
  if (taskbar_ == nullptr) {
    if (FAILED(::CoCreateInstance(CLSID_TaskbarList, nullptr,
                                  CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&taskbar_)))) {
      taskbar_ = nullptr;
      return;
    }
    if (FAILED(taskbar_->HrInit())) {
      taskbar_->Release();
      taskbar_ = nullptr;
      return;
    }
  }
  THUMBBUTTON buttons[kButtonCount] = {};
  FillButtons(buttons);
  HRESULT added = taskbar_->ThumbBarAddButtons(window_, kButtonCount, buttons);
  // A repeated TaskbarButtonCreated on the same taskbar: they already exist
  if (FAILED(added)) {
    added = taskbar_->ThumbBarUpdateButtons(window_, kButtonCount, buttons);
  }
  buttons_added_ = SUCCEEDED(added);
  ApplyProgress();
}

void TaskbarControls::UpdateButtons() {
  if (taskbar_ == nullptr || !buttons_added_) return;
  THUMBBUTTON buttons[kButtonCount] = {};
  FillButtons(buttons);
  taskbar_->ThumbBarUpdateButtons(window_, kButtonCount, buttons);
}

void TaskbarControls::FillButtons(THUMBBUTTON* buttons) const {
  const DWORD song_flags = has_song_ ? THBF_ENABLED : THBF_DISABLED;
  struct Button {
    UINT id;
    HICON icon;
    const wchar_t* tooltip;
    DWORD flags;
  };
  const Button specs[kButtonCount] = {
      {kButtonPrevious, icon_previous_, L"Previous Track", song_flags},
      {kButtonPlayPause, playing_ ? icon_pause_ : icon_play_,
       playing_ ? L"Pause" : L"Play", THBF_ENABLED},
      {kButtonNext, icon_next_, L"Next Track", song_flags},
  };
  for (UINT i = 0; i < kButtonCount; i++) {
    buttons[i].dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
    buttons[i].iId = specs[i].id;
    buttons[i].hIcon = specs[i].icon;
    buttons[i].dwFlags = static_cast<THUMBBUTTONFLAGS>(specs[i].flags);
    wcscpy_s(buttons[i].szTip, specs[i].tooltip);
  }
}

void TaskbarControls::ApplyProgress() {
  if (taskbar_ == nullptr) return;
  if (progress_state_ == ProgressState::kNone) {
    taskbar_->SetProgressState(window_, TBPF_NOPROGRESS);
    return;
  }
  // Setting the value switches the bar to normal, so the state goes last
  const ULONGLONG completed =
      static_cast<ULONGLONG>(progress_ * kProgressTotal + 0.5);
  taskbar_->SetProgressValue(window_, completed, kProgressTotal);
  taskbar_->SetProgressState(window_, progress_state_ == ProgressState::kPaused
                                          ? TBPF_PAUSED
                                          : TBPF_NORMAL);
}
