import AppKit
import CopisteCore
import Foundation

/// Une partition déposée dans Copiste et où en est sa lecture.
struct Job: Identifiable {
    enum Status {
        case waiting
        case reading(since: Date)
        case done(output: URL, summary: ReadingSummary?, seconds: TimeInterval)
        case failed(message: String, log: String)
    }

    let id = UUID()
    let input: URL
    var status: Status = .waiting
}

/// L'état de ScannerCore : installé ou non, en cours de mise à jour, à jour.
enum EngineActivity: Equatable {
    case idle
    case checking
    case installing(step: String)
    case failed(message: String)
}

@MainActor
final class AppModel: ObservableObject {
    @Published var jobs: [Job] = []
    @Published private(set) var engine: InstalledEngine?
    @Published private(set) var latestVersion: String?
    @Published private(set) var activity: EngineActivity = .idle
    @Published private(set) var installLog: [String] = []
    @Published var showsLog = false

    private let paths = EnginePaths.standard
    private var isReading = false

    init() {
        engine = InstalledEngine.load(from: paths)
    }

    var updateAvailable: Bool {
        guard let latestVersion, let latest = Version(latestVersion) else { return false }
        guard let engine, let current = Version(engine.version) else { return true }
        return current < latest
    }

    var isInstalling: Bool {
        if case .installing = activity { return true }
        return false
    }

    // MARK: - Démarrage

    /// Au lancement : installe ScannerCore la première fois, sinon regarde s'il existe une version plus récente.
    func start() {
        if engine == nil {
            update()
        } else {
            checkForUpdate()
        }
    }

    func checkForUpdate() {
        guard !isInstalling else { return }
        activity = .checking
        Task {
            do {
                latestVersion = try await EngineInstaller(paths: paths).latestVersion()
                activity = .idle
            } catch {
                activity = .failed(message: "Impossible de joindre GitHub pour vérifier les mises à jour.")
            }
        }
    }

    // MARK: - Mise à jour

    func update() {
        guard !isInstalling else { return }
        installLog = []
        activity = .installing(step: EngineInstaller.Step.checkingTools.rawValue)
        let installer = EngineInstaller(paths: paths)
        Task {
            do {
                let installed = try await installer.install(
                    step: { step in Task { @MainActor in self.activity = .installing(step: step.rawValue) } },
                    log: { line in Task { @MainActor in self.appendLog(line) } })
                engine = installed
                latestVersion = installed.version
                activity = .idle
                readNext()
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                if let details = (error as? CopisteError)?.details { appendLog(details) }
                activity = .failed(message: engine == nil
                    ? "Installation impossible : \(message)"
                    : "Mise à jour impossible : \(message) La version \(engine!.version) reste en service.")
            }
        }
    }

    private func appendLog(_ line: String) {
        installLog.append(line)
        if installLog.count > 3000 { installLog.removeFirst(installLog.count - 3000) }
    }

    func openLogFile() {
        NSWorkspace.shared.open(paths.updateLog)
    }

    // MARK: - Lectures

    func add(_ urls: [URL]) {
        let inputs = OutputNaming.inputs(from: urls)
        jobs.append(contentsOf: inputs.map { Job(input: $0) })
        readNext()
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [.pdf, .image]
        panel.message = "Choisis des PDF ou des images de partitions (ou un dossier)."
        panel.prompt = "Lire"
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func retry(_ job: Job) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }) else { return }
        jobs[index].status = .waiting
        readNext()
    }

    func clearFinished() {
        jobs.removeAll { job in
            switch job.status {
            case .done, .failed: return true
            default: return false
            }
        }
    }

    var hasFinishedJobs: Bool {
        jobs.contains { job in
            switch job.status {
            case .done, .failed: return true
            default: return false
            }
        }
    }

    /// Une partition à la fois : ScannerCore le demande, et le Mac reste réactif.
    private func readNext() {
        guard !isReading, !isInstalling, let engine,
              let index = jobs.firstIndex(where: { if case .waiting = $0.status { return true } else { return false } })
        else { return }
        isReading = true
        let start = Date()
        jobs[index].status = .reading(since: start)
        let id = jobs[index].id
        let input = jobs[index].input
        let converter = ScoreConverter(engine: engine, paths: paths)
        Task {
            let status: Job.Status
            do {
                let result = try await converter.convert(input)
                status = .done(output: result.output, summary: result.summary, seconds: Date().timeIntervalSince(start))
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                status = .failed(message: message, log: (error as? CopisteError)?.details ?? "")
            }
            if let current = jobs.firstIndex(where: { $0.id == id }) { jobs[current].status = status }
            isReading = false
            readNext()
        }
    }
}
