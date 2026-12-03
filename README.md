<div align="center">

<img src="assets/images/ic_logo.png" width="96" alt="TubeSavely Logo"/>

# TubeSavely

**Cross-platform video downloader — supports YouTube, TikTok, Douyin, Bilibili, Instagram and 1800+ platforms**

English | [简体中文](./README.zh-CN.md)

[![Flutter](https://img.shields.io/badge/Flutter-3.35-02569B?logo=flutter)](https://flutter.dev)
[![License](https://img.shields.io/github/license/Pixmori/TubeSavely)](LICENSE)
[![Stars](https://img.shields.io/github/stars/Pixmori/TubeSavely?style=social)](https://github.com/Pixmori/TubeSavely)

</div>

---

## 🌐 TubeSavely Ecosystem

TubeSavely is a complete cross-platform audio and video download solution composed of three deeply integrated core projects:

| Project / Client | Tech Stack | Role & Responsibility | Repository | Live Demo / Artifacts |
| :--- | :--- | :--- | :--- | :--- |
| **TubeSavely** (Current) | Flutter 3 + Dart | Native iOS / Android / Windows / macOS / Linux client with video conversion and compression | [![GitHub](https://img.shields.io/badge/GitHub-TubeSavely-02569B?logo=flutter)](https://github.com/Pixmori/TubeSavely) | [Releases](https://github.com/Pixmori/TubeSavely/releases) |
| **TubeSavely-Vue** | Vue 3 + TypeScript + Vite | Modern responsive Web client for instant parsing, format filtering, and downloading | [![GitHub](https://img.shields.io/badge/GitHub-TubeSavely--Vue-4FC08D?logo=vuedotjs)](https://github.com/Pixmori/TubeSavely-Vue) | [Live Web App](https://tube-savely-vue.vercel.app) |
| **TubeSavely-Server** | Python 3 + FastAPI + yt-dlp | Core media parsing engine, background task queue, multi-platform extractors, credits and payment API | [![GitHub](https://img.shields.io/badge/GitHub-TubeSavely--Server-3776AB?logo=python)](https://github.com/Pixmori/TubeSavely-Server) | [Swagger API Docs](https://tube-savely-server.vercel.app/docs) |

---

## ✨ Features

### 🌍 Extensive Platform Support — All in One
Proudly supports **1800+ mainstream and niche video platforms** worldwide, including YouTube, Instagram, TikTok, Bilibili, Vimeo, and many more. No matter where you find great content, TubeSavely is your exclusive bridge — one-click download.

### 🎬 High Definition, Your Choice
Multiple resolutions from standard to ultra-high definition. Every frame you download is crisp and smooth, whether on mobile or a large desktop screen.

### ⚡ High-Speed Downloading
Advanced multi-threaded downloading technology. Even massive video files are completed in no time. Say goodbye to long waits.

### 🎞 Video Convert & Compress
Built-in FFmpeg engine — convert between formats (MP4 / MKV / MOV / AVI / WEBM / MP3 and more) and compress videos with multiple presets. Native desktop UI for a seamless experience.

### 🖥️ Cross-Platform
- **Desktop**: Windows, macOS, Linux — native desktop layout
- **Mobile**: iOS, Android
- **Web**: [TubeSavely-Vue](https://github.com/Pixmori/TubeSavely-Vue) — browser-based

### 🔒 Safe & Compliant
Strictly adheres to each platform's terms of use. No personal data is stored or transmitted.

---

## 📸 Screenshots

### macOS

![](screenshots/macos/WX20240625-182915%402x.png)

![](screenshots/macos/WX20240625-183008%402x.png)

![](screenshots/macos/WX20240625-183054%402x.png)

![](screenshots/macos/WX20240625-183128%402x.png)

### iOS

![](screenshots/%E8%8B%B9%E6%9E%9C%E5%BA%94%E7%94%A8%E5%95%86%E5%BA%97-5.5%E5%AF%B8-1242X2208/IMG_0154.PNG)

![](screenshots/%E8%8B%B9%E6%9E%9C%E5%BA%94%E7%94%A8%E5%95%86%E5%BA%97-5.5%E5%AF%B8-1242X2208/IMG_0155.PNG)

![](screenshots/%E8%8B%B9%E6%9E%9C%E5%BA%94%E7%94%A8%E5%95%86%E5%BA%97-5.5%E5%AF%B8-1242X2208/IMG_0156.PNG)

![](screenshots/%E8%8B%B9%E6%9E%9C%E5%BA%94%E7%94%A8%E5%95%86%E5%BA%97-5.5%E5%AF%B8-1242X2208/IMG_0157.PNG)

---

## 🚀 Getting Started

### Prerequisites
- Flutter 3.x (run `flutter doctor` to verify)
- Xcode 14+ for macOS/iOS builds

### Run Locally
```bash
# Clone the repo
git clone https://github.com/Pixmori/TubeSavely.git
cd TubeSavely

# Install dependencies
flutter pub get

# Run on macOS
flutter run -d macos

# Run on Windows
flutter run -d windows

# Run on iOS
flutter run -d ios

# Run on Android
flutter run -d android
```

---

## 🔗 Related Projects

- 🌐 **Web**: [TubeSavely-Vue](https://github.com/Pixmori/TubeSavely-Vue) — Vue 3 web client
- 🐍 **Backend**: [TubeSavely-Server](https://github.com/Pixmori/TubeSavely-Server) — Python parsing service

---

## 📄 License

This project is licensed under the [MIT License](LICENSE).

## Release Builds

```bash
flutter build macos --release
flutter build windows --release
```

On macOS, use `build-dmg.sh` to package the release as a DMG.

## Python API and Payments

After sign-in, the client prefers the Python backend for parsing. It accepts durations in seconds as strings, numeric history IDs, and the `format_id`, `ext`, resolution, and file-size fields. Backend downloads use a bearer token and `/api/v1/videos/download`, reusing the existing parse and credit charge. Direct media URLs use a standard GET request.

Credit packages, prices, and payment providers come from the server. Stripe, Creem, and Alipay use server-provided checkout links. The server confirms orders and updates balances. The client shows orders that still await confirmation as pending.

Local checks include `flutter test`, `flutter analyze --no-fatal-infos --no-fatal-warnings lib/ test/`, `flutter build apk --debug`, and `flutter build macos --debug`.
