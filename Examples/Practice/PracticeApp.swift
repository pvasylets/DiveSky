import SwiftUI

@main
struct PracticeApp: App {
    var body: some Scene {
        Window("DiveSky Practice", id: "practice") {
            PracticeView()
        }
        .defaultSize(width: 560, height: 330)
        .windowResizability(.contentMinSize)
        .restorationBehavior(.disabled)
    }
}
