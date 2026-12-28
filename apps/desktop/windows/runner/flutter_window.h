#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <shellapi.h>

#include <memory>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void SetupTrayIcon(HWND hwnd);
  void RemoveTrayIcon();
  void ShowTrayMenu(HWND hwnd);
  void RestoreFromTray(HWND hwnd);
  void SetMiniMode(HWND hwnd, bool enabled);
  void SetAlwaysOnTop(HWND hwnd, bool enabled);
  void SetWindowOpacity(HWND hwnd, double opacity);
  void StartResize(HWND hwnd, const std::string& edge);
  void StartTransition(HWND hwnd, const RECT& target, bool to_mini,
                       bool maximize_after);
  void TickTransition(HWND hwnd);
  void StopTransition(HWND hwnd);
  void ApplyAlpha(HWND hwnd, double alpha);

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Native window control channel for borderless titlebar, tray & hotkey interactions.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_channel_;
  bool last_maximized_ = false;
  NOTIFYICONDATAW tray_icon_{};
  bool tray_added_ = false;
  bool minimize_to_tray_ = true;
  bool allow_real_close_ = false;
  bool mini_mode_ = false;
  bool always_on_top_ = false;
  double mini_opacity_ = 1.0;
  double mini_width_ = 330.0;
  double mini_height_ = 470.0;
  RECT saved_rect_{};
  bool saved_maximized_ = false;
  bool has_saved_rect_ = false;
  int transition_phase_ = 0;  // 0=idle, 1=fadeOut, 2=settle, 3=fadeIn
  bool transition_to_mini_ = false;
  bool transition_maximize_after_ = false;
  ULONGLONG transition_start_ms_ = 0;
  double transition_start_alpha_ = 1.0;
  double transition_target_alpha_ = 1.0;
  int transition_slide_px_ = 12;
  RECT transition_target_{};
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
