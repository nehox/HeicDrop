import AppKit
import HeicDropCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Bindable var appState: AppState
    @State private var isDropTargeted = false

    private var qualityPercent: Int {
        Int((appState.jpegQuality * 100).rounded())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection
            dropZoneSection

            if appState.isProcessing {
                progressSection
            }

            settingsSection
            historySection
        }
        .padding(18)
        .frame(minWidth: 440, idealWidth: 460, minHeight: 520, idealHeight: 540)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 12) {
            appIconView
            VStack(alignment: .leading, spacing: 2) {
                Text("HeicDrop")
                    .font(.title2.weight(.semibold))
                Text("Convertisseur HEIC → JPG")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var appIconView: some View {
        if Bundle.main.bundlePath.hasSuffix(".app"),
           let iconImage = NSApp.applicationIconImage {
            Image(nsImage: iconImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 42, height: 42)
        }
    }

    // MARK: - Drop Zone

    private var dropZoneSection: some View {
        VStack(spacing: 10) {
            Image(systemName: isDropTargeted ? "arrow.down.doc.fill" : "photo.badge.plus")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(isDropTargeted ? Color.accentColor : Color.secondary)
                .symbolEffect(.bounce, value: isDropTargeted)

            VStack(spacing: 3) {
                Text("Glissez-déposez vos fichiers ou dossiers HEIC ici")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("Les fichiers JPG sont enregistrés dans le même dossier.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button("Choisir des fichiers…") {
                presentOpenPanel()
            }
            .controlSize(.regular)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 16)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isDropTargeted ? Color.accentColor.opacity(0.10) : Color(nsColor: .controlBackgroundColor))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.30),
                    style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1.25, dash: [6, 4])
                )
        }
        .animation(.easeInOut(duration: 0.15), value: isDropTargeted)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: handleDrop(providers:))
    }

    // MARK: - Progress

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(appState.totalCount > 0 ? "Conversion en cours…" : "Analyse des fichiers…")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if appState.totalCount > 0 {
                    Text("\(appState.completedCount) / \(appState.totalCount)")
                        .font(.caption.monospacedDigit().weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            if appState.totalCount > 0 {
                ProgressView(
                    value: Double(appState.completedCount),
                    total: Double(appState.totalCount)
                )
                .progressViewStyle(.linear)
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
            }
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Settings Card

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Toggle(
                    "Supprimer l'original après conversion (Corbeille)",
                    isOn: $appState.deleteSourceOnSuccess
                )
                .toggleStyle(.checkbox)
                .font(.subheadline.weight(.medium))

                Text("L'image source n'est mise à la Corbeille que si le JPG est créé et vérifié.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 20)
            }

            Divider()

            HStack(spacing: 12) {
                Text("Qualité JPG : \(qualityPercent) %")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 112, alignment: .leading)

                Slider(value: $appState.jpegQuality, in: 0.50...1.00, step: 0.05)
                    .controlSize(.small)
            }
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
        }
    }

    // MARK: - Summary & Recent Items

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                SummaryPill(
                    title: "Convertis",
                    count: appState.convertedCount,
                    color: .green
                )
                SummaryPill(
                    title: "Ignorés",
                    count: appState.totalIgnoredCount,
                    color: .orange
                )
                SummaryPill(
                    title: "Erreurs",
                    count: appState.failedCount,
                    color: .red
                )

                Spacer()

                Button("Effacer") {
                    appState.clearHistory()
                }
                .buttonStyle(.borderless)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .disabled(appState.isProcessing || !appState.hasHistory)
            }

            Group {
                if appState.outcomes.isEmpty {
                    VStack(spacing: 4) {
                        Spacer()
                        if appState.ignoredCount > 0 {
                            Text("Aucun fichier HEIC trouvé (\(appState.ignoredCount) ignoré\(appState.ignoredCount > 1 ? "s" : "")).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Aucune conversion récente.")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, minHeight: 110)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(appState.outcomes.indices.reversed()), id: \.self) { index in
                                OutcomeRow(outcome: appState.outcomes[index])
                                if index != appState.outcomes.indices.first {
                                    Divider()
                                        .padding(.leading, 30)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .frame(minHeight: 110)
                }
            }
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
            }
        }
    }

    // MARK: - Actions

    private func presentOpenPanel() {
        let panel = NSOpenPanel()
        panel.title = "Choisir des fichiers ou dossiers HEIC"
        panel.prompt = "Convertir"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.heic, .heif]

        if panel.runModal() == .OK, !panel.urls.isEmpty {
            appState.enqueue(urls: panel.urls)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }
        guard !fileProviders.isEmpty else { return false }

        let collector = DropURLCollector(expectedCount: fileProviders.count) { urls in
            appState.enqueue(urls: urls)
        }

        for provider in fileProviders {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                let url = data.flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                Task { @MainActor in
                    collector.record(url)
                }
            }
        }

        return true
    }
}

// MARK: - Supporting Views & Helpers

private struct SummaryPill: View {
    let title: String
    let count: Int
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(count > 0 ? color : Color.secondary.opacity(0.35))
                .frame(width: 6, height: 6)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("\(count)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(count > 0 ? .primary : .secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background {
            Capsule(style: .continuous)
                .fill(count > 0 ? color.opacity(0.12) : Color(nsColor: .controlBackgroundColor))
        }
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(
                    count > 0 ? color.opacity(0.30) : Color(nsColor: .separatorColor).opacity(0.5),
                    lineWidth: 0.75
                )
        }
    }
}

private struct OutcomeRow: View {
    let outcome: ConversionOutcome

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: iconName)
                .font(.system(size: 13))
                .foregroundStyle(iconColor)
                .frame(width: 16, alignment: .center)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(filename)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(detailText)
                    .font(.caption2)
                    .foregroundStyle(detailColor)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private var filename: String {
        switch outcome {
        case .converted(let source, _, _),
             .skippedExisting(let source, _),
             .failed(let source, _):
            return source.lastPathComponent
        }
    }

    private var iconName: String {
        switch outcome {
        case .converted:
            return "checkmark.circle.fill"
        case .skippedExisting:
            return "minus.circle.fill"
        case .failed:
            return "xmark.circle.fill"
        }
    }

    private var iconColor: Color {
        switch outcome {
        case .converted:
            return .green
        case .skippedExisting:
            return .orange
        case .failed:
            return .red
        }
    }

    private var detailText: String {
        switch outcome {
        case .converted(_, let destination, let trashedSource):
            if trashedSource {
                return "→ \(destination.lastPathComponent) • Original mis à la Corbeille"
            }
            return "→ \(destination.lastPathComponent)"
        case .skippedExisting(_, let destination):
            return "Ignoré : \(destination.lastPathComponent) existe déjà"
        case .failed(_, let reason):
            return reason
        }
    }

    private var detailColor: Color {
        switch outcome {
        case .converted, .skippedExisting:
            return .secondary
        case .failed:
            return .red
        }
    }
}

@MainActor
private final class DropURLCollector {
    private var remaining: Int
    private var urls: [URL] = []
    private let onComplete: ([URL]) -> Void

    init(expectedCount: Int, onComplete: @escaping ([URL]) -> Void) {
        self.remaining = expectedCount
        self.onComplete = onComplete
    }

    func record(_ url: URL?) {
        if let url, url.isFileURL {
            urls.append(url.standardizedFileURL)
        }
        remaining -= 1
        if remaining == 0, !urls.isEmpty {
            onComplete(urls)
        }
    }
}
