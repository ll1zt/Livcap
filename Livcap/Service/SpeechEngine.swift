//
//  SpeechEngine.swift
//  Livcap
//

import Foundation
import AVFoundation
import Combine

/// Engine selection mode
enum SpeechEngineMode: String, CaseIterable {
    case appleNative = "Apple Native"
    case whisperLive = "WhisperLive"
}

/// Protocol defining a unified speech recognition engine
protocol SpeechEngine: ObservableObject {
    var isRecording: Bool { get }
    var currentTranscription: String { get }
    var captionHistory: [CaptionEntry] { get }
    var statusText: String { get }
    
    func startRecording() async throws
    func stopRecording()
    func processAudioFrame(_ audioFrame: AudioFrameWithVAD)
    func clearCaptions()
    func updateTranslation(for entryId: UUID, with translation: String)
    
    func speechEvents() -> AsyncStream<SpeechEvent>
}
