import AVFoundation
import Flutter
import os.log

class BackgroundAudioManager: NSObject {
    static let shared = BackgroundAudioManager()
    static let audioQueue = DispatchQueue(label: "com.gdelataillade.alarm.audioSession", qos: .userInitiated)

    private static let logger = OSLog(subsystem: ALARM_BUNDLE, category: "BackgroundAudioManager")

    private let stateLock = NSLock()
    private var desiredSessionId: UInt64 = 0
    private var scheduledAlarms: Set<Int> = []
    private var silentAudioPlayer: AVAudioPlayer?
    private var isObservingInterruption = false

    override private init() {
        super.init()
    }

    private func nextSessionId() -> UInt64 {
        stateLock.lock()
        defer { stateLock.unlock() }
        desiredSessionId &+= 1
        return desiredSessionId
    }

    private func isCurrentSession(_ sessionId: UInt64) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return desiredSessionId == sessionId
    }

    func start(registrar: FlutterPluginRegistrar) {
        let filename = registrar.lookupKey(forAsset: "assets/long_blank.mp3", fromPackage: "alarm")
        guard let audioPath = Bundle.main.path(forResource: filename, ofType: nil) else {
            os_log(.error, log: BackgroundAudioManager.logger, "Could not find silent audio file.")
            return
        }
        let targetSessionId = nextSessionId()

        Self.audioQueue.async { [weak self] in
            guard let self = self, self.isCurrentSession(targetSessionId) else { return }
            self.startOnAudioQueue(audioPath: audioPath)
        }
    }

    private func startOnAudioQueue(audioPath: String) {
        if self.silentAudioPlayer != nil {
            os_log(.debug, log: BackgroundAudioManager.logger, "Silent player already running.")
            return
        }

        let audioUrl = URL(fileURLWithPath: audioPath)

        let player: AVAudioPlayer
        do {
            player = try AVAudioPlayer(contentsOf: audioUrl)
        } catch {
            os_log(.error, log: BackgroundAudioManager.logger, "Could not create and play silent audio player: %@", error.localizedDescription)
            return
        }

        self.mixOtherAudios()
        player.numberOfLoops = -1
        player.volume = 0.01
        player.prepareToPlay()
        player.play()
        self.silentAudioPlayer = player
        if !self.isObservingInterruption {
            NotificationCenter.default.addObserver(self, selector: #selector(self.handleInterruption), name: AVAudioSession.interruptionNotification, object: nil)
            self.isObservingInterruption = true
        }

        os_log(.debug, log: BackgroundAudioManager.logger, "Started silent player.")
    }

    func refresh(registrar: FlutterPluginRegistrar) {
        let filename = registrar.lookupKey(forAsset: "assets/long_blank.mp3", fromPackage: "alarm")
        let audioPath = Bundle.main.path(forResource: filename, ofType: nil)
        let targetSessionId = nextSessionId()

        Self.audioQueue.async { [weak self] in
            guard let self = self, self.isCurrentSession(targetSessionId) else { return }
            guard let player = self.silentAudioPlayer else {
                os_log(.debug, log: BackgroundAudioManager.logger, "Cannot refresh silent player since it's not running. Starting it.")
                if let audioPath = audioPath {
                    self.startOnAudioQueue(audioPath: audioPath)
                } else {
                    os_log(.error, log: BackgroundAudioManager.logger, "Could not find silent audio file.")
                }
                return
            }

            self.mixOtherAudios()
            player.pause()
            player.play()
            os_log(.debug, log: BackgroundAudioManager.logger, "Refreshed silent player.")
        }
    }

    func stop() {
        _ = nextSessionId()
        Self.audioQueue.async { [weak self] in
            guard let self = self else { return }
            guard let player = self.silentAudioPlayer else {
                os_log(.debug, log: BackgroundAudioManager.logger, "Silent player already stopped.")
                return
            }

            if self.isObservingInterruption {
                NotificationCenter.default.removeObserver(self, name: AVAudioSession.interruptionNotification, object: nil)
                self.isObservingInterruption = false
            }
            player.stop()
            self.silentAudioPlayer = nil
            os_log(.debug, log: BackgroundAudioManager.logger, "Stopped silent player.")
        }
    }

    private func mixOtherAudios() {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            if audioSession.category != .playback || audioSession.mode != .default || !audioSession.categoryOptions.contains(.mixWithOthers) {
                try audioSession.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            }
            try audioSession.setActive(true)
            os_log(.debug, log: BackgroundAudioManager.logger, "Play concurrently with other audio sources.")
        } catch {
            os_log(.error, log: BackgroundAudioManager.logger, "Error setting up audio session with option mixWithOthers: %@", error.localizedDescription)
        }
    }

    @objc private func handleInterruption(notification: Notification) {
        guard let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue)
        else {
            return
        }

        Self.audioQueue.async { [weak self] in
            switch type {
                case .began:
                    os_log(.debug, log: BackgroundAudioManager.logger, "Interruption began.")
                    self?.silentAudioPlayer?.play()
                case .ended:
                    os_log(.debug, log: BackgroundAudioManager.logger, "Interruption ended.")
                    self?.silentAudioPlayer?.play()
                default:
                    break
            }
        }
    }
}
