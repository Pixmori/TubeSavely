<div align="center">

<img src="assets/images/ic_logo.png" width="96" alt="TubeSavely Logo"/>

# TubeSavely

**A free, open-source cross-platform media downloader — supports YouTube, TikTok, Douyin, Bilibili, Instagram and 1,800+ sites.**

English | [简体中文](./README.zh-CN.md)

[![Flutter](https://img.shields.io/badge/Flutter-3.41.2-02569B?logo=flutter)](https://flutter.dev)
[![License](https://img.shields.io/github/license/Pixmori/TubeSavely)](LICENSE)
[![Stars](https://img.shields.io/github/stars/Pixmori/TubeSavely?style=social)](https://github.com/Pixmori/TubeSavely)

</div>

---

## 🌐 TubeSavely Ecosystem

TubeSavely is a complete cross-platform audio and video download solution composed of three deeply integrated core projects:

| Project / Client | Tech Stack | Role & Responsibility | Repository | Live Demo / Artifacts |
| :--- | :--- | :--- | :--- | :--- |
| **TubeSavely** (Current) | Flutter 3 + Dart | Native iOS / Android / Windows / macOS / Linux client with video conversion and compression | [![GitHub](https://img.shields.io/badge/GitHub-TubeSavely-02569B?logo=flutter)](https://github.com/Pixmori/TubeSavely) | [Releases](https://github.com/Pixmori/TubeSavely/releases) |
| **TubeSavely-Web** | Vue 3 + TypeScript + Vite | Responsive web client for parsing, format selection, and downloads | [![GitHub](https://img.shields.io/badge/GitHub-TubeSavely--Web-4FC08D?logo=vuedotjs)](https://github.com/Pixmori/TubeSavely-Vue) | [Official website](https://tubesavely.com) |
| **TubeSavely-Backend** | Python 3 + FastAPI + yt-dlp | Core media parsing engine, background task queue, multi-platform extractors, and download API | [![GitHub](https://img.shields.io/badge/GitHub-TubeSavely--Server-3776AB?logo=python)](https://github.com/Pixmori/TubeSavely-Server) | [Swagger API Docs](https://tube-savely-server.vercel.app/docs) |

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
- **Web**: [TubeSavely-Web](https://github.com/Pixmori/TubeSavely-Vue) — browser-based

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

- 🌐 **Web**: [TubeSavely-Web](https://github.com/Pixmori/TubeSavely-Vue) — Vue 3 web client
- 🐍 **Backend**: [TubeSavely-Backend](https://github.com/Pixmori/TubeSavely-Server) — Python parsing service

---

## 📄 License

This project is licensed under the [MIT License](LICENSE).

## Release Builds

```bash
flutter build macos --release
flutter build windows --release
```

On macOS, use `build-dmg.sh` to package the release as a DMG.

## Backend Integration

After sign-in, the client uses the Python backend for media parsing and authenticated downloads. It accepts durations in seconds as strings, numeric history IDs, and the `format_id`, `ext`, resolution, and file-size fields. Backend downloads use a bearer token and `/api/v1/videos/download`, reusing the existing parse record. Direct media URLs use a standard GET request.

TubeSavely is moving to a free-to-use model: parsing and downloads do not require credits or paid subscriptions. Account sign-in remains available for account-linked history and related features. Payment and credit modules are retained only for compatibility with legacy data while the free-mode rollout is completed.

Local checks include `flutter test`, `flutter analyze --no-fatal-infos --no-fatal-warnings lib/ test/`, `flutter build apk --debug`, and `flutter build macos --debug`.
