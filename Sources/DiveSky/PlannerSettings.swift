import DiveSkyCore
import Foundation
import Observation

/// Credentials and remote image opt-in are session-only. Switching
/// providers always clears the image opt-in.
@MainActor @Observable
final class PlannerSettings {
    var commandsOnly = UserDefaults.standard.bool(forKey: "commandsOnly") {
        didSet {
            if commandsOnly { shareRemoteImage = false }
            UserDefaults.standard.set(commandsOnly, forKey: "commandsOnly")
        }
    }

    func requirePlanner() throws {
        if commandsOnly {
            throw DesktopError.unsupported("Direct commands only. Try “show controls” or enable the planner in Settings.")
        }
    }

    var allowVision = UserDefaults.standard.bool(forKey: "allowVision") {
        didSet { UserDefaults.standard.set(allowVision, forKey: "allowVision") }
    }
    var plannerBackend = PlannerBackend(rawValue: UserDefaults.standard.string(forKey: "planner") ?? "") ?? .apple {
        didSet {
            shareRemoteImage = false
            connectionStatus = ""
            UserDefaults.standard.set(plannerBackend.rawValue, forKey: "planner")
        }
    }
    var ollamaModel = UserDefaults.standard.string(forKey: "ollamaModel") ?? "qwen3:4b" {
        didSet { UserDefaults.standard.set(ollamaModel, forKey: "ollamaModel") }
    }
    var openAIModel = "gpt-4.1-mini"
    var anthropicModel = "claude-sonnet-4-6"
    var openAIKey = ProcessInfo.processInfo.environment["OPENAI_API_KEY"] ?? ""
    var anthropicKey = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"] ?? ""
    var shareRemoteImage = false
    var includeFrame: Bool {
        !commandsOnly && (plannerBackend.isRemote ? shareRemoteImage : plannerBackend == .ollama && allowVision)
    }
    var providerModel: String {
        switch plannerBackend {
        case .openAI: openAIModel
        case .anthropic: anthropicModel
        default: ollamaModel
        }
    }
    var providerKey: String {
        switch plannerBackend {
        case .openAI: openAIKey
        case .anthropic: anthropicKey
        default: ""
        }
    }
    var connectionStatus = ""
    var checking = false

    let planner = LocalPlanner()
    var modelAvailable: Bool { planner.available }

    @ObservationIgnored private var check: Task<Void, Never>?
    func cancelCheck() { check?.cancel() }

    func checkConnection() {
        guard !checking else { return }
        let backend = plannerBackend
        let model = providerModel
        let key = providerKey
        checking = true
        connectionStatus = "Checking with a synthetic example…"
        check = Task {
            defer { checking = false; check = nil }
            do {
                let step = try await planner.next(goal: "Click the Blue button.", app: "Color chooser",
                    controls: [Control(id: 1, role: "AXButton", name: "Green"), Control(id: 2, role: "AXButton", name: "Blue")],
                    steps: [], backend: backend, ollamaModel: model, image: nil, apiKey: key)
                guard backend == plannerBackend, model == providerModel else { return }
                if case .action(.press("#2")) = step { connectionStatus = "Connected · test passed" }
                else { connectionStatus = "Connected. The model missed the test target." }
            } catch is CancellationError { connectionStatus = "Test cancelled." }
            catch { connectionStatus = error.localizedDescription }
        }
    }
}
