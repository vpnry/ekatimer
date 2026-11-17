import AVFoundation
import Flutter
import MediaPlayer
import os.log

class AlarmRingManager: NSObject {
    static let shared = AlarmRingManager()

    private static let logger = OSLog(subsystem: ALARM_BUNDLE, category: "AlarmRingManager")

    /// State is confined to the main actor; see AlarmManager.
    private var previousVolume: Float?
    private var volumeEnforcementTimer: Timer?
    private var audioPlayer: AVAudioPlayer?
    private var currentAlarmId: Int?
    private var didDuckAudio: Bool = false
    /// Pending tasks (audio completion callback and volume fades) that must
    /// not outlive the current ring. Cancelled on stop so a stale completion
    /// can never stop an alarm that was re-scheduled with the same id.
    private var pendingTasks: [Task<Void, Never>] = []

    override private init() {
        super.init()
    }

    @MainActor
    func start(id: Int, registrar: FlutterPluginRegistrar, assetAudioPath: String?, loopAudio: Bool, volumeSettings: VolumeSettings, onComplete: (() -> Void)?) async {
        let start = Date()

        // If another alarm is already ringing, stop it before starting the new one
        if let currentId = self.currentAlarmId, currentId != id {
            os_log(.info, log: AlarmRingManager.logger, "Overriding previous alarm ID=%d with new alarm ID=%d", currentId, id)
            self.cancelPendingTasks()
            let previousPlayer = self.audioPlayer
            self.audioPlayer = nil
            BackgroundAudioManager.audioQueue.async {
                previousPlayer?.stop()
            }
            self.volumeEnforcementTimer?.invalidate()
            self.volumeEnforcementTimer = nil
        }

        self.currentAlarmId = id
        self.didDuckAudio = true

        await self.duckOtherAudiosAsync()
        guard self.currentAlarmId == id else {
            if self.currentAlarmId == nil {
                await self.mixOtherAudiosAsync()
            }
            return
        }

        let targetSystemVolume: Float
        var capturedPreviousVolume: Float?
        if let systemVolume = volumeSettings.volume.map({ Float($0) }) {
            targetSystemVolume = systemVolume
            capturedPreviousVolume = await self.setSystemVolume(volume: systemVolume)
            guard self.currentAlarmId == id else {
                if let prev = capturedPreviousVolume, self.currentAlarmId == nil {
                    await self.setSystemVolume(volume: prev)
                }
                if self.currentAlarmId == nil {
                    await self.mixOtherAudiosAsync()
                }
                return
            }
            self.previousVolume = capturedPreviousVolume
        } else {
            targetSystemVolume = await self.getSystemVolumeAsync()
            guard self.currentAlarmId == id else {
                if self.currentAlarmId == nil {
                    await self.mixOtherAudiosAsync()
                }
                return
            }
        }

        guard let audioPlayer = self.loadAudioPlayer(registrar: registrar, assetAudioPath: assetAudioPath) else {
            await self.stop()
            return
        }

        if loopAudio {
            audioPlayer.numberOfLoops = -1
        }

        let hasFade = !volumeSettings.fadeSteps.isEmpty || volumeSettings.fadeDuration != nil
        await self.startPlayerAsync(audioPlayer, initialVolume: hasFade ? 0.0 : 1.0)
        guard self.currentAlarmId == id else {
            await self.stopPlayerAsync(audioPlayer)
            if self.currentAlarmId == nil {
                if let prev = self.previousVolume {
                    await self.setSystemVolume(volume: prev)
                    self.previousVolume = nil
                }
                await self.mixOtherAudiosAsync()
            }
            return
        }
        self.audioPlayer = audioPlayer

        if volumeSettings.volumeEnforced {
            let timer = Timer(timeInterval: 1.0, repeats: true) { _ in
                AlarmRingManager.shared.enforcementTimerTriggered(targetSystemVolume: targetSystemVolume)
            }
            RunLoop.main.add(timer, forMode: .common)
            self.volumeEnforcementTimer = timer
        }

        if !volumeSettings.fadeSteps.isEmpty {
            self.fadeVolume(steps: volumeSettings.fadeSteps)
        } else if let fadeDuration = volumeSettings.fadeDuration {
            self.fadeVolume(steps: [VolumeFadeStep(time: 0, volume: 0), VolumeFadeStep(time: fadeDuration, volume: 1.0)])
        }

        if !loopAudio, let onComplete = onComplete {
            let completionTask = Task {
                try? await Task.sleep(nanoseconds: UInt64(audioPlayer.duration * 1_000_000_000))
                if Task.isCancelled {
                    return
                }
                onComplete()
            }
            self.pendingTasks.append(completionTask)
        }

        let runDuration = Date().timeIntervalSince(start)
        os_log(.debug, log: AlarmRingManager.logger, "Alarm ring started in %.2fs.", runDuration)
    }

    @MainActor
    func stop(id: Int? = nil) async {
        if let id = id, self.currentAlarmId != id {
            os_log(.debug, log: AlarmRingManager.logger,
                "Skipping stop for alarm ID=%d because current alarm is ID=%d", id, self.currentAlarmId ?? -1)
            return
        }

        self.cancelPendingTasks()

        let needsMixRestore = self.didDuckAudio
        if !needsMixRestore && self.volumeEnforcementTimer == nil && self.previousVolume == nil && self.audioPlayer == nil {
            os_log(.debug, log: AlarmRingManager.logger, "Alarm ringer already stopped.")
            self.currentAlarmId = nil
            return
        }

        let start = Date()

        let existingPlayer = self.audioPlayer
        self.audioPlayer = nil
        await self.stopPlayerAsync(existingPlayer)

        self.volumeEnforcementTimer?.invalidate()
        self.volumeEnforcementTimer = nil

        if let previousVolume = self.previousVolume {
            await self.setSystemVolume(volume: previousVolume)
            self.previousVolume = nil
        }

        self.currentAlarmId = nil
        if needsMixRestore {
            await self.mixOtherAudiosAsync()
        }

        let runDuration = Date().timeIntervalSince(start)
        os_log(.debug, log: AlarmRingManager.logger, "Alarm ring stopped in %.2fs.", runDuration)
    }

    @MainActor
    private func cancelPendingTasks() {
        self.pendingTasks.forEach { $0.cancel() }
        self.pendingTasks.removeAll()
    }

    private func duckOtherAudiosAsync() async {
        await withCheckedContinuation { continuation in
            BackgroundAudioManager.audioQueue.async {
                Self.duckOtherAudios()
                continuation.resume()
            }
        }
    }

    @MainActor
    private func mixOtherAudiosAsync() async {
        self.didDuckAudio = false
        await withCheckedContinuation { continuation in
            BackgroundAudioManager.audioQueue.async {
                Self.mixOtherAudios()
                continuation.resume()
            }
        }
    }

    private func startPlayerAsync(_ player: AVAudioPlayer, initialVolume: Float) async {
        await withCheckedContinuation { continuation in
            BackgroundAudioManager.audioQueue.async {
                player.prepareToPlay()
                player.volume = initialVolume
                player.play()
                continuation.resume()
            }
        }
    }

    private func stopPlayerAsync(_ player: AVAudioPlayer?) async {
        guard let player = player else { return }
        await withCheckedContinuation { continuation in
            BackgroundAudioManager.audioQueue.async {
                player.stop()
                continuation.resume()
            }
        }
    }

    private static func duckOtherAudios() {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.playback, mode: .default, options: [.duckOthers])
            try audioSession.setActive(true)
            os_log(.debug, log: AlarmRingManager.logger, "Stopped other audio sources.")
        } catch {
            os_log(.error, log: AlarmRingManager.logger, "Error setting up audio session with option duckOthers: %@", error.localizedDescription)
        }
    }

    private static func mixOtherAudios() {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            if audioSession.category != .playback || audioSession.mode != .default || !audioSession.categoryOptions.contains(.mixWithOthers) {
                try audioSession.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            }
            try audioSession.setActive(true)
            os_log(.debug, log: AlarmRingManager.logger, "Play concurrently with other audio sources.")
        } catch {
            os_log(.error, log: AlarmRingManager.logger, "Error setting up audio session with option mixWithOthers: %@", error.localizedDescription)
        }
    }

    private func getSystemVolumeAsync() async -> Float {
        await withCheckedContinuation { continuation in
            BackgroundAudioManager.audioQueue.async {
                let audioSession = AVAudioSession.sharedInstance()
                continuation.resume(returning: audioSession.outputVolume)
            }
        }
    }

    @discardableResult
    @MainActor
    private func setSystemVolume(volume: Float) async -> Float? {
        let volumeView = MPVolumeView()

        // We need to pause for 100ms to ensure the slider loads.
        try? await Task.sleep(nanoseconds: UInt64(0.1 * 1_000_000_000))

        guard let slider = volumeView.subviews.first(where: { $0 is UISlider }) as? UISlider else {
            os_log(.error, log: AlarmRingManager.logger, "Volume slider could not be found.")
            return nil
        }

        let previousVolume = slider.value
        os_log(.info, log: AlarmRingManager.logger, "Setting system volume to %f.", volume)
        slider.value = volume
        volumeView.removeFromSuperview()

        return previousVolume
    }

    private func enforcementTimerTriggered(targetSystemVolume: Float) {
        Task { @MainActor in
            let currentSystemVolume = await self.getSystemVolumeAsync()
            guard self.volumeEnforcementTimer != nil else { return }
            if abs(currentSystemVolume - targetSystemVolume) > 0.01 {
                os_log(.debug, log: AlarmRingManager.logger, "System volume changed. Restoring to %f.", targetSystemVolume)
                await self.setSystemVolume(volume: targetSystemVolume)
            }
        }
    }

    private func loadAudioPlayer(registrar: FlutterPluginRegistrar, assetAudioPath: String?) -> AVAudioPlayer? {
        let audioURL: URL

        if let assetAudioPath = assetAudioPath {
            // Use provided audio path
            if assetAudioPath.hasPrefix("assets/") || assetAudioPath.hasPrefix("asset/") {
                let filename = registrar.lookupKey(forAsset: assetAudioPath)
                guard let audioPath = Bundle.main.path(forResource: filename, ofType: nil) else {
                    os_log(.error, log: AlarmRingManager.logger, "Audio file not found: %@", assetAudioPath)
                    return nil
                }
                audioURL = URL(fileURLWithPath: audioPath)
            } else {
                guard let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
                    os_log(.error, log: AlarmRingManager.logger, "Document directory not found.")
                    return nil
                }
                audioURL = documentsDirectory.appendingPathComponent(assetAudioPath)
            }
        } else {
            // Use the bundled default alarm sound for iOS.
            // Under SwiftPM the resources are exposed via Bundle.module; under
            // CocoaPods they live in a nested alarm.bundle inside the framework.
            #if SWIFT_PACKAGE
            let resourceBundle: Bundle = .module
            #else
            let frameworkBundle = Bundle(for: Self.self)
            guard let bundleURL = frameworkBundle.url(forResource: "alarm", withExtension: "bundle"),
                  let nestedBundle = Bundle(url: bundleURL) else {
                os_log(.error, log: AlarmRingManager.logger, "alarm.bundle not found inside the framework")
                return nil
            }
            let resourceBundle = nestedBundle
            #endif
            guard let audioPath = resourceBundle.path(forResource: "default", ofType: "m4a") else {
                os_log(.error, log: AlarmRingManager.logger, "Default alarm sound 'default.m4a' not found in resource bundle")
                return nil
            }
            audioURL = URL(fileURLWithPath: audioPath)
            os_log(.debug, log: AlarmRingManager.logger, "Using bundled default alarm sound: %@", audioURL.absoluteString)
        }

        do {
            let audioPlayer = try AVAudioPlayer(contentsOf: audioURL)
            os_log(.debug, log: AlarmRingManager.logger, "Audio player loaded from: %@", audioURL.absoluteString)
            return audioPlayer
        } catch {
            os_log(.error, log: AlarmRingManager.logger, "Error loading audio player: %@", error.localizedDescription)
            return nil
        }
    }

    @MainActor
    private func fadeVolume(steps: [VolumeFadeStep]) {
        guard let audioPlayer = self.audioPlayer else {
            os_log(.error, log: AlarmRingManager.logger, "Cannot fade volume because audioPlayer is nil.")
            return
        }

        if !audioPlayer.isPlaying {
            os_log(.error, log: AlarmRingManager.logger, "Cannot fade volume because audioPlayer isn't playing.")
            return
        }

        audioPlayer.volume = Float(steps[0].volume)

        for i in 0 ..< steps.count - 1 {
            let startTime = steps[i].time
            let nextStep = steps[i + 1]
            // Subtract 50ms to avoid weird jumps that might occur when two fades collide.
            let fadeDuration = nextStep.time - startTime - 0.05
            let targetVolume = Float(nextStep.volume)

            // Schedule the fade using setVolume for a smooth transition
            let fadeTask = Task {
                try? await Task.sleep(nanoseconds: UInt64(startTime * 1_000_000_000))
                if Task.isCancelled || !audioPlayer.isPlaying {
                    return
                }
                os_log(.info, log: AlarmRingManager.logger, "Fading volume to %f over %f seconds.", targetVolume, fadeDuration)
                audioPlayer.setVolume(targetVolume, fadeDuration: fadeDuration)
            }
            self.pendingTasks.append(fadeTask)
        }
    }
}
