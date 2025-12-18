//
//  CaptionViewModel.swift
//  Livcap
//
//  Created by Rongwei Ji on 6/9/25.
//

import Foundation
import Combine
import Speech
import AVFoundation
import Accelerate
import os.log

protocol CaptionViewModelProtocol: ObservableObject {
    var captionHistory: [CaptionEntry] { get }
    var currentTranscription: String { get }
}

/// CaptionViewModel for real-time speech recognition with switchable engines
final class CaptionViewModel: ObservableObject, CaptionViewModelProtocol {
    
    // MARK: - Published Properties for UI
    
    @Published private(set) var isRecording = false
    @Published var statusText: String = "Ready to record"
    @Published var engineMode: SpeechEngineMode = .appleNative
    @Published var wlkServerAddress: String = "ws://localhost:8000/asr"
    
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
    private let logger = Logger(subsystem: "com.livcap.audio", category: "CaptionViewModel")
    
    // MARK: - Initialization
    
    init(audioCoordinator: AudioCoordinator = AudioCoordinator(), speechProcessor: SpeechProcessor = SpeechProcessor()) {
        self.audioCoordinator = audioCoordinator
        self.speechProcessor = speechProcessor
        
        setupBindings()
    }
    
    private func setupBindings() {
        // Subscribe to audio coordinator changes
        audioCoordinator.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.manageRecordingState()
                self?.updateStatus()
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
            
        // Subscribe to changes from SpeechProcessor
        speechProcessor.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
            
        // Observe engine mode changes
        $engineMode
            .dropFirst()
            .sink { [weak self] newMode in
                self?.handleEngineModeChange(newMode)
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
        logger.info("♻️ Engine mode changed to \(mode.rawValue)")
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
    
    private func updateStatus() {
        if !isRecording {
            self.statusText = "Ready"
        } else {
            switch (self.isMicrophoneEnabled, self.isSystemAudioEnabled) {
            case (false, false): self.statusText = "Ready"
            case (true, false): self.statusText = "MIC:ON"
            case (false, true): self.statusText = "SYS:ON"
            case (true, true): self.statusText = "MIC:ON | SYS:ON"
            }
        }
    }

    func clearCaptions() {
        speechProcessor.clearCaptions()
    }
}
