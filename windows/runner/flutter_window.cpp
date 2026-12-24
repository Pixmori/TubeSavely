#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <cstdint>
#include <optional>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject &project)
        : project_(project) {}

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

    window_style_channel_ =
            std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
                    flutter_controller_->engine()->messenger(),
                    "com.tubesavely/window_style",
                    &flutter::StandardMethodCodec::GetInstance());
    window_style_channel_->SetMethodCallHandler(
            [this](const flutter::MethodCall<flutter::EncodableValue> &call,
                   std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                           result) {
                if (call.method_name() == "setTitleBarTheme") {
                    const auto *args =
                            std::get_if<flutter::EncodableMap>(call.arguments());
                    if (args != nullptr) {
                        bool is_dark = false;
                        int64_t color_value = 0xFFFFFF;
                        auto dark_it =
                                args->find(flutter::EncodableValue("isDark"));
                        if (dark_it != args->end()) {
                            if (const auto *v =
                                        std::get_if<bool>(&dark_it->second)) {
                                is_dark = *v;
                            }
                        }
                        auto color_it =
                                args->find(flutter::EncodableValue("color"));
                        if (color_it != args->end()) {
                            if (const auto *v =
                                        std::get_if<int32_t>(&color_it->second)) {
                                color_value = static_cast<uint32_t>(*v);
                            } else if (const auto *v64 = std::get_if<int64_t>(
                                               &color_it->second)) {
                                color_value = *v64;
                            }
                        }
                        COLORREF caption_color = RGB(
                                (color_value >> 16) & 0xFF,
                                (color_value >> 8) & 0xFF,
                                color_value & 0xFF);
                        SetTitleBarTheme(is_dark, caption_color);
                    }
                    result->Success();
                } else {
                    result->NotImplemented();
                }
            });

    SetChildContent(flutter_controller_->view()->GetNativeWindow());

    flutter_controller_->engine()->SetNextFrameCallback([&]() {
        this->Show();
    });

    return true;
}

void FlutterWindow::OnDestroy() {
    window_style_channel_ = nullptr;
    if (flutter_controller_) {
        flutter_controller_ = nullptr;
    }

    Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam)

noexcept {
// Give Flutter, including plugins, an opportunity to handle window messages.
if (flutter_controller_) {
std::optional <LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
if (result) {
return *
result;
}
}

switch (message) {
case WM_FONTCHANGE:
flutter_controller_->engine()->ReloadSystemFonts();
break;
case WM_GETMINMAXINFO: {
UINT dpi = FlutterDesktopGetDpiForHWND(hwnd);
double scale = dpi > 0 ? dpi / 96.0 : 1.0;
auto *min_max_info = reinterpret_cast<MINMAXINFO *>(lparam);
min_max_info->ptMinTrackSize.x = static_cast<LONG>(800 * scale);
min_max_info->ptMinTrackSize.y = static_cast<LONG>(600 * scale);
return 0;
}
}

return
Win32Window::MessageHandler(hwnd, message, wparam, lparam
);
}
