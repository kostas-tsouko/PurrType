import Foundation

// macOS memory-pressure notifications (normal / warning / critical).
// Auto engine mode uses these to decide when cloud transcription would
// actually help. No entitlement required. The Dispatch handler hops to the
// main actor before touching state.
@MainActor
final class MemoryPressureMonitor {
    private(set) var level: MemoryLevel = .normal
    var onChange: ((MemoryLevel) -> Void)?
    private var source: DispatchSourceMemoryPressure?

    func start() {
        guard source == nil else { return }
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.normal, .warning, .critical], queue: .main)
        source.setEventHandler { [weak self, weak source] in
            guard let source else { return }
            let event = source.data
            Task { @MainActor in self?.apply(event) }
        }
        source.resume()
        self.source = source
    }

    func stop() {
        source?.cancel()
        source = nil
        level = .normal
    }

    private func apply(_ event: DispatchSource.MemoryPressureEvent) {
        let next: MemoryLevel =
            event.contains(.critical) ? .critical :
            event.contains(.warning) ? .warning : .normal
        guard next != level else { return }
        level = next
        onChange?(next)
    }
}
