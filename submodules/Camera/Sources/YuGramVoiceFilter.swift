import AVFoundation
import CoreMedia
import Foundation

/// Created once per round-video segment. Call only on the recorder's media queue.
public final class YuGramVoiceFilter {
    private let effect: YuGramVoiceProcessor.Effect
    private var sampleRate = 0.0
    private var channels: [YuGramVoiceProcessor] = []

    public init?() {
        guard let name = UserDefaults.standard.string(forKey: "YuGram.voice"),
              let effect = YuGramVoiceProcessor.Effect(rawValue: name) else { return nil }
        self.effect = effect
    }

    /// Capture buffers are shared with the metering code. Make a private copy
    /// and pass a new sample with the original format, timestamp and frame count to AAC.
    public func process(_ input: CMSampleBuffer) -> CMSampleBuffer? {
        guard let description = CMSampleBufferGetFormatDescription(input),
              CMFormatDescriptionGetMediaSubType(description) == kAudioFormatLinearPCM else {
            return nil
        }
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        let frames = CMSampleBufferGetNumSamples(input)
        guard frames > 0, frames <= Int(Int32.max), format.sampleRate > 0, format.sampleRate.isFinite,
              format.channelCount > 0, format.commonFormat != .otherFormat,
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else {
            return nil
        }
        pcm.frameLength = AVAudioFrameCount(frames)
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(input, at: 0, frameCount: Int32(frames), into: pcm.mutableAudioBufferList) == noErr else {
            return nil
        }

        if self.channels.count != Int(format.channelCount) || self.sampleRate != format.sampleRate {
            self.sampleRate = format.sampleRate
            self.channels = (0 ..< Int(format.channelCount)).map { _ in
                YuGramVoiceProcessor(effect: self.effect, sampleRate: format.sampleRate)
            }
        }
        for (index, shifter) in self.channels.enumerated() {
            if let samples = pcm.int16ChannelData?[index] {
                for frame in 0 ..< frames {
                    let i = frame * pcm.stride
                    samples[i] = Int16(clamping: Int((shifter.process(Double(samples[i]) / 32768.0) * 32768.0).rounded()))
                }
            } else if let samples = pcm.floatChannelData?[index] {
                for frame in 0 ..< frames {
                    let i = frame * pcm.stride
                    samples[i] = Float(shifter.process(Double(samples[i])))
                }
            } else if let samples = pcm.int32ChannelData?[index] {
                for frame in 0 ..< frames {
                    let i = frame * pcm.stride
                    samples[i] = Int32(clamping: Int((shifter.process(Double(samples[i]) / 2147483648.0) * 2147483648.0).rounded()))
                }
            } else {
                return nil
            }
        }
        var output: CMSampleBuffer?
        guard CMAudioSampleBufferCreateWithPacketDescriptions(
            allocator: kCFAllocatorDefault, dataBuffer: nil, dataReady: false,
            makeDataReadyCallback: nil, refcon: nil, formatDescription: description,
            sampleCount: frames, presentationTimeStamp: CMSampleBufferGetPresentationTimeStamp(input),
            packetDescriptions: nil, sampleBufferOut: &output
        ) == noErr, let output, CMSampleBufferSetDataBufferFromAudioBufferList(
            output, blockBufferAllocator: kCFAllocatorDefault, blockBufferMemoryAllocator: kCFAllocatorDefault,
            flags: 0, bufferList: pcm.audioBufferList
        ) == noErr, CMSampleBufferDataIsReady(output) || CMSampleBufferSetDataReady(output) == noErr else {
            return nil
        }
        return output
    }
}
