import SwiftUI

/// Shows the structured build log of the most recent LaTeX compilation:
/// engine, input, command, engine output, exit status, and duration.
struct BuildLogView: View {
    @Environment(\.dismiss) private var dismiss

    let log: String
    let logFile: URL?
    var clipboard: any ClipboardServicing = PlatformServices.clipboard
    var fileOpener: any FileOpeningServicing = PlatformServices.fileOpener

    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Label("Build Log", systemImage: "doc.text.magnifyingglass")
                    .font(.title2.bold())

                Spacer()

                if let logFile {
                    Button("Reveal in Finder") {
                        fileOpener.reveal(url: logFile)
                    }
                }

                Button(copied ? "Copied" : "Copy") {
                    clipboard.copy(log)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        copied = false
                    }
                }

                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()

            Divider()

            ScrollView(.vertical) {
                Text(log.isEmpty ? "No log available." : log)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .background(Color.myleafTextBackground)

            Divider()

            HStack(spacing: 12) {
                if let logFile {
                    Text(logFile.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text("Log file unavailable")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Logs Folder") {
                    try? FileManager.default.createDirectory(
                        at: BuildLogStore.directory,
                        withIntermediateDirectories: true
                    )
                    fileOpener.open(url: BuildLogStore.directory)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(width: 780, height: 560)
    }
}
