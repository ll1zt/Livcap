//
//  CaptionView.swift
//  Livcap
//
//  Created by Rongwei Ji on 6/8/25.
//
import SwiftUI
import AppKit

struct CaptionView: View {
    
    @StateObject private var captionViewModel: CaptionViewModel
    @State private var isPinned = false
    @State private var isHovering = false
    @State private var showWindowControls = false
    @State private var showSettings = false
    
    @State private var hasShownFirstContentAnimation = false
    @State private var firstContentAnimationOffset: CGFloat = 30
    @State private var firstContentAnimationOpacity: Double = 0
    
    private let opacityLevel: Double = 0.95 

    init() {
        _captionViewModel = StateObject(wrappedValue: CaptionViewModel())
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // 1. 统一背景容器
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color.backgroundColor)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .opacity(opacityLevel)
                
                // 2. 字幕内容层 (始终占据全窗口空间)
                CaptionContentView(
                    captionViewModel: captionViewModel,
                    hasShownFirstContentAnimation: $hasShownFirstContentAnimation,
                    firstContentAnimationOffset: $firstContentAnimationOffset,
                    firstContentAnimationOpacity: $firstContentAnimationOpacity
                )
                .padding(.top, geometry.size.height > 100 ? 0 : 0) // 在 expanded 模式下允许文字流向顶端
                
                // 3. 工具栏覆盖层 (仅在 expanded 模式下通过 ZStack 对齐)
                if geometry.size.height > 100 {
                    VStack {
                        expandedToolbar
                        Spacer() // 推向顶端
                    }
                } else {
                    // 紧凑布局仍保留原样或类似逻辑
                    compactToolbarOverlay
                }
                
                // 4. 设置面板 (悬浮)
                if showSettings {
                    VStack {
                        Spacer().frame(height: 50)
                        settingsPanel
                            .transition(.move(edge: .top).combined(with: .opacity))
                        Spacer()
                    }
                }
            }
        }
        .frame(minWidth: 400, minHeight: 45)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.2)) {
                isHovering = hovering
                showWindowControls = hovering
            }
        }
        .onDisappear {
            if captionViewModel.isMicrophoneEnabled { captionViewModel.toggleMicrophone() }
            if captionViewModel.isSystemAudioEnabled { captionViewModel.toggleSystemAudio() }
        }
    }
    
    // MARK: - Toolbar Components
    
    private var expandedToolbar: some View {
        HStack {
            WindowControlButtons(isVisible: $showWindowControls)
            
            if captionViewModel.engineMode == .whisperLive {
                statusLabel
            }
            
            Spacer()
            
            controlButtons()
        }
        .padding(.horizontal, 20)
        .frame(height: 50)
        .background(
            // 在悬停时增加一层极淡的渐变，增强按钮可读性，离开时完全消失
            LinearGradient(gradient: Gradient(colors: [Color.backgroundColor.opacity(0.2), Color.clear]), startPoint: .top, endPoint: .bottom)
                .opacity(isHovering ? 1.0 : 0.0)
        )
    }
    
    private var compactToolbarOverlay: some View {
        // 紧凑模式下的布局优化，暂不修改核心逻辑
        EmptyView() 
    }

    private var statusLabel: some View {
        Text(captionViewModel.engineStatusText)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundColor(.blue)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.blue.opacity(0.1)))
            .opacity(isHovering ? 1.0 : 0.0)
    }

    @ViewBuilder
    private func controlButtons() -> some View {
        HStack(spacing: 12) {
            CircularControlButton(image: .system("gearshape"), helpText: "Settings", isActive: showSettings, action: { withAnimation { showSettings.toggle() } })
            CircularControlButton(image: .system(captionViewModel.isMicrophoneEnabled ? "mic.fill" : "mic.slash.fill"), helpText: "Mic", isActive: captionViewModel.isMicrophoneEnabled, action: { captionViewModel.toggleMicrophone() })
            CircularControlButton(image: .custom(captionViewModel.isSystemAudioEnabled ? "Laptop.wave" : "Laptop.wave.slash"), helpText: "System", isActive: captionViewModel.isSystemAudioEnabled, action: { captionViewModel.toggleSystemAudio() })
            CircularControlButton(image: .system(isPinned ? "pin.fill" : "pin"), helpText: "Pin", isActive: isPinned, action: { isPinned.toggle(); toggleWindowPinning() })
        }
        .opacity(isHovering ? 1.0 : 0.0)
    }

    // ... 设置面板与窗口管理保持不变 ...
    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            HStack {
                Text("Engine Mode:").font(.headline)
                Picker("", selection: $captionViewModel.engineMode) {
                    ForEach(SpeechEngineMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(SegmentedPickerStyle()).frame(width: 200)
            }
            if captionViewModel.engineMode == .whisperLive {
                HStack {
                    Text("WLK Address:").font(.headline)
                    TextField("ws://...", text: $captionViewModel.wlkServerAddress).textFieldStyle(RoundedBorderTextFieldStyle()).font(.system(.body, design: .monospaced))
                }
            }
            
            Divider()
            
            HStack {
                Text("Source Language:").font(.headline)
                Picker("", selection: $captionViewModel.sourceLanguageCode) {
                    Text("Auto Detect").tag("auto")
                    Text("English").tag("en")
                    Text("Chinese").tag("zh-Hans")
                    Text("Japanese").tag("ja")
                    Text("Spanish").tag("es")
                    Text("French").tag("fr")
                }
                .pickerStyle(MenuPickerStyle())
                .frame(width: 120)
            }
            
            HStack {
                Text("Target Language:").font(.headline)
                Picker("", selection: $captionViewModel.targetLanguageCode) {
                    Text("Chinese").tag("zh-Hans")
                    Text("English").tag("en")
                    Text("Spanish").tag("es")
                    Text("Japanese").tag("ja")
                    Text("French").tag("fr")
                }
                .pickerStyle(MenuPickerStyle())
                .frame(width: 120)
                // Force labels to be visible in some contexts or just rely on the selection showing
            }
        }
        .padding(20)
        .background(Color.backgroundColor.opacity(0.95))
        .cornerRadius(20)
        .padding(.horizontal, 10)
    }

    private func toggleWindowPinning() {
        guard let window = NSApplication.shared.windows.first else { return }
        window.level = isPinned ? .floating : .normal
    }
}
