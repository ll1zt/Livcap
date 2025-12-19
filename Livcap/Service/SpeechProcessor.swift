import Foundation
import Combine
import os.log

final class SpeechProcessor: ObservableObject {

    // MARK: - Published Properties
    @Published private(set) var currentSpeechState: Bool = false
    
    // Forwarded from the active engine
    var captionHistory: [CaptionEntry] { engine.captionHistory }
    var currentTranscription: String { engine.currentTranscription }
    var statusText: String { engine.statusText }
    
    // MARK: - Private Properties
    private var engine: any SpeechEngine
    private var speechEventsTask: Task<Void, Never>?
    
    // Logging
    private let logger = Logger(subsystem: "com.livcap.audio", category: "SpeechProcessor")

    // MARK: - Initialization
    init(engine: any SpeechEngine = SpeechRecognitionManager()) {
        self.engine = engine
        startListeningToSpeechEvents()
    }
    
    deinit {
        speechEventsTask?.cancel()
    }
    
    // MARK: - Public Engine Management
    
    func switchEngine(to newEngine: any SpeechEngine) {
        let wasProcessing = engine.isRecording
        if wasProcessing {
            stopProcessing()
        }
        
        speechEventsTask?.cancel()
        self.engine = newEngine
        startListeningToSpeechEvents()
        
        if wasProcessing {
            startProcessing()
        }
        logger.info("♻️ Switched speech engine")
    }
    
    // MARK: - Private Setup
    
    private func startListeningToSpeechEvents() {
        speechEventsTask = Task {
            let speechEvents = engine.speechEvents()
            
            for await event in speechEvents {
                await handleSpeechEvent(event)
            }
        }
    }
    
    @MainActor
    private func handleSpeechEvent(_ event: SpeechEvent) {
        switch event {
        case .transcriptionUpdate(_):
            objectWillChange.send()
            
        case .sentenceFinalized(let sentence):
            objectWillChange.send()
            logger.info("📝 FINALIZED SENTENCE: \(sentence)")
            
        case .statusChanged(let status):
            objectWillChange.send()
            logger.info("📊 STATUS CHANGED: \(status)")
            
        case .error(let error):
            logger.error("❌ SPEECH RECOGNITION ERROR: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Public Control
    
    func startProcessing() {
        Task {
            do {
                try await engine.startRecording()
                logger.info("🎙️ SpeechProcessor processing started.")
            } catch {
                logger.error("❌ Failed to start speech processing: \(error.localizedDescription)")
            }
        }
    }
    
    func stopProcessing() {
        engine.stopRecording()
        logger.info("🛑 SpeechProcessor processing stopped.")
    }
    
    func processAudioFrame(_ audioFrame: AudioFrameWithVAD) {
        engine.processAudioFrame(audioFrame)
        handleSpeechStateTransition(audioFrame)
    }

    // MARK: - Private Logic
    
    private func handleSpeechStateTransition(_ audioFrame: AudioFrameWithVAD) {
        let isSpeech = audioFrame.isSpeech
        if isSpeech != currentSpeechState {
            Task { @MainActor in
                self.currentSpeechState = isSpeech
            }
        }
    }
    
    func clearCaptions() {
        engine.clearCaptions()
        objectWillChange.send()
        logger.info("🗑️ CLEARED ALL CAPTIONS")
    }
    
    func updateTranslation(for entryId: UUID, with translation: String) {
        engine.updateTranslation(for: entryId, with: translation)
        objectWillChange.send()
    }
}
