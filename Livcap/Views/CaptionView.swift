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
    
    // Animation state for first content appearance
    @State private var hasShownFirstContentAnimation = false
    @State private var firstContentAnimationOffset: CGFloat = 30
    @State private var firstContentAnimationOpacity: Double = 0
    
    private let opacityLevel: Double = 0.7

    init() {
        _captionViewModel = StateObject(wrappedValue: CaptionViewModel())
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Transparent background with blur
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.backgroundColor)
                    .background(.ultraThinMaterial, in: Rectangle())
                    .opacity(opacityLevel)
                
                VStack(spacing: 0) {
                    // Adaptive layout based on window height
                    if geometry.size.height <= 100 {
                        compactLayout(geometry: geometry)
                    } else {
                        expandedLayout(geometry: geometry)
                    }
                    
                    // Settings Panel (Quick toggle for WLK)
                    if showSettings {
                        settingsPanel
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
            }
        }
        .frame(minWidth: 400, minHeight: 45)
        .onHover { hovering in
            isHovering = hovering
            showWindowControls = hovering
        }
        .onDisappear {
            if captionViewModel.isMicrophoneEnabled {
                captionViewModel.toggleMicrophone()
            }
            if captionViewModel.isSystemAudioEnabled {
                captionViewModel.toggleSystemAudio()
            }
        }
    }
    
    // MARK: - Layout Functions
    
    @ViewBuilder
    private func compactLayout(geometry: GeometryProxy) -> some View {
        HStack(spacing: 0) {
            WindowControlButtons(isVisible: $showWindowControls)
                .frame(width: 80)
            
            CaptionContentView(
                captionViewModel: captionViewModel,
                hasShownFirstContentAnimation: $hasShownFirstContentAnimation,
                firstContentAnimationOffset: $firstContentAnimationOffset,
                firstContentAnimationOpacity: $firstContentAnimationOpacity
            )
            .padding(.horizontal, 20)
            
            controlButtons()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
    }
    
    @ViewBuilder
    private func expandedLayout(geometry: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            HStack {
                WindowControlButtons(isVisible: $showWindowControls)
                
                // Status indicator for WLK
                if captionViewModel.engineMode == .whisperLive {
                    Text(captionViewModel.engineStatusText)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(.blue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.blue.opacity(0.1)))
                }
                
                Spacer()
                
                controlButtons()
            }
            .padding(.horizontal, 20)
            .frame(height: 50)
            
            CaptionContentView(
                captionViewModel: captionViewModel,
                hasShownFirstContentAnimation: $hasShownFirstContentAnimation,
                firstContentAnimationOffset: $firstContentAnimationOffset,
                firstContentAnimationOpacity: $firstContentAnimationOpacity
            )
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    // MARK: - Settings Panel
    
    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            
            HStack {
                Text("Engine Mode:")
                    .font(.headline)
                
                Picker("", selection: $captionViewModel.engineMode) {
                    ForEach(SpeechEngineMode.allCases, id: \.self) {
                        Text($0.rawValue).tag($0)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
                .frame(width: 200)
            }
            
            if captionViewModel.engineMode == .whisperLive {
                HStack {
                    Text("WLK Address:")
                        .font(.headline)
                    TextField("ws://...", text: $captionViewModel.wlkServerAddress)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .font(.system(.body, design: .monospaced))
                }
            }
        }
        .padding(20)
        .background(Color.backgroundColor.opacity(0.9))
    }

    // MARK: - Window Management Functions
    
    private func toggleWindowPinning() {
        guard let window = NSApplication.shared.windows.first else { return }
        if isPinned {
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        } else {
            window.level = .normal
            window.collectionBehavior = [.canJoinAllSpaces]
        }
    }
    
    @ViewBuilder
    private func controlButtons() -> some View {
        HStack(spacing: 8) {
            // Settings Toggle
            CircularControlButton(
                image: .system("gearshape"),
                helpText: "Engine Settings",
                isActive: showSettings,
                action: { withAnimation { showSettings.toggle() } }
            )

            CircularControlButton(
                image: .system(captionViewModel.isMicrophoneEnabled ? "mic.fill" : "mic.slash.fill"),
                helpText: "Toggle Microphone",
                isActive: captionViewModel.isMicrophoneEnabled,
                action: { captionViewModel.toggleMicrophone() }
            )

            CircularControlButton(
                image: .custom(captionViewModel.isSystemAudioEnabled ? "Laptop.wave" : "Laptop.wave.slash"),
                helpText: "Toggle System Audio",
                isActive: captionViewModel.isSystemAudioEnabled,
                action: { captionViewModel.toggleSystemAudio() }
            )
            
            CircularControlButton(
                image: .system(isPinned ? "pin.fill" : "pin"),
                helpText: "Pin Window",
                isActive: isPinned,
                action: {
                    isPinned.toggle()
                    toggleWindowPinning()
                }
            )
        }
        .opacity(isHovering ? 1.0 : 0.0)
        .animation(.easeInOut(duration: 0.2), value: isHovering)
    }
}
