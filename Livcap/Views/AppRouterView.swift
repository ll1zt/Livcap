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
        debugLog("🚀 AppRouter Initializing - Safe UI Restore Mode")
        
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

        // --- 优雅地实现无边框胶囊样式 (避免崩溃) ---
        
        // 1. 安全地更新 StyleMask：保留全屏标志位以防止崩溃
        var newMask: NSWindow.StyleMask = [.titled, .fullSizeContentView, .resizable, .miniaturizable]
        if window.styleMask.contains(.fullScreen) {
            newMask.insert(.fullScreen)
        }
        window.styleMask = newMask
        
        // 2. 隐藏标题栏文字和背景
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        
        // 3. 隐藏原生红绿灯按钮 (实现真正的胶囊感)
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true

        // 4. 背景透明化与圆角
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isMovableByWindowBackground = true

        // 5. 初始尺寸与位置（黄金比例）
        let screen = self.getFocusedScreen()
        let width = screen.frame.width * 0.618
        let height: CGFloat = 100
        let x = screen.frame.minX + (screen.frame.width - width) / 2
        let y = screen.visibleFrame.minY + 40 
        
        window.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: NSSize(width: width, height: height)), display: true)
        
        // 6. 内容层切圆角 (核心美学)
        if let contentView = window.contentView {
            contentView.wantsLayer = true
            contentView.layer?.cornerRadius = 26
            contentView.layer?.masksToBounds = true
        }
        
        // 7. 置顶并显示
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        
        debugLog("✅ Safe Floating capsule window is now visible")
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
