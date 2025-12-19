# Livcap

[![macOS Version](https://img.shields.io/badge/macOS-15.0+-red?style=for-the-badge&logo=apple&logoColor=white)](https://www.apple.com/macos/) [![License](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)](LICENSE)

**Livcap 是一款专为 macOS 设计的隐私优先、轻量级实时字幕与翻译工具。**

它不仅能将系统音频实时转录为文字，现在更引入了实时翻译功能和多引擎支持。无论是观看外语视频、参加在线会议，还是日常听力辅助，Livcap 都能提供流畅、无干扰的体验。

> **Privacy First**: What happens on your device, stays on your device.

---

## ✨ 核心特性 (Key Features)

### 🚀 双引擎架构 (Dual Engine Core)
Livcap 现在支持多种语音识别后端，您可以根据需求灵活切换：
*   **Native Engine**: 基于 Apple `SFSpeechRecognizer`，极致轻量，无需联网，零资源消耗。
*   **WhisperLive (WLK) 支持** `NEW`: 引入了对 WhisperLive 协议的支持，提供更高精度的识别能力，并支持基于标点的智能断句，让长段语音更易于阅读。

### 🌍 实时翻译 (Live Translation) `NEW`
打破语言障碍，Livcap 现在内置视图驱动的端侧翻译功能（View-driven on-device translation）。
*   **隐私安全**: 基于 Apple 原生翻译框架，所有处理均在本地完成。
*   **智能配置**: 支持源语言配置，避免烦人的自动检测弹窗。

### 🎨 全新 UI 体验 (Refined UX)
我们在 `master` 分支中彻底重构了界面交互：
*   **稳定滚动**: 采用全新的 `VStack` + `ScrollViewReader` 架构，彻底解决了字幕滚动跳动和边缘裁剪问题。
*   **视觉优化**: 回归纯粹的无边框窗口模式（True Borderless），统一了背景透明度，增加了历史记录与实时字幕的视觉分隔线。
*   **智能排版**: 针对 WLK 引擎输出的文本，自动执行基于标点的句子分割，阅读体验更佳。

### 🛡️ 隐私至上 (Privacy First)
*   **0 数据上传**: 没有云端服务，没有分析埋点。
*   **无侵入录制**: 使用 CoreAudio Tap 直接捕获系统音频，无需授予屏幕录制权限。

---

## 🛠️ 技术概览 (Technical Overview)

Livcap 使用 Swift 原生开发，旨在榨干 macOS 的每一分性能：

*   **架构**: SwiftUI + Combine
*   **音频处理**: CoreAudio Tap (无需 ScreenCaptureKit)
*   **识别引擎**: 
    *   Apple Speech Framework (SFSpeechRecognizer)
    *   WhisperLive (WebSocket based)
*   **性能**: 
    *   通过单次推理（Single-pass inference）和智能降采样（48kHz -> 16kHz），实现了比原生 Live Caption 快 **1.7x** 的字级响应速度。
    *   **VAD (Voice Activity Detection)**: 基于静音检测的资源调度，无声时自动休眠。

---

## 📥 安装与使用

### 系统要求
*   macOS 15.0 或更高版本

### 权限设置
首次运行时，App 需要以下权限：
1.  **麦克风权限**: 用于捕获系统音频（通过虚拟音频设备或 Loopback）。
2.  **网络权限**: 如果使用 WhisperLive 引擎，需要允许本地或远程网络连接。

---

## 📝 更新日志 (What's New in Master)

*   **Feat**: 新增实时翻译功能，支持源语言手动配置。
*   **Feat**: 集成 WhisperLive (WLK) 引擎，支持 WebSocket 流式传输。
*   **Feat**: 实现基于标点符号（中/英）的智能断句算法。
*   **Refactor**: 重写字幕滚动逻辑，分离历史记录与实时缓冲区，解决重影和抖动。
*   **Style**: 优化目标语言选择器和引擎状态标签的显示逻辑。
*   **Fix**: 修复了 `WhisperLiveEngine` 中的文本重复堆积问题。

---

## 📄 License

MIT License. See [LICENSE](LICENSE) file for details.