import AppKit
import MoverCore
import Observation

final class SharedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = false

    var isOn: Bool {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}

public struct Problem: Equatable, Sendable {
    public let headline: String
    public let detail: String

    public init(headline: String, detail: String) {
        self.headline = headline
        self.detail = detail
    }
}

public struct SuccessNotice: Equatable, Sendable {
    public let title: String
    public let body: String
}

@MainActor
@Observable
public final class MoverModel {
    public enum Screen: Equatable {
        case needsFolder
        case waiting
        case moving(MoveProgress)
        case finished(MoveResult)
        case failed(Problem)
    }

    public private(set) var screen: Screen
    public private(set) var folder: URL? { didSet { usesCloud = CloudName.holds(folder) } }
    public private(set) var usesCloud: Bool
    public private(set) var cameraName = "camera"
    public private(set) var cameraModel: CameraModel?
    public private(set) var secondsUntilClose: Int?
    public private(set) var timeLeft: String?
    public private(set) var safety: VaultStatus
    public var keepsOriginals: Bool { didSet { keepFlag.isOn = keepsOriginals } }
    public var keepsSafetyCopies: Bool {
        didSet {
            safetyFlag.isOn = keepsSafetyCopies
            UserDefaults.standard.set(keepsSafetyCopies, forKey: Self.safetyKey)
        }
    }
    public var closesWhenDone: Bool { didSet { UserDefaults.standard.set(closesWhenDone, forKey: Self.closeKey) } }

    @ObservationIgnored public var onMoveEnded: (() -> Void)?
    @ObservationIgnored public var onClose: (() -> Void)?
    @ObservationIgnored var closeTick = Duration.seconds(1)
    @ObservationIgnored private var closing: Task<Void, Never>?
    @ObservationIgnored private let vault: SafetyVault
    @ObservationIgnored private let uploads = FileProviderUploads()
    @ObservationIgnored private let keepFlag = SharedFlag()
    @ObservationIgnored private let safetyFlag = SharedFlag()
    @ObservationIgnored private let stopFlag = SharedFlag()
    @ObservationIgnored private var startedAt = Date()
    @ObservationIgnored private var isWatching = false

    private static let folderKey = "destination"
    private static let keepKey = "keepOriginals"
    private static let safetyKey = "keepSafetyCopies"
    private static let closeKey = "closeWhenDone"

    public init(vault: SafetyVault = .standard) {
        self.vault = vault
        UserDefaults.standard.register(defaults: [Self.safetyKey: true])
        let saved = UserDefaults.standard.string(forKey: Self.folderKey)
        let keeps = UserDefaults.standard.bool(forKey: Self.keepKey)
        let copies = UserDefaults.standard.bool(forKey: Self.safetyKey)
        let destination = saved.map { URL(fileURLWithPath: $0, isDirectory: true) }
        folder = destination
        usesCloud = CloudName.holds(destination)
        screen = saved == nil ? .needsFolder : .waiting
        safety = VaultStatus()
        keepsOriginals = keeps
        closesWhenDone = UserDefaults.standard.bool(forKey: Self.closeKey)
        keepsSafetyCopies = copies
        keepFlag.isOn = keeps
        safetyFlag.isOn = copies
    }

    public init(
        example screen: Screen,
        folder: URL?,
        camera: CameraModel? = nil,
        timeLeft: String? = nil,
        safety: VaultStatus = VaultStatus(),
        keepsOriginals: Bool = false,
        closesWhenDone: Bool = false,
        secondsUntilClose: Int? = nil
    ) {
        vault = SafetyVault(root: FileManager.default.temporaryDirectory)
        self.screen = screen
        self.folder = folder
        usesCloud = CloudName.holds(folder)
        keepsSafetyCopies = true
        self.timeLeft = timeLeft
        self.safety = safety
        self.keepsOriginals = keepsOriginals
        self.closesWhenDone = closesWhenDone
        self.secondsUntilClose = secondsUntilClose
        cameraModel = camera
        if let camera { cameraName = camera.name }
        isWatching = true
    }

    public var isMoving: Bool {
        if case .moving = screen { true } else { false }
    }

    public var canStop: Bool {
        if case .moving(let progress) = screen { progress.stage < .remove } else { false }
    }

    public func watch() async {
        guard !isWatching else { return }
        isWatching = true
        await discardInterrupted()
        while !Task.isCancelled {
            await refreshSafety()
            if screen == .waiting, let camera = await Self.findCamera() { move(from: camera) }
            try? await Task.sleep(for: .seconds(1.5))
        }
    }

    public func chooseFolder() {
        guard !isMoving else { return }
        keepOpen()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = folder
        panel.prompt = "Choose Folder"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        UserDefaults.standard.set(url.path, forKey: Self.folderKey)
        folder = url
        if screen == .needsFolder { screen = .waiting }
    }

    public func stop() { stopFlag.isOn = true }

    public func tryAgain() { screen = folder == nil ? .needsFolder : .waiting }

    public func showInFinder() {
        guard case .finished(let result) = screen else { return }
        if result.moved.isEmpty, let folder {
            NSWorkspace.shared.open(folder)
        } else {
            NSWorkspace.shared.activateFileViewerSelecting(result.moved)
        }
    }

    public func keepOpen() {
        closing?.cancel()
        closing = nil
        secondsUntilClose = nil
    }

    public var successNotice: SuccessNotice? {
        guard case .finished(let result) = screen, result.leftOnCamera.isEmpty else { return nil }
        return SuccessNotice(title: result.headline, body: result.unplugAdvice(camera: cameraName))
    }

    public func showSafetyCopies() { NSWorkspace.shared.open(vault.root) }

    private nonisolated static func findCamera() async -> Camera? { CameraFinder.find() }

    private func discardInterrupted() async {
        let vault = vault
        await Task.detached { try? vault.discardInterrupted() }.value
    }

    private func refreshSafety() async {
        guard !isMoving else { return }
        let (vault, uploads, waits) = (vault, uploads, keepsSafetyCopies)
        let status = await Task.detached { try? vault.release(using: uploads, waitsForUpload: waits) }.value
        if let status, status != safety { safety = status }
    }

    private func move(from camera: Camera) {
        guard let folder else { return }
        cameraName = camera.name
        cameraModel = camera.model
        stopFlag.isOn = false
        startedAt = Date()
        timeLeft = nil
        screen = .moving(MoveProgress(stage: .copy, fileCount: 0, fraction: 0))
        let (vault, keepFlag, safetyFlag, stopFlag) = (vault, keepFlag, safetyFlag, stopFlag)
        Task.detached(priority: .userInitiated) { [weak self] in
            let activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleSystemSleepDisabled],
                reason: "Moving files from the camera"
            )
            defer { ProcessInfo.processInfo.endActivity(activity) }
            let throttle = Throttle()
            let engine = MoveEngine(camera: camera, destination: folder, vault: vault)
            let outcome = Result {
                try engine.run(
                    keepOriginals: { keepFlag.isOn },
                    keepSafetyCopies: { safetyFlag.isOn },
                    isStopped: { stopFlag.isOn }
                ) { progress in
                    guard throttle.allows(progress) else { return }
                    Task { @MainActor in self?.show(progress) }
                }
            }
            await self?.finish(outcome)
        }
    }

    private func show(_ progress: MoveProgress) {
        guard isMoving else { return }
        screen = .moving(progress)
        let elapsed = Date().timeIntervalSince(startedAt)
        guard progress.stage < .remove else { return timeLeft = nil }
        guard elapsed > 4, progress.fraction > 0.02 else { return }
        timeLeft = Self.describe(seconds: elapsed * (1 - progress.fraction) / progress.fraction)
    }

    func finish(_ outcome: Result<MoveResult, any Error>) {
        timeLeft = nil
        switch outcome {
        case .success(let result): screen = .finished(result)
        case .failure(let error): screen = .failed(Self.problem(for: error))
        }
        closeIfWanted()
        onMoveEnded?()
    }

    private var canClose: Bool {
        guard case .finished(let result) = screen else { return false }
        return closesWhenDone && result.isComplete && safety.missing == 0
    }

    private func closeIfWanted() {
        guard canClose else { return }
        secondsUntilClose = 5
        let tick = closeTick
        closing = Task { [weak self] in
            while !Task.isCancelled, let left = self?.secondsUntilClose, left > 0 {
                try? await Task.sleep(for: tick)
                if !Task.isCancelled { self?.secondsUntilClose = left - 1 }
            }
            guard !Task.isCancelled, let self else { return }
            keepOpen()
            if canClose { onClose?() }
        }
    }

    static func describe(seconds: Double) -> String {
        if seconds < 50 { return "Less than a minute left" }
        let minutes = Int((seconds / 60).rounded(.up))
        return minutes == 1 ? "About 1 minute left" : "About \(minutes) minutes left"
    }

    static func problem(for error: any Error) -> Problem {
        switch error as? MoveFailure {
        case .stopped:
            Problem(headline: "Stopped", detail: "All files are still on the camera.")
        case .cameraDisconnected:
            Problem(headline: "The camera was disconnected", detail: "Your files are still on it. Connect it again.")
        case .cameraBusy:
            Problem(headline: "Another app is using the camera", detail: "Close apps that show its files. Nothing was removed.")
        case .folderMissing:
            Problem(headline: "The folder is missing", detail: "Choose another one in the File menu, or open Google Drive.")
        case .notEnoughSpace(let bytes):
            Problem(
                headline: "Not enough space on this Mac",
                detail: "Free up \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)). Nothing was removed."
            )
        case nil:
            Problem(headline: "The move did not finish", detail: "Files that were not copied safely are still on the camera.")
        }
    }
}

private final class Throttle: @unchecked Sendable {
    private var last = Date.distantPast
    private var stage: MoveStage?

    func allows(_ progress: MoveProgress) -> Bool {
        let now = Date()
        guard progress.stage != stage || now.timeIntervalSince(last) > 0.1 else { return false }
        last = now
        stage = progress.stage
        return true
    }
}

public enum CloudName {
    static func holds(_ folder: URL?) -> Bool {
        guard let folder else { return false }
        let isSynced = !Set(folder.pathComponents).isDisjoint(with: ["CloudStorage", "Mobile Documents"])
        return isSynced || FileProviderUploads().state(of: folder) != .notCloud
    }

    public static func of(_ folder: URL?) -> String {
        guard let folder else { return "The cloud" }
        let parts = folder.pathComponents
        if parts.contains("Mobile Documents") { return "iCloud Drive" }
        guard let index = parts.firstIndex(of: "CloudStorage"), index + 1 < parts.count else { return "The cloud" }
        let provider = parts[index + 1].split(separator: "-").first.map(String.init) ?? ""
        return provider == "GoogleDrive" ? "Google Drive" : provider
    }
}
