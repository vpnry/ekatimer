import AVFoundation

enum AlarmState {
    case scheduled
    case ringing
}

class AlarmConfiguration {
    let settings: AlarmSettings

    var state: AlarmState = .scheduled
    var timer: Timer?
    var immediateRingTask: Task<Void, Never>?

    init(settings: AlarmSettings) {
        self.settings = settings
    }
}
