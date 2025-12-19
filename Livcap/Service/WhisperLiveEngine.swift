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
        }
    }
    
    func processAudioFrame(_ audioFrame: AudioFrameWithVAD) {
        guard isRecording, let webSocketTask = webSocketTask else { return }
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
    
    func updateTranslation(for entryId: UUID, with translation: String) {
        Task { @MainActor in
            if let index = self.captionHistory.firstIndex(where: { $0.id == entryId }) {
                var updatedEntry = self.captionHistory[index]
                updatedEntry.translation = translation
                self.captionHistory[index] = updatedEntry
            }
        }
    }
    
    // MARK: - WebSocket Handling
    
    private func receiveMessage() {
        webSocketTask?.receive { [weak self] result in
            guard let self = self else { return }
            
            switch result {
            case .success(let message):
                if case .string(let text) = message {
                    self.handleJsonResponse(text)
                }
                self.receiveMessage() 
                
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
                
                // 1. 处理实时增量文本 (buffer_transcription)
                let bufferText = (json["buffer_transcription"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                
                // 2. 处理已确认的行数组 (lines)
                let serverLines = json["lines"] as? [[String: Any]] ?? []

                Task { @MainActor in
                    // 更新实时缓冲区
                    if self.currentTranscription != bufferText {
                        self.currentTranscription = bufferText
                        self.speechEventsContinuation?.yield(.transcriptionUpdate(bufferText))
                    }
                    
                    // 动态对齐历史记录
                    if !serverLines.isEmpty {
                        self.updateCaptionHistory(with: serverLines)
                    }
                }
            }
        } catch {
            logger.error("❌ JSON Parse error: \(error.localizedDescription)")
        }
    }
    
    @MainActor
    private func updateCaptionHistory(with serverLines: [[String: Any]]) {
        var updatedHistory: [CaptionEntry] = []
        var addedNewSentence = false
        
        for line in serverLines {
            guard let text = (line["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { continue }
            let speaker = line["speaker"] as? String
            
            // Split long text into sentences based on punctuation
            let segments = text.splitByPunctuation()
            
            for segment in segments {
                // Try to find match in existing history to preserve UUIDs
                if let existing = self.captionHistory.first(where: { $0.text == segment }) {
                    updatedHistory.append(existing)
                } else {
                    // New sentence segment found
                    let newEntry = CaptionEntry(
                        id: UUID(),
                        text: segment,
                        confidence: 1.0,
                        speakerId: speaker
                    )
                    updatedHistory.append(newEntry)
                    addedNewSentence = true
                    self.speechEventsContinuation?.yield(.sentenceFinalized(segment))
                    logger.info("📝 FINALIZED NEW SEGMENT: \(segment)")
                    
                }
            }
        }
        
        // Update only if content actually changed
        if addedNewSentence || updatedHistory.count != self.captionHistory.count {
            self.captionHistory = updatedHistory
            
            // Clear buffer once lines are finalized to prevent overlap
            self.currentTranscription = ""
        }
        
        // Limit history length
        if captionHistory.count > 100 {
            captionHistory.removeFirst(captionHistory.count - 100)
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
