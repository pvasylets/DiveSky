import Foundation
import Observation
import SwiftUI

struct ModelRequest: Identifiable, Equatable {
    let id = UUID()
    let provider: PlannerBackend
    let image: Bool

    var detail: String {
        [provider.rawValue, provider.isRemote ? "Cloud" : "Local", image ? "Window image" : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/// A connection test can overlap a command. Each request owns only its
/// indicator, even if a cancelled provider responds out of order.
@MainActor @Observable
final class ModelActivity {
    private var requests: [ModelRequest] = []
    var current: ModelRequest? { requests.last }
    @ObservationIgnored var changed: (() -> Void)?

    func during<T>(_ request: ModelRequest, operation: @MainActor () async throws -> T) async throws -> T {
        try Task.checkCancellation()
        requests.append(request)
        changed?()
        defer { finish(request.id) }
        return try await withTaskCancellationHandler {
            await Task.yield()
            try Task.checkCancellation()
            let result = try await operation()
            try Task.checkCancellation()
            return result
        } onCancel: {
            Task { @MainActor in self.finish(request.id) }
        }
    }

    private func finish(_ id: UUID) {
        guard let index = requests.firstIndex(where: { $0.id == id }) else { return }
        requests.remove(at: index)
        changed?()
    }
}

struct ThinkingIndicator: View {
    let request: ModelRequest
    var suppressMotion = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.title2)
                .foregroundStyle(Color(red: 0.80, green: 0.69, blue: 0.49))
                .symbolEffect(.pulse, options: .repeating, isActive: !(reduceMotion || suppressMotion))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("AI is thinking…").font(.headline)
                Text(request.detail).font(.subheadline).foregroundStyle(.secondary)
                    .lineLimit(2).minimumScaleFactor(0.85)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
