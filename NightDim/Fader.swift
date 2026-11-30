import Foundation

/// Drives a time-based 0...1 progress ramp on the main queue. Starting a new ramp
/// cancels any in-flight one, so an interrupted fade-out cleanly becomes a fade-in
/// (e.g. the user touches the keyboard while we're still dimming).
final class Fader {
    private var timer: DispatchSourceTimer?

    func cancel() {
        timer?.cancel()
        timer = nil
    }

    /// Calls `onStep(progress)` ~`steps` times over `duration`, finishing at 1.0,
    /// then `completion`. If `duration <= 0`, fires a single 1.0 step immediately
    /// (i.e. an instant, non-animated change).
    func run(duration: TimeInterval,
             steps: Int = 24,
             onStep: @escaping (Double) -> Void,
             completion: (() -> Void)? = nil) {
        cancel()

        guard duration > 0, steps > 0 else {
            onStep(1.0)
            completion?()
            return
        }

        let interval = duration / Double(steps)
        var tick = 0
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler { [weak self] in
            tick += 1
            let progress = min(1.0, Double(tick) / Double(steps))
            onStep(progress)
            if progress >= 1.0 {
                self?.cancel()
                completion?()
            }
        }
        self.timer = timer
        timer.resume()
    }
}
