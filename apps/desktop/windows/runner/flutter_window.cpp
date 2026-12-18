#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {
constexpr UINT kTrayCallbackMessage = WM_APP + 1;
constexpr UINT kTrayIconId = 1001;
constexpr int kQuickCaptureHotKeyId = 1002;
constexpr UINT_PTR kMenuOpenId = 2001;
constexpr UINT_PTR kMenuQuickCaptureId = 2002;
constexpr UINT_PTR kMenuExitId = 2003;
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

void FlutterWindow::SetupTrayIcon(HWND hwnd) {
  if (tray_added_ || !hwnd) return;
  ZeroMemory(&tray_icon_, sizeof(tray_icon_));
  tray_icon_.cbSize = sizeof(NOTIFYICONDATAW);
  tray_icon_.hWnd = hwnd;
  tray_icon_.uID = kTrayIconId;
  tray_icon_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  tray_icon_.uCallbackMessage = kTrayCallbackMessage;
  tray_icon_.hIcon = LoadIcon(GetModuleHandle(nullptr),
                              MAKEINTRESOURCE(IDI_APP_ICON));
  wcscpy_s(tray_icon_.szTip,
           L"\u56de\u54cd EchoTodo \u00b7 Alt+Shift+E \u5feb\u901f\u8bb0\u5f55");
  tray_added_ = Shell_NotifyIconW(NIM_ADD, &tray_icon_) != FALSE;
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_added_) return;
  Shell_NotifyIconW(NIM_DELETE, &tray_icon_);
  tray_added_ = false;
}

void FlutterWindow::RestoreFromTray(HWND hwnd) {
  if (!hwnd) return;
  ShowWindow(hwnd, IsIconic(hwnd) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(hwnd);
}

void FlutterWindow::ShowTrayMenu(HWND hwnd) {
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  AppendMenuW(menu, MF_STRING, kMenuOpenId, L"\u6253\u5f00\u56de\u54cd");
  AppendMenuW(menu, MF_STRING, kMenuQuickCaptureId,
              L"\u5feb\u901f\u8bb0\u5f55 (Alt+Shift+E)");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kMenuExitId, L"\u9000\u51fa\u56de\u54cd");

  POINT cursor{};
  GetCursorPos(&cursor);
  SetForegroundWindow(hwnd);
  UINT cmd = TrackPopupMenu(menu,
                            TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
                            cursor.x, cursor.y, 0, hwnd, nullptr);
  DestroyMenu(menu);

  if (cmd == kMenuOpenId) {
    RestoreFromTray(hwnd);
  } else if (cmd == kMenuQuickCaptureId) {
    RestoreFromTray(hwnd);
    if (window_channel_) {
      window_channel_->InvokeMethod("quickCapture", nullptr);
    }
  } else if (cmd == kMenuExitId) {
    allow_real_close_ = true;
    PostMessage(hwnd, WM_CLOSE, 0, 0);
  }
}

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  HWND hwnd = GetHandle();
  SetupTrayIcon(hwnd);
  if (hwnd) {
    RegisterHotKey(hwnd, kQuickCaptureHotKeyId,
                   MOD_ALT | MOD_SHIFT | MOD_NOREPEAT, 'E');
  }

  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "dev.echotodo/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        HWND hwnd = GetHandle();
        if (!hwnd) {
          result->Error("no_window", "Window handle unavailable");
          return;
        }
        const std::string& method = call.method_name();
        if (method == "startDrag") {
          ReleaseCapture();
          SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
          result->Success();
        } else if (method == "minimize") {
          ShowWindow(hwnd, SW_MINIMIZE);
          result->Success();
        } else if (method == "toggleMaximize") {
          ShowWindow(hwnd, IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
          result->Success(
              flutter::EncodableValue(static_cast<bool>(IsZoomed(hwnd))));
        } else if (method == "isMaximized") {
          result->Success(
              flutter::EncodableValue(static_cast<bool>(IsZoomed(hwnd))));
        } else if (method == "setMinimizeToTray") {
          if (const auto* enabled = std::get_if<bool>(call.arguments())) {
            minimize_to_tray_ = *enabled;
          }
          result->Success(flutter::EncodableValue(minimize_to_tray_));
        } else if (method == "exitApp") {
          allow_real_close_ = true;
          PostMessage(hwnd, WM_CLOSE, 0, 0);
          result->Success();
        } else if (method == "close") {
          PostMessage(hwnd, WM_CLOSE, 0, 0);
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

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
  if (HWND hwnd = GetHandle()) {
    UnregisterHotKey(hwnd, kQuickCaptureHotKeyId);
  }
  RemoveTrayIcon();
  window_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Handle native tray & hotkey messages before Flutter proc.
  if (message == kTrayCallbackMessage) {
    if (lparam == WM_LBUTTONUP || lparam == WM_LBUTTONDBLCLK) {
      RestoreFromTray(hwnd);
      return 0;
    }
    if (lparam == WM_RBUTTONUP) {
      ShowTrayMenu(hwnd);
      return 0;
    }
  } else if (message == WM_HOTKEY && wparam == kQuickCaptureHotKeyId) {
    RestoreFromTray(hwnd);
    if (window_channel_) {
      window_channel_->InvokeMethod("quickCapture", nullptr);
    }
    return 0;
  } else if (message == WM_CLOSE && minimize_to_tray_ && !allow_real_close_ &&
             tray_added_) {
    ShowWindow(hwnd, SW_HIDE);
    return 0;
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
    case WM_SIZE:
      if (window_channel_) {
        const bool zoomed = IsZoomed(hwnd) != FALSE;
        if (zoomed != last_maximized_) {
          last_maximized_ = zoomed;
          window_channel_->InvokeMethod(
              "maximizedChanged",
              std::make_unique<flutter::EncodableValue>(zoomed));
        }
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
