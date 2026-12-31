import AVFoundation

extension YuGramRoundVideoRate {
    /// Keep the recorded presentation timestamps. The encoder uses the source
    /// rate as a compression hint and gets more bits at 60 frames per second.
    public static func compressionProperties(frameRate: Double, baseBitRate: Int) -> [String: Any] {
        return [
            AVVideoExpectedSourceFrameRateKey: frameRate,
            AVVideoAverageBitRateKey: frameRate >= 60.0 ? baseBitRate * 3 / 2 : baseBitRate,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            AVVideoH264EntropyModeKey: AVVideoH264EntropyModeCABAC
        ]
    }
}
