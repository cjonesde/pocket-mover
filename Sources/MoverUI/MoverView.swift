import MoverCore
import SwiftUI

public struct MoverView: View {
    @Bindable var model: MoverModel

    public init(model: MoverModel) {
        self.model = model
    }

    public var body: some View {
        HStack(spacing: 0) {
            CameraIllustration(model: pictured, display: display, isConnected: isConnected)
                .frame(width: 210, height: 380, alignment: .bottom)
                .clipped()
            VStack(alignment: .leading, spacing: 0) {
                Text(headline)
                    .font(.title.weight(.semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(2, reservesSpace: true)
                    .padding(.top, 6)
                steps.padding(.top, 20)
                Spacer(minLength: 16)
                footer
            }
            .padding(.top, 52)
            .padding(.trailing, 32)
            .padding(.bottom, 28)
        }
        .frame(width: 580, height: 380)
        .ignoresSafeArea()
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(MoveStage.allCases, id: \.self) { stage in
                HStack(spacing: 10) {
                    StepMark(state: state(of: stage)).frame(width: 18, height: 18)
                    Text(title(of: stage))
                        .foregroundStyle(state(of: stage) == .upcoming || state(of: stage) == .skipped ? .secondary : .primary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title(of: stage))
                .accessibilityValue(state(of: stage).spoken)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsKeepToggle {
                Toggle("Keep originals on the camera", isOn: $model.keepsOriginals)
                if model.usesCloud {
                    Toggle("Keep safety copies until uploaded", isOn: $model.keepsSafetyCopies)
                        .help("This Mac keeps a copy of each file until \(CloudName.of(model.folder)) has uploaded it.")
                }
            }
            HStack(alignment: .bottom) {
                if showsCloseToggle {
                    Toggle("Close when done", isOn: $model.closesWhenDone)
                } else if let seconds = model.secondsUntilClose {
                    HStack(spacing: 10) {
                        Button("Keep Open") { model.keepOpen() }.keyboardShortcut(.cancelAction)
                        Text("Closes in \(seconds) s").foregroundStyle(.secondary).monospacedDigit()
                    }
                } else if model.safety.missing > 0 {
                    Button("Show Safety Copies") { model.showSafetyCopies() }
                }
                Spacer()
                action
            }
            .frame(height: 16, alignment: .bottom)
        }
        .frame(height: 72, alignment: .bottom)
    }

    @ViewBuilder private var action: some View {
        switch model.screen {
        case .needsFolder:
            Button("Choose Folder…") { model.chooseFolder() }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        case .waiting:
            Button("Change Folder…") { model.chooseFolder() }
        case .moving:
            Button("Stop") { model.stop() }.disabled(!model.canStop).keyboardShortcut(.cancelAction)
        case .finished(let result) where result.leftOnCamera.isEmpty:
            Button("Show in Finder") { model.showInFinder() }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        case .finished, .failed:
            Button("Try Again") { model.tryAgain() }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        }
    }

    private var showsKeepToggle: Bool {
        switch model.screen {
        case .waiting: model.safety.missing == 0
        case .moving: model.canStop
        default: false
        }
    }

    private var showsCloseToggle: Bool {
        switch model.screen {
        case .waiting: model.safety.missing == 0
        case .moving: true
        default: false
        }
    }

    private var pictured: CameraModel? {
        switch model.screen {
        case .needsFolder, .waiting: model.cameraModel ?? CameraModel(.pocket, 4, variant: "P")
        case .moving, .finished, .failed: model.cameraModel
        }
    }

    private var isConnected: Bool {
        switch model.screen {
        case .needsFolder, .waiting: false
        case .moving: true
        case .finished(let result): !result.ejected
        case .failed: true
        }
    }

    private var display: CameraIllustration.Display {
        switch model.screen {
        case .needsFolder, .waiting: .off
        case .moving(let progress): .progress(progress.fraction)
        case .finished(let result): result.leftOnCamera.isEmpty ? .done : .problem
        case .failed: .problem
        }
    }

    private var headline: String {
        switch model.screen {
        case .needsFolder: "Choose where your files go"
        case .waiting: "Connect your camera"
        case .moving(let progress):
            progress.fileCount == 0
                ? "Reading the \(model.cameraName)"
                : "\(model.keepsOriginals ? "Copying" : "Moving") \(files(progress.fileCount))"
        case .finished(let result):
            result.headline
        case .failed(let problem): problem.headline
        }
    }

    private var detail: String {
        switch model.screen {
        case .needsFolder: "You only do this once."
        case .waiting: model.safety.missing > 0 ? missingText : "Files go to \(folderName)."
        case .moving: model.timeLeft ?? "To \(folderName)"
        case .finished(let result): finishedDetail(result)
        case .failed(let problem): problem.detail
        }
    }

    private func finishedDetail(_ result: MoveResult) -> String {
        guard result.leftOnCamera.isEmpty else {
            let left = result.leftOnCamera.count == 1 ? "It is still on the camera." : "They are still on the camera."
            return result.moved.isEmpty ? left : "\(left) \(files(result.moved.count)) moved."
        }
        let unplug = result.unplugAdvice(camera: "camera")
        if model.safety.missing > 0 { return "\(unplug) \(missingText)" }
        guard model.safety.waiting > 0 else { return unplug }
        let cloud = CloudName.of(model.folder)
        return "\(unplug) \(cloud) still has \(files(model.safety.waiting)) to upload. This Mac keeps safety copies until then."
    }

    private var missingText: String {
        "\(files(model.safety.missing)) disappeared before \(CloudName.of(model.folder)) had uploaded \(model.safety.missing == 1 ? "it" : "them")."
    }

    private var folderName: String { model.folder?.lastPathComponent ?? "" }

    private func title(of stage: MoveStage) -> String {
        switch stage {
        case .copy: "Copy"
        case .check: "Compare with the camera"
        case .remove: "Remove from the camera"
        case .eject: "Eject"
        }
    }

    private func state(of stage: MoveStage) -> StepMark.State {
        let skipsRemoval = stage == .remove && model.keepsOriginals
        switch model.screen {
        case .needsFolder, .waiting, .failed:
            return skipsRemoval ? .skipped : .upcoming
        case .moving(let progress):
            if skipsRemoval { return .skipped }
            if stage == progress.stage { return .current }
            return stage < progress.stage ? .done : .upcoming
        case .finished(let result):
            if result.moved.isEmpty, result.leftOnCamera.isEmpty { return stage == .eject && result.ejected ? .done : .skipped }
            if stage == .remove, result.originalsKept { return .skipped }
            if stage == .eject { return result.ejected ? .done : .upcoming }
            return stage == .check && !result.leftOnCamera.isEmpty ? .problem : .done
        }
    }
}

struct StepMark: View {
    enum State: Equatable {
        case upcoming, current, done, skipped, problem

        var spoken: String {
            switch self {
            case .upcoming: "Not started"
            case .current: "In progress"
            case .done: "Done"
            case .skipped: "Skipped"
            case .problem: "Not finished"
            }
        }
    }

    let state: State

    var body: some View {
        switch state {
        case .upcoming: Image(systemName: "circle").foregroundStyle(.tertiary)
        case .current: ProgressView().controlSize(.small)
        case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .skipped: Image(systemName: "minus.circle").foregroundStyle(.tertiary)
        case .problem: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
        }
    }
}
