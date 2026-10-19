import AVFoundation
import XCTest
@testable import Rede

final class LocalASRPCMTests: XCTestCase {
    func testSixteenKilohertzConversionPreservesUnevenNativeBufferAudio() throws {
        let format = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44_100,
                                                channels: 1, interleaved: false))
        let converter = try LivePCMConverter(inputFormat: format, outputSampleRate: 16_000)
        var offset = 0
        var output = Data()
        for size in [1024, 2400, 333].cycledUntil(total: 44_100) {
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(size)))
            buffer.frameLength = AVAudioFrameCount(size)
            for index in 0..<size {
                buffer.floatChannelData![0][index] = Float(sin(Double(offset + index) * 440 * 2 * .pi / 44_100) * 0.25)
            }
            offset += size
            output.append(try converter.convert(buffer))
        }
        output.append(try converter.convert(nil))
        XCTAssertEqual(Double(output.count / 2), 16_000, accuracy: 128)
        XCTAssertGreaterThan(LivePCMConverter.rms(output), 0.15)
        XCTAssertEqual(LiveAudioChunk(pcm16: output, rms: 0.17, sampleRate: 16_000).duration, 1, accuracy: 0.01)
        XCTAssertEqual(LiveAudioChunk(pcm16: Data(count: 48_000), rms: 0).duration, 1)
    }
}

private extension Array where Element == Int {
    func cycledUntil(total: Int) -> [Int] {
        var result: [Int] = [], remaining = total, index = 0
        while remaining > 0 {
            let count = Swift.min(self[index % self.count], remaining)
            result.append(count)
            remaining -= count
            index += 1
        }
        return result
    }
}
