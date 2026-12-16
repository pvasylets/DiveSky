import AppKit
import Carbon
import SwiftUI

@main
struct DiveSkyApp: App {
    @State private var model = ConsoleModel()
    @State private var hotKey = GlobalHotKey()
    @State private var hud = SessionHUD()

    var body: some Scene {
        Window("DiveSky", id: "console") {
            ConsoleWindow(model: model, hotKey: hotKey, hud: hud)
        }
        .defaultSize(width: 720, height: 590)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .windowSize) {
                Button("Compact Console") {
                    NSApp.mainWindow?.setContentSize(
                        NSSize(width: 432, height: 520))
                }.keyboardShortcut("1", modifiers: [.command, .option])
                Button("Standard Console") {
                    NSApp.mainWindow?.setContentSize(
                        NSSize(width: 720, height: 590))
                }.keyboardShortcut("2", modifiers: [.command, .option])
            }
            CommandGroup(after: .appInfo) {
                Button("Stop Current Command", action: model.stop)
                    .keyboardShortcut(.escape, modifiers: [])
                    .disabled(!model.showHUD && !model.settings.checking)
            }
        }

        MenuBarExtra("DiveSky", systemImage: model.busy ? "waveform.path" : "cursorarrow.rays") {
            MenuContent(model: model)
        }
    }
}

private struct MenuContent: View {
    @Environment(\.openWindow) private var openWindow
    let model: ConsoleModel

    var body: some View {
        Button("Open DiveSky") {
            NSApp.activate()
            openWindow(id: "console")
        }
        Button("Stop", action: model.stop)
            .disabled(!model.showHUD && !model.settings.checking)
        Divider()
        Button("Quit DiveSky") { NSApp.terminate(nil) }
    }
}

@MainActor
final class GlobalHotKey {
    private var openReference: EventHotKeyRef?
    private var voiceReference: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private(set) var registered = false
    private(set) var voiceRegistered = false
    var action: (() -> Void)?
    var voiceAction: (() -> Void)?

    func install() {
        guard handler == nil else { return }
        var specification = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                          eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let userData, let event else { return OSStatus(eventNotHandledErr) }
            var hotKey = EventHotKeyID()
            let status = GetEventParameter(event, OSType(kEventParamDirectObject),
                                           OSType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
            guard status == noErr, hotKey.signature == 0x43535450 else {
                return OSStatus(eventNotHandledErr)
            }
            let target = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
            let id = hotKey.id
            Task { @MainActor in
                if id == 1 { target.action?() }
                if id == 2 { target.voiceAction?() }
            }
            return noErr
        }, 1, &specification, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { return }
        registered = RegisterEventHotKey(UInt32(kVK_ANSI_Period), UInt32(cmdKey | shiftKey),
                                         EventHotKeyID(signature: 0x43535450, id: 1),
                                         GetApplicationEventTarget(), 0, &openReference) == noErr
        voiceRegistered = RegisterEventHotKey(UInt32(kVK_ANSI_Period), UInt32(cmdKey | optionKey),
                                              EventHotKeyID(signature: 0x43535450, id: 2),
                                              GetApplicationEventTarget(), 0, &voiceReference) == noErr
    }
}
