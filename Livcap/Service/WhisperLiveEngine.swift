//
//  WhisperLiveEngine.swift
//  Livcap
//

import Foundation
import AVFoundation
import Combine
import os.log

final class WhisperLiveEngine: NSObject, SpeechEngine, URLSessionWebSocketDelegate {
    
    // MARK: - Published Properties (SpeechEngine Protocol)
    @Published private(set) var isRecording = false
    @Published var currentTranscription: String = ""
    @Published var captionHistory: [CaptionEntry] = []
    @Published var statusText: String = "Disconnected"
    
    // MARK: - Private Properties
    private var webSocketTask: URLSessionWebSocketTask?
    private let serverURL: URL
    private let logger = Logger(subsystem: "com.livcap.speech", category: "WhisperLiveEngine")
    
    // AsyncStream for events
    private var speechEventsContinuation: AsyncStream<SpeechEvent>.Continuation?
    private var speechEventsStream: AsyncStream<SpeechEvent>?

    init(serverURL: String = "ws://localhost:8000/asr") {
        self.serverURL = URL(string: serverURL) ?? URL(string: "ws://localhost:8000/asr")!
        super.init()
    }
    
    // MARK: - SpeechEngine Protocol
    
    func speechEvents() -> AsyncStream<SpeechEvent> {
        if let stream = speechEventsStream { return stream }
        
        speechEventsStream = AsyncStream { continuation in
            self.speechEventsContinuation = continuation
        }
        return speechEventsStream!
    }
    
    func startRecording() async throws {
        logger.info("🔴 STARTING WHISPER LIVE ENGINE")
        
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)
        webSocketTask = session.webSocketTask(with: serverURL)
        webSocketTask?.resume()
        
        receiveMessage()
        
        await MainActor.run {
            self.isRecording = true
            self.statusText = "Connecting to WhisperLive..."
        }
    }
    
    func stopRecording() {
        logger.info("⏹️ STOPPING WHISPER LIVE ENGINE")
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
        
        Task { @MainActor in
            self.isRecording = false
            self.statusText = "Disconnected"
            
            // Finalize any remaining transcription
            if !currentTranscription.isEmpty {
                finalizeTranscription(currentTranscription)
            }
        }
    }
    
    func processAudioFrame(_ audioFrame: AudioFrameWithVAD) {
        guard isRecording, let webSocketTask = webSocketTask else { return }
        
        // WLK requires Int16 PCM. We use our new extension.
        // We send all frames to let server-side VAD handle the logic.
        guard let pcmData = audioFrame.buffer.toInt16Data() else { return }
        
        let message = URLSessionWebSocketTask.Message.data(pcmData)
        webSocketTask.send(message) { [weak self] error in
            if let error = error {
                self?.logger.error("❌ WebSocket send error: \(error.localizedDescription)")
            }
        }
    }
    
    func clearCaptions() {
        Task { @MainActor in
            self.captionHistory.removeAll()
            self.currentTranscription = ""
        }
    }
    
    // MARK: - WebSocket Handling
    
    private func receiveMessage() {
        webSocketTask?.receive { [weak self] result in
            guard let self = self else { return }
            
            switch result {
            case .success(let message):
                switch message {
                case .string(let text):
                    self.handleJsonResponse(text)
                default:
                    break
                }
                self.receiveMessage() // Continue listening
                
            case .failure(let error):
                self.logger.error("❌ WebSocket receive error: \(error.localizedDescription)")
                self.speechEventsContinuation?.yield(.error(error))
            }
        }
    }
    
    private func handleJsonResponse(_ jsonString: String) {
        guard let data = jsonString.data(using: .utf8) else { return }
        
        do {
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                
                // 1. Handle Real-time buffer
                if let bufferText = json["buffer_transcription"] as? String {
                    Task { @MainActor in
                        self.currentTranscription = bufferText
                        self.speechEventsContinuation?.yield(.transcriptionUpdate(bufferText))
                    }
                }
                
                // 2. Handle Finalized lines (Server-side segmentation)
                if let lines = json["lines"] as? [[String: Any]], !lines.isEmpty {
                    Task { @MainActor in
                        for line in lines {
                            if let text = line["text"] as? String {
                                let speaker = line["speaker"] as? String
                                self.finalizeTranscription(text, speakerId: speaker)
                            }
                        }
                    }
                }
            }
        } catch {
            logger.error("❌ JSON Parse error: \(error.localizedDescription)")
        }
    }
    
    @MainActor
    private func finalizeTranscription(_ text: String, speakerId: String? = nil) {
        let entry = CaptionEntry(
            id: UUID(),
            text: text,
            confidence: 1.0,
            speakerId: speakerId
        )
        self.captionHistory.append(entry)
        
        // Trigger UI update
        self.speechEventsContinuation?.yield(.sentenceFinalized(text))
        
        // Clear current buffer after server-side finalization
        self.currentTranscription = ""
        
        // Limit history size
        if captionHistory.count > 50 {
            captionHistory.removeFirst()
        }
    }
    
    // MARK: - URLSessionWebSocketDelegate
    
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        Task { @MainActor in
            self.statusText = "Connected to WhisperLive"
            self.speechEventsContinuation?.yield(.statusChanged(self.statusText))
        }
    }
    
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        Task { @MainActor in
            self.statusText = "Disconnected"
            self.speechEventsContinuation?.yield(.statusChanged(self.statusText))
        }
    }
}
