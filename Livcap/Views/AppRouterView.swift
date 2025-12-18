//
//  AppRouterView.swift
//  Livcap
//
//  Created by Rongwei Ji on 6/8/25.
//

import SwiftUI
import AppKit

struct AppRouterView: View {
    @StateObject private var permissionManager = PermissionManager.shared
    @State private var hasInitialized = false

    var body: some View {
        VStack(spacing: 0) {
            // 1. 权限警告横幅
            PermissionWarningBanner(permissionManager: permissionManager)
            
            // 2. 字幕主内容
            CaptionView()
        }
        .onAppear {
            if !hasInitialized {
                initializeApp()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissionManager.checkDeniedPermissionsOnLoad()
            bringWindowToFront()
        }
    }
    
    private func initializeApp() {
        hasInitialized = true
        debugLog("🚀 AppRouter Initializing - Ultra Minimal Mode")
        
        permissionManager.checkDeniedPermissionsOnLoad()
        
        // 延迟执行以等待 SwiftUI 窗口对象创建完成
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            configureFloatingWindow()
        }
    }
    
    private func configureFloatingWindow() {
        // 锁定主窗口
        guard let window = NSApplication.shared.windows.first(where: { $0.identifier?.rawValue == nil || !$0.identifier!.rawValue.contains("about") }) else {
            debugLog("❌ Main window not found")
            return
        }

        // --- 彻底移除顶部 Bar：使用真正的 borderless ---
        
        // 1. 设置样式掩码为真正的无边框
        // 注意：不手动添加 .titled，这样系统就不会预留顶部标题栏空间
        window.styleMask = [.borderless, .resizable, .miniaturizable]
        
        // 2. 视觉特征
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true // 开启阴影可以让纯透明窗口更容易被系统捕捉
        window.isMovableByWindowBackground = true // 允许通过背景拖动

        // 3. 初始尺寸与位置
        let screen = self.getFocusedScreen()
        let width = screen.frame.width * 0.618
        let height: CGFloat = 100
        let x = screen.frame.minX + (screen.frame.width - width) / 2
        let y = screen.visibleFrame.minY + 40 
        
        window.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: NSSize(width: width, height: height)), display: true)
        
        // 4. 内容层切圆角
        if let contentView = window.contentView {
            contentView.wantsLayer = true
            contentView.layer?.cornerRadius = 26
            contentView.layer?.masksToBounds = true
        }
        
        // 5. 强制激活并显示 (解决 borderless 窗口不出现的关键)
        window.level = .floating
        window.setIsVisible(true)
        window.makeKeyAndOrderFront(nil)
        
        debugLog("✅ Ultra-minimal borderless window is now visible")
    }
    
    private func bringWindowToFront() {
        if let window = NSApplication.shared.windows.first(where: { $0.identifier?.rawValue == nil || !$0.identifier!.rawValue.contains("about") }) {
            window.makeKeyAndOrderFront(nil)
        }
    }
    
    private func getFocusedScreen() -> NSScreen {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0]
    }
}

private func debugLog(_ message: String) {
    print("🟡 [AppRouter] \(message)")
}
