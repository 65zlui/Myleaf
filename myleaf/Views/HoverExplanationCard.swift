import SwiftUI

/// Floating card shown over the PDF preview with a passage translation and its
/// role in the surrounding text.
struct HoverExplanationCard: View {
    let passage: String
    let explanation: HoverExplanation?
    let isLoading: Bool
    let errorMessage: String?
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text(passage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                Spacer(minLength: 4)
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Close")
            }

            Divider()

            if isLoading {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Translating…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else if let explanation {
                if !explanation.translation.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Translation")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(explanation.translation)
                            .font(.callout)
                            .textSelection(.enabled)
                    }
                }
                if !explanation.role.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Role in text")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(explanation.role)
                            .font(.callout)
                            .textSelection(.enabled)
                    }
                }
            } else if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
    }
}
