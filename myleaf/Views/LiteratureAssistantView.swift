import SwiftUI
import AppKit

/// Modal panel for asking the literature assistant (pi CLI + web_search).
struct LiteratureAssistantView: View {
    var model: LiteratureAssistantModel
    let documentContext: () -> String
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Literature Assistant", systemImage: "sparkles")
                    .font(.title2.bold())
                Spacer()
                if model.isRunning {
                    Button("Stop") {
                        model.cancel()
                    }
                }
                Button("Done") {
                    model.cancel()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding()

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Preset queries")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 8)], spacing: 8) {
                        ForEach(LiteratureAssistantModel.presetQueries, id: \.self) { preset in
                            Button(preset) {
                                query = preset
                                model.run(preset, documentContext: documentContext())
                            }
                            .buttonStyle(.bordered)
                            .disabled(model.isRunning)
                        }
                    }

                    HStack(spacing: 8) {
                        TextField("Ask about the current document...", text: $query)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit {
                                model.run(query, documentContext: documentContext())
                            }
                        Button("Search") {
                            model.run(query, documentContext: documentContext())
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.isRunning || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if model.isRunning {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Searching literature with pi…")
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let error = model.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout)
                            .foregroundStyle(.red)
                    }

                    if let answer = model.answer {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(model.lastQuery ?? "Answer")
                                    .font(.headline)
                                    .lineLimit(1)
                                Spacer()
                                Button("Copy") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(answer, forType: .string)
                                }
                                .controlSize(.small)
                            }
                            Text(answer)
                                .font(.body)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(12)
                        .background(
                            Color(nsColor: .controlBackgroundColor),
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                    }
                }
                .padding()
            }
        }
        .frame(width: 620, height: 520)
        .onDisappear {
            model.cancel()
        }
    }
}
