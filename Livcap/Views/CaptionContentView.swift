//
//  CaptionContentView.swift
//  Livcap
//

import SwiftUI
import Translation

struct CaptionContentView<ViewModel: CaptionViewModelProtocol>: View {
    @ObservedObject var captionViewModel: ViewModel
    @Binding var hasShownFirstContentAnimation: Bool
    @Binding var firstContentAnimationOffset: CGFloat
    @Binding var firstContentAnimationOpacity: Double
    
    // Scrollbar state
    @State private var contentHeight: CGFloat = 0
    @State private var visibleHeight: CGFloat = 0
    @State private var scrollOffset: CGFloat = 0
    @State private var isScrolling: Bool = false
    
    private let opacityLevel: Double = 0.7
    
    var body: some View {
        ScrollViewReader { proxy in
            // NEW LAYOUT: VStack for Top History + Bottom Fixed Panel
            VStack(spacing: 0) {
                // 1. History Scroll Area (Top)
                ZStack(alignment: .trailing) {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 8) {
                            // 1. Top Safe Area
                            Spacer().frame(height: 50)
                            
                            // Caption history
                            ForEach(captionViewModel.captionHistory.indices, id: \.self) { index in
                                let entry = captionViewModel.captionHistory[index]
                                let isFirstContent = index == 0 && captionViewModel.currentTranscription.isEmpty
                                
                                CaptionEntryView(entry: entry, viewModel: captionViewModel)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 1)
                                    .offset(y: isFirstContent && !hasShownFirstContentAnimation ? firstContentAnimationOffset : 0)
                                    .opacity(isFirstContent && !hasShownFirstContentAnimation ? firstContentAnimationOpacity : 1.0)
                                    .id(entry.id)
                            }
                            
                            // 2. Bottom Anchor
                            Color.clear
                                .frame(height: 10)
                                .id("bottomAnchor")
                        }
                        .padding(.horizontal, 16)
                        .background(
                            GeometryReader { geo -> Color in
                                DispatchQueue.main.async {
                                    let height = geo.size.height
                                    if self.contentHeight != height {
                                        self.contentHeight = height
                                        // Scroll to bottom on height change
                                        scrollToBottom(proxy: proxy)
                                    }
                                    self.scrollOffset = geo.frame(in: .named("scroll")).minY
                                }
                                return Color.clear
                            }
                        )
                    }
                    .coordinateSpace(name: "scroll")
                    .background(
                        GeometryReader { geo -> Color in
                            DispatchQueue.main.async { self.visibleHeight = geo.size.height }
                            return Color.clear
                        }
                    )
                    
                    // Custom Scrollbar
                    if contentHeight > visibleHeight {
                        let thumbHeight = max(20, visibleHeight * (visibleHeight / contentHeight))
                        let scrollRatio = visibleHeight / contentHeight
                        let thumbOffset = -scrollOffset * scrollRatio
                        
                        Capsule()
                            .fill(Color.primary.opacity(0.6))
                            .frame(width: 4, height: thumbHeight)
                            .offset(y: max(0, min(visibleHeight - thumbHeight, thumbOffset)))
                            .padding(.trailing, 4)
                            .opacity(isScrolling ? 1 : 0)
                            .animation(.easeInOut(duration: 0.2), value: isScrolling)
                            .frame(maxHeight: .infinity, alignment: .top)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                
                // 2. Real-time Transcription Area (Bottom)
                if !captionViewModel.currentTranscription.isEmpty {
                    VStack(spacing: 0) {
                        // Separator line
                        Rectangle()
                            .fill(Color.primary.opacity(0.1))
                            .frame(height: 1)
                            .padding(.horizontal, 20)
                        
                        VStack(alignment: .leading) {
                        Text(captionViewModel.currentTranscription + "...")
                        .font(.system(size: 22, weight: .medium, design: .rounded))
                        .foregroundColor(.primary.opacity(0.8))
                        .lineSpacing(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        }
                    // Ensure transition works smoothly by giving a stable identity to the container, not the text content
                    .id("FixedBottomOverlay")
                    }
                    .background(.ultraThinMaterial)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            } // End of VStack (Root)
            .onChange(of: scrollOffset) { _ in
                isScrolling = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { isScrolling = false }
            }
            .onChange(of: captionViewModel.captionHistory.count) { _ in
                // 历史记录增加时，平滑滚动
                if !captionViewModel.captionHistory.isEmpty && !hasShownFirstContentAnimation {
                    triggerFirstContentAnimation()
                }
                scrollToBottom(proxy: proxy, animated: true)
            }
        }
    }
    
    private func scrollToBottom(proxy: ScrollViewProxy, animated: Bool = false) {
        // Smart Scrolling: Only scroll if we are near the bottom (or forced via content height change)
        let threshold: CGFloat = 60 // Threshold to consider "at bottom"
        let distanceToBottom = contentHeight + scrollOffset - visibleHeight
        let isAtBottom = distanceToBottom < threshold
        
        // If not at bottom and this is an animated update (new message), skipping auto-scroll
        if animated && !isAtBottom {
            // TODO: Optional - Show "New messages" indicator
            return
        }
        
        // 使用更稳健的异步调用确保布局已完成
        DispatchQueue.main.async {
            if animated {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    proxy.scrollTo("bottomAnchor", anchor: .bottom)
                }
            } else {
                // 实时文字更新使用极短动画，提升跟手感
                withAnimation(.interactiveSpring(response: 0.15, dampingFraction: 0.9)) {
                    proxy.scrollTo("bottomAnchor", anchor: .bottom)
                }
            }
        }
    }
    
    private func triggerFirstContentAnimation() {
        guard !hasShownFirstContentAnimation else { return }
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8, blendDuration: 0.1)) {
            firstContentAnimationOffset = 0
            firstContentAnimationOpacity = 1.0
        }
        hasShownFirstContentAnimation = true
    }
}

struct CaptionEntryView<ViewModel: CaptionViewModelProtocol>: View {
    let entry: CaptionEntry
    @ObservedObject var viewModel: ViewModel
    
    // Apple Translation State
    @State private var translationConfig: TranslationSession.Configuration?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let speaker = entry.speakerId, speaker != "Native" {
                Text("Speaker \(speaker)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 4)
                    .background(Capsule().fill(Color.secondary.opacity(0.2)))
            }
            
            Text(entry.text)
                .font(.system(size: 22, weight: .medium, design: .rounded))
                .foregroundColor(.primary)
                .lineSpacing(7)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            // Translation display
            ZStack(alignment: .leading) {
                if let translation = entry.translation {
                    Text(translation)
                        .font(.system(size: 18, weight: .regular, design: .rounded))
                        .foregroundColor(.secondary)
                        .lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 2)
                        .transition(.opacity)
                } else if !entry.text.isEmpty && entry.translation == nil {
                    // Optional: Subtle placeholder to reserve height or show loading state
                    // For now, let's keep it collapsed but animate the appearance smoothly
                    Color.clear.frame(height: 0)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: entry.translation)
        }
        .onAppear {
            triggerTranslationIfNeeded()
        }
        .onChange(of: entry.text) { _ in
            triggerTranslationIfNeeded()
        }
        // Use Apple Translation API (macOS 15+)
        .translationTask(translationConfig) { session in
            do {
                let response = try await session.translate(entry.text)
                // Safely update ViewModel via MainActor
                if let viewModel = viewModel as? CaptionViewModel {
                    viewModel.updateTranslation(for: entry.id, with: response.targetText)
                }
            } catch {
                print("Translation error: \(error)")
            }
        }
    }
    
    private func triggerTranslationIfNeeded() {
        // Only translate if translation is missing and we have text
        // Also verify we are on macOS 15+
        guard entry.translation == nil, !entry.text.isEmpty else { return }
        
        if #available(macOS 15.0, *) {
            // Read target language from ViewModel if possible, or default
            // Since ViewModel is generic protocol, we need to cast or add prop to protocol
            var targetLocale: Locale.Language? = nil
            var sourceLocale: Locale.Language? = nil
            
            if let vm = viewModel as? CaptionViewModel {
                targetLocale = Locale.Language(identifier: vm.targetLanguageCode)
                if vm.sourceLanguageCode != "auto" {
                    sourceLocale = Locale.Language(identifier: vm.sourceLanguageCode)
                }
            }
            
            // Create configuration to trigger the task
            // Setting a new configuration instance triggers the .translationTask
            self.translationConfig = TranslationSession.Configuration(source: sourceLocale, target: targetLocale)
        }
    }
}
