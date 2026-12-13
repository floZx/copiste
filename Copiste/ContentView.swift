import CopisteCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            if model.jobs.isEmpty {
                DropZone(isTargeted: isTargeted)
            } else {
                List {
                    ForEach(model.jobs) { job in
                        JobRow(job: job)
                    }
                }
                .listStyle(.inset)
                .overlay {
                    if isTargeted {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color.accentColor, lineWidth: 3)
                            .padding(6)
                    }
                }
            }
            Divider()
            EngineBar()
        }
        .frame(minWidth: 560, minHeight: 380)
        .dropDestination(for: URL.self) { urls, _ in
            model.add(urls)
            return true
        } isTargeted: { isTargeted = $0 }
        .toolbar {
            ToolbarItemGroup {
                Button {
                    model.clearFinished()
                } label: {
                    Label("Vider la liste", systemImage: "trash")
                }
                .help("Retirer de la liste les partitions déjà lues")
                .disabled(!model.hasFinishedJobs)
                Button {
                    model.chooseFiles()
                } label: {
                    Label("Ajouter des partitions", systemImage: "plus")
                }
                .help("Choisir des PDF ou des images de partitions")
            }
        }
        .sheet(isPresented: $model.showsLog) { LogSheet() }
        .task { model.start() }
    }
}

/// L'écran d'accueil : on y dépose ses partitions.
private struct DropZone: View {
    @EnvironmentObject private var model: AppModel
    let isTargeted: Bool

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "music.note.list")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(isTargeted ? Color.accentColor : .secondary)
            Text("Dépose ici des PDF ou des images de partitions")
                .font(.title3)
            Text("Chaque partition est lue sur ce Mac et enregistrée en MusicXML à côté du fichier d'origine.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Choisir des fichiers…") { model.chooseFiles() }
                .controlSize(.large)
                .padding(.top, 4)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary.opacity(0.4))
                .padding(16)
        }
    }
}

/// Une partition de la liste.
private struct JobRow: View {
    @EnvironmentObject private var model: AppModel
    let job: Job

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: OutputNaming.isPDF(job.input) ? "doc.richtext" : "photo")
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(job.input.lastPathComponent)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                status
            }
            Spacer()
            actions
        }
        .padding(.vertical, 5)
    }

    @ViewBuilder private var status: some View {
        switch job.status {
        case .waiting:
            Text(model.engine == nil ? "En attente de l'installation de ScannerCore" : "En attente")
                .foregroundStyle(.secondary)
        case .reading(let since):
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                TimelineView(.periodic(from: since, by: 1)) { context in
                    Text("Lecture… \(Int(context.date.timeIntervalSince(since))) s")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        case .done(let output, let summary, let seconds):
            Text(doneText(output: output, summary: summary, seconds: seconds))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        case .failed(let message, _):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .lineLimit(2)
        }
    }

    @ViewBuilder private var actions: some View {
        switch job.status {
        case .done(let output, _, _):
            Button("Ouvrir") { NSWorkspace.shared.open(output) }
                .help("Ouvrir le MusicXML avec l'app habituelle (MuseScore…)")
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([output])
            } label: {
                Image(systemName: "folder")
            }
            .help("Afficher dans le Finder")
            .accessibilityLabel("Afficher dans le Finder")
        case .failed:
            Button("Réessayer") { model.retry(job) }
        default:
            EmptyView()
        }
    }

    private func doneText(output: URL, summary: ReadingSummary?, seconds: TimeInterval) -> String {
        var parts = ["→ \(output.lastPathComponent)"]
        if let chords = summary?.chords, chords > 0 { parts.append(chords == 1 ? "1 accord" : "\(chords) accords") }
        parts.append("\(Int(seconds.rounded())) s")
        return parts.joined(separator: " · ")
    }
}

/// La barre du bas : la version de ScannerCore en service et sa mise à jour.
private struct EngineBar: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.medium))
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer()
            if model.isInstalling || !model.installLog.isEmpty {
                Button("Détails") { model.showsLog = true }
            }
            button
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    @ViewBuilder private var icon: some View {
        switch model.activity {
        case .installing, .checking:
            ProgressView().controlSize(.small).frame(width: 20)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).frame(width: 20)
        case .idle:
            Image(systemName: model.updateAvailable ? "arrow.down.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(model.updateAvailable ? Color.accentColor : .green)
                .frame(width: 20)
        }
    }

    private var title: String {
        switch model.activity {
        case .installing(let step):
            return model.engine == nil ? "Installation de ScannerCore : \(step)" : "Mise à jour : \(step)"
        case .checking:
            return "Recherche de mises à jour…"
        case .failed(let message):
            return message
        case .idle:
            guard let engine = model.engine else { return "ScannerCore n'est pas installé" }
            if model.updateAvailable, let latest = model.latestVersion {
                return "ScannerCore \(latest) est disponible (tu as la \(engine.version))"
            }
            return "ScannerCore \(engine.version) · à jour"
        }
    }

    private var subtitle: String? {
        guard let engine = model.engine else {
            return model.isInstalling ? "La première installation prend 1 à 2 minutes." : nil
        }
        let date = engine.installedAt.formatted(date: .abbreviated, time: .shortened)
        return "Lecteur copista-2m (KobiMusic) · installé le \(date)"
    }

    @ViewBuilder private var button: some View {
        if model.isInstalling {
            EmptyView()
        } else if model.engine == nil {
            Button("Installer") { model.update() }.buttonStyle(.borderedProminent)
        } else if model.updateAvailable {
            Button("Mettre à jour") { model.update() }.buttonStyle(.borderedProminent)
        } else {
            Button("Rechercher") { model.checkForUpdate() }
                .disabled(model.activity == .checking)
                .help("Rechercher une nouvelle version de ScannerCore sur GitHub")
        }
    }
}

/// Le déroulé de la dernière installation ou mise à jour.
private struct LogSheet: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Journal de la mise à jour").font(.headline)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(model.installLog.enumerated()), id: \.offset) { index, line in
                            Text(line)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(index)
                        }
                    }
                    .padding(8)
                }
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .onChange(of: model.installLog.count) { _, count in
                    proxy.scrollTo(count - 1, anchor: .bottom)
                }
            }
            HStack {
                Button("Ouvrir le fichier journal") { model.openLogFile() }
                Spacer()
                Button("Fermer") { model.showsLog = false }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 680, height: 460)
    }
}
