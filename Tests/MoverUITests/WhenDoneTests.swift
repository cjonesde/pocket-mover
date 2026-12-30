import Foundation
import MoverCore
import Testing
@testable import MoverUI

@MainActor
@Suite struct WhenDoneTests {
    private let clip = URL(fileURLWithPath: "/tmp/A.MP4")

    private func result(moved: Int = 1, left: [String] = [], kept: Bool = false, ejected: Bool = true) -> MoveResult {
        MoveResult(moved: Array(repeating: clip, count: moved), leftOnCamera: left, originalsKept: kept, ejected: ejected)
    }

    private func model(closes: Bool = true, missing: Int = 0) -> MoverModel {
        let model = MoverModel(
            example: .waiting,
            folder: clip.deletingLastPathComponent(),
            safety: VaultStatus(missing: missing),
            closesWhenDone: closes
        )
        model.closeTick = .milliseconds(1)
        return model
    }

    @Test func closesAfterACompleteMove() async {
        let model = model()
        await withCheckedContinuation { closed in
            model.onClose = { closed.resume() }
            model.finish(.success(result()))
            #expect(model.secondsUntilClose == 5)
        }
    }

    @Test func staysOpenWhenTheOptionIsOff() {
        let model = model(closes: false)
        model.finish(.success(result()))
        #expect(model.secondsUntilClose == nil)
    }

    @Test func staysOpenWhenFilesAreStillOnTheCamera() {
        let model = model()
        model.finish(.success(result(left: ["B.MP4"])))
        #expect(model.secondsUntilClose == nil)
    }

    @Test func staysOpenWhenTheCameraWasNotEjected() {
        let model = model()
        model.finish(.success(result(ejected: false)))
        #expect(model.secondsUntilClose == nil)
    }

    @Test func staysOpenAfterAFailure() {
        let model = model()
        model.finish(.failure(MoveFailure.cameraDisconnected))
        #expect(model.secondsUntilClose == nil)
    }

    @Test func staysOpenWhenTheCloudLostAFile() {
        let model = model(missing: 1)
        model.finish(.success(result()))
        #expect(model.secondsUntilClose == nil)
    }

    @Test func keepOpenStopsTheCountdown() async throws {
        let model = model()
        var closed = false
        model.onClose = { closed = true }
        model.finish(.success(result()))
        model.keepOpen()
        try await Task.sleep(for: .milliseconds(80))
        #expect(model.secondsUntilClose == nil)
        #expect(!closed)
    }

    @Test func announcesMovedFiles() {
        let model = model()
        model.finish(.success(result(moved: 3)))
        #expect(model.successNotice == SuccessNotice(title: "3 files moved", body: "You can unplug the camera."))
    }

    @Test func announcesCopiesAndACameraThatIsStillMounted() {
        let model = model()
        model.finish(.success(result(kept: true, ejected: false)))
        #expect(model.successNotice == SuccessNotice(
            title: "1 file copied",
            body: "Eject the camera in Finder before you unplug it."
        ))
    }

    @Test func announcesNothingWhenFilesAreLeftOrTheMoveFailed() {
        let model = model()
        model.finish(.success(result(left: ["B.MP4"])))
        #expect(model.successNotice == nil)
        model.finish(.failure(MoveFailure.stopped))
        #expect(model.successNotice == nil)
    }
}
