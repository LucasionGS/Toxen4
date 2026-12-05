#include "protocol_registration.h"

#include <windows.h>

#include <cwchar>
#include <string>

// Debug builds never register, and would warn about the unused helpers
#ifndef _DEBUG
namespace {

constexpr wchar_t kProtocolKey[] = L"Software\\Classes\\toxen";
constexpr wchar_t kCommandKey[] = L"Software\\Classes\\toxen\\shell\\open\\command";
constexpr wchar_t kIconKey[] = L"Software\\Classes\\toxen\\DefaultIcon";

// The path of this executable, or an empty string.
std::wstring ExecutablePath() {
  std::wstring path(MAX_PATH, L'\0');
  for (;;) {
    const DWORD length = ::GetModuleFileNameW(
        nullptr, &path[0], static_cast<DWORD>(path.size()));
    if (length == 0) return std::wstring();
    if (length < path.size()) {
      path.resize(length);
      return path;
    }
    path.resize(path.size() * 2);
  }
}

// The registered open command, or an empty string when there is none.
std::wstring RegisteredCommand() {
  DWORD size = 0;
  if (::RegGetValueW(HKEY_CURRENT_USER, kCommandKey, nullptr, RRF_RT_REG_SZ,
                     nullptr, nullptr, &size) != ERROR_SUCCESS ||
      size == 0) {
    return std::wstring();
  }
  std::wstring command(size / sizeof(wchar_t), L'\0');
  if (::RegGetValueW(HKEY_CURRENT_USER, kCommandKey, nullptr, RRF_RT_REG_SZ,
                     nullptr, &command[0], &size) != ERROR_SUCCESS) {
    return std::wstring();
  }
  command.resize(wcsnlen(command.c_str(), command.size()));
  return command;
}

// Whether |command| ("C:\...\toxen.exe" "%1") starts an executable that
// exists.
bool CommandTargetExists(const std::wstring& command) {
  std::wstring target;
  if (!command.empty() && command[0] == L'"') {
    const size_t end = command.find(L'"', 1);
    if (end == std::wstring::npos) return false;
    target = command.substr(1, end - 1);
  } else {
    target = command.substr(0, command.find(L' '));
  }
  if (target.empty()) return false;
  const DWORD attributes = ::GetFileAttributesW(target.c_str());
  return attributes != INVALID_FILE_ATTRIBUTES &&
         (attributes & FILE_ATTRIBUTE_DIRECTORY) == 0;
}

bool SetString(const wchar_t* key, const wchar_t* name,
               const std::wstring& value) {
  return ::RegSetKeyValueW(
             HKEY_CURRENT_USER, key, name, REG_SZ, value.c_str(),
             static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t))) ==
         ERROR_SUCCESS;
}

}  // namespace
#endif

void RegisterProtocolIfMissing() {
#ifndef _DEBUG
  if (CommandTargetExists(RegisteredCommand())) return;
  const std::wstring executable = ExecutablePath();
  if (executable.empty()) return;
  const std::wstring quoted = L"\"" + executable + L"\"";
  // Failing leaves links unregistered; Toxen itself works either way. The
  // command goes last, so a half-written key is retried on the next start
  if (!SetString(kProtocolKey, nullptr, L"URL:Toxen")) return;
  if (!SetString(kProtocolKey, L"URL Protocol", L"")) return;
  if (!SetString(kIconKey, nullptr, quoted + L",0")) return;
  SetString(kCommandKey, nullptr, quoted + L" \"%1\"");
#endif
}
