#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cmath>
#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {
constexpr UINT kTrayCallbackMessage = WM_APP + 1;
constexpr UINT kTrayIconId = 1001;
constexpr int kQuickCaptureHotKeyId = 1002;
constexpr UINT_PTR kTransitionTimerId = 1003;
constexpr double kFadeOutMs = 75.0;
constexpr double kSettleMs = 35.0;
constexpr double kFadeInMs = 155.0;
constexpr UINT_PTR kMenuOpenId = 2001;
constexpr UINT_PTR kMenuQuickCaptureId = 2002;
constexpr UINT_PTR kMenuExitId = 2003;
constexpr UINT_PTR kMenuMiniModeId = 2004;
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
  const WORD primary_lang = PRIMARYLANGID(GetUserDefaultUILanguage());
  const wchar_t* tip = L"EchoTodo \u00b7 Alt+Shift+E Quick Capture";
  if (primary_lang == LANG_CHINESE) {
    tip = L"\u56de\u54cd EchoTodo \u00b7 Alt+Shift+E \u5feb\u901f\u8bb0\u5f55";
  } else if (primary_lang == LANG_JAPANESE) {
    tip = L"EchoTodo \u00b7 Alt+Shift+E \u30af\u30a4\u30c3\u30af\u30e1\u30e2";
  } else if (primary_lang == LANG_KOREAN) {
    tip = L"EchoTodo \u00b7 Alt+Shift+E \uac04\ud3b8 \uae30\ub85d";
  }
  wcscpy_s(tray_icon_.szTip, tip);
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

void FlutterWindow::ApplyAlpha(HWND hwnd, double alpha) {
  if (!hwnd) return;
  const double clamped = std::clamp(alpha, 0.0, 1.0);
  LONG_PTR ex_style = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
  if (clamped >= 0.995 && transition_phase_ == 0) {
    if (ex_style & WS_EX_LAYERED) {
      SetLayeredWindowAttributes(hwnd, 0, 255, LWA_ALPHA);
      SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex_style & ~WS_EX_LAYERED);
    }
  } else {
    if (!(ex_style & WS_EX_LAYERED)) {
      SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex_style | WS_EX_LAYERED);
    }
    const BYTE byte_alpha = static_cast<BYTE>(std::lround(clamped * 255.0));
    SetLayeredWindowAttributes(hwnd, 0, byte_alpha, LWA_ALPHA);
  }
}

void FlutterWindow::SetWindowOpacity(HWND hwnd, double opacity) {
  if (!hwnd) return;
  mini_opacity_ = std::clamp(opacity, 0.55, 1.0);
  ApplyAlpha(hwnd, mini_opacity_);
}

void FlutterWindow::SetAlwaysOnTop(HWND hwnd, bool enabled) {
  if (!hwnd) return;
  always_on_top_ = enabled;
  SetWindowPos(hwnd, enabled ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  if (window_channel_) {
    window_channel_->InvokeMethod(
        "alwaysOnTopChanged",
        std::make_unique<flutter::EncodableValue>(always_on_top_));
  }
}

void FlutterWindow::StartResize(HWND hwnd, const std::string& edge) {
  if (!hwnd || IsZoomed(hwnd)) return;
  WPARAM hit = 0;
  if (edge == "left") {
    hit = HTLEFT;
  } else if (edge == "right") {
    hit = HTRIGHT;
  } else if (edge == "top") {
    hit = HTTOP;
  } else if (edge == "bottom") {
    hit = HTBOTTOM;
  } else if (edge == "topLeft") {
    hit = HTTOPLEFT;
  } else if (edge == "topRight") {
    hit = HTTOPRIGHT;
  } else if (edge == "bottomLeft") {
    hit = HTBOTTOMLEFT;
  } else if (edge == "bottomRight") {
    hit = HTBOTTOMRIGHT;
  }
  if (hit == 0) return;
  ReleaseCapture();
  SendMessage(hwnd, WM_NCLBUTTONDOWN, hit, 0);
}

void FlutterWindow::StopTransition(HWND hwnd) {
  if (transition_phase_ == 0) return;
  transition_phase_ = 0;
  if (hwnd) {
    KillTimer(hwnd, kTransitionTimerId);
  }
}

void FlutterWindow::StartTransition(HWND hwnd, const RECT& target, bool to_mini,
                                    bool maximize_after) {
  if (!hwnd) return;
  StopTransition(hwnd);
  const double scale = FlutterDesktopGetDpiForMonitor(
                           MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST)) /
                       96.0;
  transition_target_ = target;
  transition_to_mini_ = to_mini;
  transition_maximize_after_ = maximize_after;
  transition_start_alpha_ = to_mini ? 1.0 : mini_opacity_;
  transition_target_alpha_ = to_mini ? mini_opacity_ : 1.0;
  transition_slide_px_ = static_cast<int>(std::lround(12.0 * scale));
  transition_phase_ = 1;
  transition_start_ms_ = GetTickCount64();
  SetTimer(hwnd, kTransitionTimerId, 14, nullptr);
  TickTransition(hwnd);
}

void FlutterWindow::TickTransition(HWND hwnd) {
  if (!hwnd || transition_phase_ == 0) return;
  const ULONGLONG now = GetTickCount64();
  const double elapsed = static_cast<double>(now - transition_start_ms_);

  if (transition_phase_ == 1) {
    // Phase 1: fast GPU-composited fade out (no HWND resize!)
    const double t = std::clamp(elapsed / kFadeOutMs, 0.0, 1.0);
    ApplyAlpha(hwnd, transition_start_alpha_ * (1.0 - t));
    if (t >= 1.0) {
      // Perform the single resize & Flutter UI switch while invisible (alpha=0)
      mini_mode_ = transition_to_mini_;
      always_on_top_ = transition_to_mini_;
      if (transition_to_mini_ && IsZoomed(hwnd)) {
        ShowWindow(hwnd, SW_RESTORE);
      }
      if (window_channel_) {
        window_channel_->InvokeMethod(
            "miniModeChanged",
            std::make_unique<flutter::EncodableValue>(mini_mode_));
        window_channel_->InvokeMethod(
            "alwaysOnTopChanged",
            std::make_unique<flutter::EncodableValue>(always_on_top_));
      }
      if (!transition_to_mini_ && transition_maximize_after_) {
        SetWindowPos(hwnd, HWND_NOTOPMOST, transition_target_.left,
                     transition_target_.top,
                     transition_target_.right - transition_target_.left,
                     transition_target_.bottom - transition_target_.top,
                     SWP_NOACTIVATE | SWP_SHOWWINDOW);
        ShowWindow(hwnd, SW_MAXIMIZE);
      } else {
        const int start_y =
            transition_target_.top +
            (transition_to_mini_ ? -transition_slide_px_ : transition_slide_px_);
        SetWindowPos(hwnd,
                     transition_to_mini_ ? HWND_TOPMOST : HWND_NOTOPMOST,
                     transition_target_.left, start_y,
                     transition_target_.right - transition_target_.left,
                     transition_target_.bottom - transition_target_.top,
                     SWP_NOACTIVATE | SWP_SHOWWINDOW);
      }
      transition_phase_ = 2;
      transition_start_ms_ = now;
    }
    return;
  }

  if (transition_phase_ == 2) {
    // Phase 2: brief 2-frame invisible settle so Flutter finishes painting at final size
    if (elapsed >= kSettleMs) {
      transition_phase_ = 3;
      transition_start_ms_ = now;
    }
    return;
  }

  if (transition_phase_ == 3) {
    // Phase 3: silky GPU-composited fade-in + gentle slide (SWP_NOSIZE, zero relayout!)
    const double t = std::clamp(elapsed / kFadeInMs, 0.0, 1.0);
    const double inv = 1.0 - t;
    const double ease = 1.0 - inv * inv * inv;  // easeOutCubic

    if (!(!transition_to_mini_ && transition_maximize_after_)) {
      const int offset = static_cast<int>(
          std::lround(transition_slide_px_ * (1.0 - ease)));
      const int y =
          transition_target_.top + (transition_to_mini_ ? -offset : offset);
      SetWindowPos(hwnd,
                   transition_to_mini_ ? HWND_TOPMOST : HWND_NOTOPMOST,
                   transition_target_.left, y, 0, 0,
                   SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
    }
    ApplyAlpha(hwnd, transition_target_alpha_ * ease);

    if (t >= 1.0) {
      const double final_alpha = transition_target_alpha_;
      StopTransition(hwnd);
      ApplyAlpha(hwnd, final_alpha);
    }
  }
}

void FlutterWindow::SetMiniMode(HWND hwnd, bool enabled) {
  if (!hwnd) return;
  if (transition_phase_ == 0 && mini_mode_ == enabled) return;
  if (transition_phase_ != 0 && transition_to_mini_ == enabled) return;
  StopTransition(hwnd);

  HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  const double scale = FlutterDesktopGetDpiForMonitor(monitor) / 96.0;

  MONITORINFO mi{};
  mi.cbSize = sizeof(MONITORINFO);
  RECT work{0, 0, 1280, 800};
  if (GetMonitorInfoW(monitor, &mi)) {
    work = mi.rcWork;
  }

  if (enabled) {
    saved_maximized_ = IsZoomed(hwnd) != FALSE;
    WINDOWPLACEMENT wp{};
    wp.length = sizeof(WINDOWPLACEMENT);
    if (GetWindowPlacement(hwnd, &wp)) {
      saved_rect_ = wp.rcNormalPosition;
      has_saved_rect_ = true;
    } else if (GetWindowRect(hwnd, &saved_rect_)) {
      has_saved_rect_ = true;
    }

    const int width = static_cast<int>(std::lround(mini_width_ * scale));
    const int height = static_cast<int>(std::lround(mini_height_ * scale));
    const int margin = static_cast<int>(std::lround(16.0 * scale));
    RECT target{};
    target.left = work.right - width - margin;
    target.top = work.top + margin;
    target.right = target.left + width;
    target.bottom = target.top + height;

    StartTransition(hwnd, target, true, false);
  } else {
    RECT cur{};
    if (GetWindowRect(hwnd, &cur) && scale > 0.0) {
      mini_width_ =
          std::clamp((cur.right - cur.left) / scale, 260.0, 720.0);
      mini_height_ =
          std::clamp((cur.bottom - cur.top) / scale, 300.0, 960.0);
    }

    RECT target{};
    if (has_saved_rect_) {
      target = saved_rect_;
    } else {
      const int w = static_cast<int>(std::lround(1220.0 * scale));
      const int h = static_cast<int>(std::lround(760.0 * scale));
      target.left = work.left + ((work.right - work.left) - w) / 2;
      target.top = work.top + ((work.bottom - work.top) - h) / 2;
      target.right = target.left + w;
      target.bottom = target.top + h;
    }

    StartTransition(hwnd, target, false, saved_maximized_);
  }
}

void FlutterWindow::ShowTrayMenu(HWND hwnd) {
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  const WORD primary_lang = PRIMARYLANGID(GetUserDefaultUILanguage());
  const wchar_t* label_open = L"Open EchoTodo";
  const wchar_t* label_restore = L"Restore Full Window";
  const wchar_t* label_mini = L"Top-Right Sticky Note";
  const wchar_t* label_capture = L"Quick Capture (Alt+Shift+E)";
  const wchar_t* label_exit = L"Quit EchoTodo";
  if (primary_lang == LANG_CHINESE) {
    label_open = L"\u6253\u5f00\u56de\u54cd";
    label_restore = L"\u6062\u590d\u5b8c\u6574\u7a97\u53e3";
    label_mini = L"\u53f3\u4e0a\u89d2\u60ac\u6d6e\u4fbf\u7b7e";
    label_capture = L"\u5feb\u901f\u8bb0\u5f55 (Alt+Shift+E)";
    label_exit = L"\u9000\u51fa\u56de\u54cd";
  } else if (primary_lang == LANG_JAPANESE) {
    label_open = L"EchoTodo \u3092\u958b\u304f";
    label_restore = L"\u901a\u5e38\u30a6\u30a3\u30f3\u30c9\u30a6\u306b\u623b\u3059";
    label_mini = L"\u53f3\u4e0a\u4ed8\u7b8b\u30e2\u30fc\u30c9";
    label_capture = L"\u30af\u30a4\u30c3\u30af\u30e1\u30e2 (Alt+Shift+E)";
    label_exit = L"EchoTodo \u3092\u7d42\u4e86";
  } else if (primary_lang == LANG_KOREAN) {
    label_open = L"EchoTodo \uc5f4\uae30";
    label_restore = L"\uc804\uccb4 \ucc3d\uc73c\ub85c \ubcf5\uc6d0";
    label_mini = L"\uc6b0\uce21 \uc0c1\ub2e8 \uc2a4\ud2f0\ucee4 \uba54\ubbaa";
    label_capture = L"\uac04\ud3b8 \uae30\ub85d (Alt+Shift+E)";
    label_exit = L"EchoTodo \uc885\ub8cc";
  }
  AppendMenuW(menu, MF_STRING, kMenuOpenId, label_open);
  AppendMenuW(menu, MF_STRING, kMenuMiniModeId,
              mini_mode_ ? label_restore : label_mini);
  AppendMenuW(menu, MF_STRING, kMenuQuickCaptureId, label_capture);
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kMenuExitId, label_exit);

  POINT cursor{};
  GetCursorPos(&cursor);
  SetForegroundWindow(hwnd);
  UINT cmd = TrackPopupMenu(menu,
                            TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
                            cursor.x, cursor.y, 0, hwnd, nullptr);
  DestroyMenu(menu);

  if (cmd == kMenuOpenId) {
    RestoreFromTray(hwnd);
  } else if (cmd == kMenuMiniModeId) {
    RestoreFromTray(hwnd);
    SetMiniMode(hwnd, !mini_mode_);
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
        } else if (method == "startResize") {
          if (const auto* edge = std::get_if<std::string>(call.arguments())) {
            StartResize(hwnd, *edge);
          }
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
        } else if (method == "setMiniMode") {
          if (const auto* enabled = std::get_if<bool>(call.arguments())) {
            SetMiniMode(hwnd, *enabled);
          }
          result->Success(flutter::EncodableValue(mini_mode_));
        } else if (method == "setAlwaysOnTop") {
          if (const auto* enabled = std::get_if<bool>(call.arguments())) {
            SetAlwaysOnTop(hwnd, *enabled);
          }
          result->Success(flutter::EncodableValue(always_on_top_));
        } else if (method == "setOpacity") {
          if (const auto* value = std::get_if<double>(call.arguments())) {
            SetWindowOpacity(hwnd, *value);
          }
          result->Success(flutter::EncodableValue(mini_opacity_));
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
    StopTransition(hwnd);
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
  } else if (message == WM_TIMER && wparam == kTransitionTimerId) {
    TickTransition(hwnd);
    return 0;
  } else if (message == WM_GETMINMAXINFO &&
             (mini_mode_ || (transition_phase_ != 0 && transition_to_mini_))) {
    auto info = reinterpret_cast<MINMAXINFO*>(lparam);
    const double scale = FlutterDesktopGetDpiForMonitor(
                             MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST)) /
                         96.0;
    info->ptMinTrackSize.x = static_cast<LONG>(std::lround(260.0 * scale));
    info->ptMinTrackSize.y = static_cast<LONG>(std::lround(300.0 * scale));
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
