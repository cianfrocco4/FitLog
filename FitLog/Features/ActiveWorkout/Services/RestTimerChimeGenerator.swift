//
//  RestTimerChimeGenerator.swift
//  FitLog
//
//  Synthesizes a short rest-complete chime as an in-memory WAV so the app
//  does not need a bundled audio resource.
//

import Foundation

enum RestTimerChimeGenerator {
    static let sampleRate: Int = 22_050
    static let durationSeconds: Double = 0.32
    static let bitsPerSample: Int = 16
    static let channelCount: Int = 1

    static var expectedSampleCount: Int {
        Int((Double(sampleRate) * durationSeconds).rounded())
    }

    static func makeWAVData() -> Data {
        let samples = makePCMSamples()
        return wavData(from: samples)
    }

    static func makePCMSamples() -> [Int16] {
        let count = expectedSampleCount
        var samples = [Int16](repeating: 0, count: count)
        let twoPi = 2.0 * Double.pi
        for index in 0..<count {
            let t = Double(index) / Double(sampleRate)
            let progress = Double(index) / Double(max(count - 1, 1))
            let envelope = amplitudeEnvelope(progress: progress)
            // A5 then E6: a short gym-floor chime that stays intelligible over ducked music.
            let frequency = progress < 0.48 ? 880.0 : 1_318.5
            let sample = sin(twoPi * frequency * t) * envelope * 0.62
            let clipped = max(-1.0, min(1.0, sample))
            samples[index] = Int16((clipped * Double(Int16.max)).rounded())
        }
        return samples
    }

    static func isValidWAV(_ data: Data) -> Bool {
        guard data.count >= 44 else { return false }
        guard ascii(data, offset: 0, length: 4) == "RIFF" else { return false }
        guard ascii(data, offset: 8, length: 4) == "WAVE" else { return false }
        guard ascii(data, offset: 12, length: 4) == "fmt " else { return false }
        guard ascii(data, offset: 36, length: 4) == "data" else { return false }
        guard readUInt16(data, offset: 20) == 1 else { return false }
        guard readUInt16(data, offset: 22) == UInt16(channelCount) else { return false }
        guard readUInt32(data, offset: 24) == UInt32(sampleRate) else { return false }
        guard readUInt16(data, offset: 34) == UInt16(bitsPerSample) else { return false }
        let dataSize = Int(readUInt32(data, offset: 40))
        guard dataSize > 0, data.count == 44 + dataSize else { return false }
        return durationSeconds(of: data) > 0
    }

    static func durationSeconds(of data: Data) -> Double {
        guard data.count >= 44 else { return 0 }
        let dataSize = Int(readUInt32(data, offset: 40))
        let bytesPerSample = (bitsPerSample / 8) * channelCount
        guard bytesPerSample > 0, sampleRate > 0 else { return 0 }
        return Double(dataSize / bytesPerSample) / Double(sampleRate)
    }

    private static func amplitudeEnvelope(progress: Double) -> Double {
        let attack = 0.04
        let release = 0.18
        if progress < attack {
            return progress / attack
        }
        if progress > 1 - release {
            return max(0, (1 - progress) / release)
        }
        // Soft dip between the two notes so the chime reads as two tones.
        if progress > 0.44 && progress < 0.52 {
            return 0.35
        }
        return 1
    }

    private static func wavData(from samples: [Int16]) -> Data {
        let dataSize = samples.count * MemoryLayout<Int16>.size
        var data = Data()
        data.reserveCapacity(44 + dataSize)
        appendASCII("RIFF", to: &data)
        appendUInt32(UInt32(36 + dataSize), to: &data)
        appendASCII("WAVE", to: &data)
        appendASCII("fmt ", to: &data)
        appendUInt32(16, to: &data)
        appendUInt16(1, to: &data)
        appendUInt16(UInt16(channelCount), to: &data)
        appendUInt32(UInt32(sampleRate), to: &data)
        let byteRate = sampleRate * channelCount * (bitsPerSample / 8)
        appendUInt32(UInt32(byteRate), to: &data)
        appendUInt16(UInt16(channelCount * (bitsPerSample / 8)), to: &data)
        appendUInt16(UInt16(bitsPerSample), to: &data)
        appendASCII("data", to: &data)
        appendUInt32(UInt32(dataSize), to: &data)
        samples.withUnsafeBytes { raw in
            data.append(contentsOf: raw)
        }
        return data
    }

    private static func appendASCII(_ string: String, to data: inout Data) {
        data.append(contentsOf: string.utf8)
    }

    private static func appendUInt16(_ value: UInt16, to data: inout Data) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }

    private static func appendUInt32(_ value: UInt32, to data: inout Data) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }

    private static func ascii(_ data: Data, offset: Int, length: Int) -> String {
        String(bytes: data[offset..<(offset + length)], encoding: .ascii) ?? ""
    }

    private static func readUInt16(_ data: Data, offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32(_ data: Data, offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
