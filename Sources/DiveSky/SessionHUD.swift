import AppKit
import SwiftUI

@MainActor
final class SessionHUD {
    private(set) var window: NSPanel?

    private var delay: Task<Void, Never>?

    /// Construct the nonactivating panel when connecting the console,
    /// without ordering it onscreen or starting any provider request.
    func prepare(model: ConsoleModel) {
        guard window == nil else { return }
        let panel = create(model: model)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        // Resolve SwiftUI text and symbol resources before the first call.
        // This offscreen view is never attached to a visible window.
        let preview = ThinkingIndicator(request: ModelRequest(provider: .apple, image: false), suppressMotion: true)
        let host = NSHostingView(rootView: preview.frame(width: 290, height: 62))
        host.layoutSubtreeIfNeeded()
    }

    func update(model: ConsoleModel) {
        delay?.cancel()
        guard model.showHUD else {
            window?.orderOut(nil)
            return
        }
        if !model.voiceSession && model.thinking == nil && window?.isVisible != true {
            delay = Task { [weak self, weak model] in
                do { try await Task.sleep(for: .milliseconds(130)) } catch { return }
                if let model, model.showHUD { self?.show(model) }
            }
        } else {
            show(model)
        }
    }

    private func show(_ model: ConsoleModel) {
        let panel = window ?? create(model: model)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 9))
        }
        panel.orderFrontRegardless()
    }

    private func create(model: ConsoleModel) -> NSPanel {
        let size = NSSize(width: 400, height: 80)
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.animationBehavior = .none
        panel.title = "DiveSky Session"
        panel.contentView = NSHostingView(rootView: HUDContent(model: model).frame(width: size.width, height: size.height))
        window = panel
        return panel
    }
}

private struct HUDContent: View {
    let model: ConsoleModel
    private let accent = Color(red: 0.80, green: 0.69, blue: 0.49)

    var body: some View {
        let speaking = model.voiceSession && !model.busy && !model.transcript.isEmpty && !model.isError
        HStack(spacing: 16) {
            if let request = model.thinking {
                ThinkingIndicator(request: request, concurrent: model.concurrentRequests)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                if model.voiceSession {
                    HStack(spacing: 2) {
                        ForEach(model.levels.indices, id: \.self) { i in
                            Capsule()
                                .fill(accent)
                                .frame(width: 3, height: 5 + CGFloat(model.levels[i]) * 33)
                        }
                    }
                    .animation(.linear(duration: 0.05), value: model.levels)
                    .accessibilityLabel("Microphone level")
                } else {
                    Image(systemName: "cursorarrow.rays")
                        .font(.title2).foregroundStyle(accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(speaking ? model.transcript : model.status)
                        .font(.system(size: speaking ? 22 : 17, weight: .semibold))
                        .lineLimit(1).truncationMode(.middle)
                    Text(speaking ? model.status : model.target?.name ?? "DiveSky")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(action: model.stop) {
                Image(systemName: "stop.fill").frame(width: 32, height: 32)
                    .background(.white.opacity(0.13), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop session")
            .help("Stop DiveSky and release the microphone")
        }
        .padding(.horizontal, 18)
        .frame(height: 70)
        .foregroundStyle(.white)
        .background(Color(white: 0.105).opacity(0.96), in: RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.16))
        }
        .padding(4)
    }
}
