#ifndef RUNNER_SINGLE_INSTANCE_H_
#define RUNNER_SINGLE_INSTANCE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>
#include <vector>

// Single instance (DSK-04) and toxen:// links (DL-02).
//
// The first Toxen holds a named mutex. A later launch finds the first one's
// window by the kWindowProperty mark, sends it its arguments with
// WM_COPYDATA and exits. The first one focuses its window and passes the
// arguments to Dart over InstanceChannel.

// Makes file arguments absolute, since the instance that handles them may run
// in another folder. Links (anything with "://") and options stay as they are.
std::vector<std::string> ResolveLaunchArguments(
    const std::vector<std::string>& arguments);

// Takes the single-instance mutex. Returns true when this is the only Toxen.
// Otherwise hands |arguments| to the running one and returns false; the
// caller then exits. Setting TOXEN_MULTI_INSTANCE skips the check.
bool AcquireSingleInstance(const std::vector<std::string>& arguments);

// Marks |window| as the window later launches send their arguments to.
void MarkInstanceWindow(HWND window);

// Removes the mark from |window|.
void UnmarkInstanceWindow(HWND window);

// Reads the arguments of a WM_COPYDATA from a later launch. Returns false
// when the message isn't one.
bool ReadForwardedArguments(const COPYDATASTRUCT* data,
                            std::vector<std::string>* arguments);

// Brings |window| forward: restores it when minimized and shows it when
// hidden.
void FocusInstanceWindow(HWND window);

// The dev.ionnet.toxen/instance method channel.
//
// getLaunchArguments  Dart -> runner: this launch's arguments. Launches
//                     forwarded before Dart asked follow right after it
// forwardArguments    runner -> Dart: one forwarded launch (list of strings)
class InstanceChannel {
 public:
  InstanceChannel(flutter::BinaryMessenger* messenger,
                  std::vector<std::string> launch_arguments);
  ~InstanceChannel();

  InstanceChannel(const InstanceChannel&) = delete;
  InstanceChannel& operator=(const InstanceChannel&) = delete;

  // Sends a forwarded launch to Dart, or keeps it until Dart is ready.
  void Forward(std::vector<std::string> arguments);

 private:
  void Send(const std::vector<std::string>& arguments);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::vector<std::string> launch_arguments_;
  std::vector<std::vector<std::string>> pending_;
  bool dart_ready_ = false;
};

#endif  // RUNNER_SINGLE_INSTANCE_H_
