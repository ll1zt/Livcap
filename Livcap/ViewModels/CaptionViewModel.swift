//
//  CaptionViewModel.swift
//  Livcap
//
//  Created by Rongwei Ji on 6/9/25.
//

import Foundation
import Combine
import SwiftUI
import AVFoundation
import os.log

protocol CaptionViewModelProtocol: ObservableObject {
    var captionHistory: [CaptionEntry] { get }
    var currentTranscription: String { get }
}

/// CaptionViewModel for real-time speech recognition with switchable engines
final class CaptionViewModel: ObservableObject, CaptionViewModelProtocol {
    
    // MARK: - Constants
    private let engineModeKey = "speechEngineMode"
    private let wlkAddressKey = "wlkServerAddress"
    private let targetLangKey = "translationTargetLanguage"
    private let sourceLangKey = "translationSourceLanguage"
    
    // MARK: - Published Properties for UI
    @Published private(set) var isRecording = false
    @Published var statusText: String = "Ready to record"
    @Published var engineMode: SpeechEngineMode
    @Published var wlkServerAddress: String
    @Published var targetLanguageCode: String
    @Published var sourceLanguageCode: String // "auto" or language code
    
    // Direct boolean flags
    var isMicrophoneEnabled: Bool { audioCoordinator.isMicrophoneEnabled }
    var isSystemAudioEnabled: Bool { audioCoordinator.isSystemAudioEnabled }

    // Forwarded from SpeechProcessor
    var captionHistory: [CaptionEntry] { speechProcessor.captionHistory }
    var currentTranscription: String { speechProcessor.currentTranscription }
    var engineStatusText: String { speechProcessor.statusText }
    
    // MARK: - Private Properties
    private let audioCoordinator: AudioCoordinator
    private let speechProcessor: SpeechProcessor
    private let permissionManager = PermissionManager.shared
    
    private var cancellables = Set<AnyCancellable>()
    private var audioStreamTask: Task<Void, Never>?
    
    // MARK: - Logging
    private let logger = Logger(subsystem: "com.livcap.ui", category: "CaptionViewModel")
    
    // MARK: - Initialization
    
    init(audioCoordinator: AudioCoordinator = AudioCoordinator(), speechProcessor: SpeechProcessor = SpeechProcessor()) {
        self.audioCoordinator = audioCoordinator
        self.speechProcessor = speechProcessor
        
        // 1. Load initial values from UserDefaults
        let savedModeString = UserDefaults.standard.string(forKey: engineModeKey) ?? SpeechEngineMode.appleNative.rawValue
        self.engineMode = SpeechEngineMode(rawValue: savedModeString) ?? .appleNative
        self.wlkServerAddress = UserDefaults.standard.string(forKey: wlkAddressKey) ?? "ws://localhost:8000/asr"
        self.targetLanguageCode = UserDefaults.standard.string(forKey: targetLangKey) ?? "zh-Hans"
        self.sourceLanguageCode = UserDefaults.standard.string(forKey: sourceLangKey) ?? "auto"
        
        // 2. Initialize with correct engine
        handleEngineModeChange(self.engineMode)
        
        setupBindings()
    }
    
    private func setupBindings() {
        // Sync recording state from coordinator
        audioCoordinator.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.manageRecordingState()
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
            
        // Sync changes from SpeechProcessor
        speechProcessor.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
            
        // Observe engine mode changes: Save & Switch
        $engineMode
            .dropFirst()
            .sink { [weak self] newMode in
                guard let self = self else { return }
                UserDefaults.standard.set(newMode.rawValue, forKey: self.engineModeKey)
                self.handleEngineModeChange(newMode)
            }
            .store(in: &cancellables)
            
        // Observe address changes: Save & Restart WLK if active
        $wlkServerAddress
            .dropFirst()
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] newAddress in
                guard let self = self else { return }
                UserDefaults.standard.set(newAddress, forKey: self.wlkAddressKey)
                if self.engineMode == .whisperLive {
                    self.handleEngineModeChange(.whisperLive)
                }
            }
            .store(in: &cancellables)
            
        // Observe language changes
        $targetLanguageCode
            .dropFirst()
            .sink { [weak self] newCode in
                UserDefaults.standard.set(newCode, forKey: self?.targetLangKey ?? "")
            }
            .store(in: &cancellables)
            
        $sourceLanguageCode
            .dropFirst()
            .sink { [weak self] newCode in
                UserDefaults.standard.set(newCode, forKey: self?.sourceLangKey ?? "")
            }
            .store(in: &cancellables)
    }
    
    private func handleEngineModeChange(_ mode: SpeechEngineMode) {
        let newEngine: any SpeechEngine
        switch mode {
        case .appleNative:
            newEngine = SpeechRecognitionManager()
        case .whisperLive:
            newEngine = WhisperLiveEngine(serverURL: wlkServerAddress)
        }
        speechProcessor.switchEngine(to: newEngine)
        objectWillChange.send()
        logger.info("♻️ Engine mode/address updated: \(mode.rawValue) at \(self.wlkServerAddress)")
    }
    
    // MARK: - Audio Control Methods
    
    private func enableMicrophoneWithPermissionCheck() {
        if permissionManager.hasEssentialPermissionsDenied() {
            if permissionManager.isMicrophoneDenied() {
                permissionManager.openSystemSettingsForMicPermission()
            } else if permissionManager.isSpeechRecognitionDenied() {
                permissionManager.openSystemSettingsForSpeechPermission()
            }
            return
        }
        audioCoordinator.enableMicrophone()
    }
    
    func toggleMicrophone() {
        if isMicrophoneEnabled { audioCoordinator.disableMicrophone() }
        else { enableMicrophoneWithPermissionCheck() }
    }
    
    func toggleSystemAudio() {
        if isSystemAudioEnabled { audioCoordinator.disableSystemAudio() }
        else { audioCoordinator.enableSystemAudio() }
    }
    
    // MARK: - Recording Lifecycle
    
    private func manageRecordingState() {
        let shouldBeRecording = self.isMicrophoneEnabled || self.isSystemAudioEnabled
        if shouldBeRecording && !isRecording { startRecording() }
        else if !shouldBeRecording && isRecording { stopRecording() }
    }
    
    private func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        speechProcessor.startProcessing()
        
        audioStreamTask = Task {
            let stream = audioCoordinator.audioFrameStream()
            for await frame in stream {
                guard self.isRecording else { break }
                speechProcessor.processAudioFrame(frame)
            }
        }
    }
    
    private func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        audioStreamTask?.cancel()
        audioStreamTask = nil
        speechProcessor.stopProcessing()
    }
    
    func clearCaptions() {
        speechProcessor.clearCaptions()
    }
    
    // MARK: - Translation Updates
    
    func updateTranslation(for entryId: UUID, with translation: String) {
        // We need to access the underlying engine's history. 
        // Since we can't directly mutate the engine's property from here safely without a specific API,
        // we might need to rely on the engine exposing a mutation method or the processor doing it.
        // However, given our architecture, the `captionHistory` is a read-only computed property from SpeechProcessor -> Engine.
        
        // Ideally, the Engine should handle data mutation.
        // Let's forward this request to the SpeechProcessor, which forwards to the Engine.
        // For now, to keep it simple and since we are in MVP phase, we might need to cast or extend the protocol.
        
        // Let's do a safe cast to WhisperLiveEngine or implement a protocol method.
        // Option A: Add `updateTranslation` to SpeechEngine protocol (Cleanest)
        
        speechProcessor.updateTranslation(for: entryId, with: translation)
    }
}
