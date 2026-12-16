import Foundation

/// There can be only one visible review. A cancelled review cannot consume
/// a response meant for its replacement, even if cancellation arrives late.
@MainActor
final class ReviewGate {
    private var waiting: (id: UUID, continuation: CheckedContinuation<Bool, Never>)?
    var isWaiting: Bool { waiting != nil }

    func wait() async throws -> Bool {
        try Task.checkCancellation()
        guard waiting == nil else { throw DesktopError.stale }
        let id = UUID()
        let allowed = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                waiting = (id, continuation)
            }
        } onCancel: {
            Task { @MainActor in
                if self.waiting?.id == id { self.respond(false) }
            }
        }
        try Task.checkCancellation()
        return allowed
    }

    func respond(_ allow: Bool) {
        let request = waiting
        waiting = nil
        request?.continuation.resume(returning: allow)
    }
}
