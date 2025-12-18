//
//  AudioBuffer+Extension.swift
//  Livcap
//

import AVFoundation

extension AVAudioPCMBuffer {
    /// Converts Float32 PCM (Apple's default) to Int16 PCM (WLK/Whisper default)
    /// This is required for WhisperLiveKit's --pcm-input mode.
    func toInt16Data() -> Data? {
        // Ensure we have float samples
        guard self.format.commonFormat == .pcmFormatFloat32 else { return nil }
        guard let floatData = self.floatChannelData?[0] else { return nil }
        
        let frameCount = Int(self.frameLength)
        let byteCount = frameCount * 2 // 2 bytes per Int16 sample
        
        var data = Data(count: byteCount)
        data.withUnsafeMutableBytes { (bufferPtr: UnsafeMutableRawBufferPointer) in
            let int16Ptr = bufferPtr.bindMemory(to: Int16.self)
            
            for i in 0..<frameCount {
                // Map float (-1.0...1.0) to Int16 (-32768...32767)
                let sample = floatData[i]
                let scaledSample = max(-1.0, min(1.0, sample)) * 32767.0
                int16Ptr[i] = Int16(scaledSample)
            }
        }
        
        return data
    }
}
