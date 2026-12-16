import SwiftUI

/// A disposable receiving window. No storage, network or special permissions.
struct PracticeView: View {
    private enum Field { case draft, search }
    @FocusState private var focus: Field?
    @State private var draft = ""
    @State private var query = ""
    @State private var reviews = 0
    @State private var title = "DiveSky Practice"
    private let accent = Color(red: 0.80, green: 0.69, blue: 0.49)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Practice draft").font(.title2.bold())
                Spacer()
                Text("Reviews  \(reviews)").monospacedDigit().foregroundStyle(.secondary)
            }
            HStack {
                TextField("Search", text: $query)
                    .accessibilityLabel("Search")
                    .focused($focus, equals: .search)
                    .textFieldStyle(.roundedBorder)
                Button("Find") { focus = .search }.keyboardShortcut("f")
            }
            TextField("Draft editor", text: $draft, axis: .vertical)
                .font(.body)
                .textFieldStyle(.plain)
                .lineLimit(5...10)
                .accessibilityLabel("Draft editor")
                .focused($focus, equals: .draft)
                .padding(8)
                .frame(maxHeight: .infinity, alignment: .topLeading)
                .frame(minHeight: 100)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            HStack {
                Button("Reset") {
                    draft = ""
                    query = ""
                    reviews = 0
                    title = "DiveSky Practice"
                    focus = .draft
                }
                .keyboardShortcut("r")
                Spacer()
                Button("Review calendar") { review("Calendar") }
                Button("Review draft") { review("Draft") }
                    .buttonStyle(.glassProminent)
                    .tint(Color(red: 0.53, green: 0.36, blue: 0.10))
            }
            Text("Nothing is saved or sent. Reset returns focus to the draft.")
                .font(.callout).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(minWidth: 414)
        .background(LinearGradient(colors: [accent.opacity(0.2), .clear], startPoint: .top, endPoint: .center))
        .navigationTitle(title)
        .onAppear { focus = .draft }
    }

    private func review(_ section: String) {
        reviews += 1
        // Changing the title must invalidate the previous command's anchor.
        title = "\(section) review \(reviews)"
        focus = .draft
    }
}
