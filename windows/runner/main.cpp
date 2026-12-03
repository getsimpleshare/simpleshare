#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

// Enforce Per-Monitor V2 DPI awareness before any window/monitor call,
// ensuring MSIX-packaged builds render at native display pixels without DWM blur.
void EnablePerMonitorDpiAwareness() {
  HMODULE user32 = ::GetModuleHandleW(L"user32.dll");
  if (user32 != nullptr) {
    using SetDpiContextFn = BOOL(WINAPI*)(DPI_AWARENESS_CONTEXT);
    auto set_context = reinterpret_cast<SetDpiContextFn>(
        ::GetProcAddress(user32, "SetProcessDpiAwarenessContext"));
    if (set_context != nullptr &&
        set_context(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)) {
      return;
    }
  }
  HMODULE shcore = ::LoadLibraryW(L"shcore.dll");
  if (shcore != nullptr) {
    using SetDpiAwarenessFn = HRESULT(WINAPI*)(int);
    auto set_awareness = reinterpret_cast<SetDpiAwarenessFn>(
        ::GetProcAddress(shcore, "SetProcessDpiAwareness"));
    if (set_awareness != nullptr) {
      constexpr int kProcessPerMonitorDpiAware = 2;
      set_awareness(kProcessPerMonitorDpiAware);
    }
    ::FreeLibrary(shcore);
  }
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  EnablePerMonitorDpiAwareness();

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"SimpleShare", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
