import AppKit
import MoverUI
import SwiftUI

@main
struct PocketMoverApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = MoverModel()

    var body: some Scene {
        Window("Pocket Mover", id: "main") {
            MoverView(model: model)
                .task {
                    delegate.model = model
                    model.onMoveEnded = { delegate.moveEnded() }
                    model.onClose = { NSApp.terminate(nil) }
                    await model.watch()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Choose Folder…") { model.chooseFolder() }
                    .keyboardShortcut("o")
                    .disabled(model.isMoving)
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: MoverModel?
    private var quitsAfterMove = false
    private let notifier = SuccessNotifier()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        notifier.prepare()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, model.isMoving else { return .terminateNow }
        quitsAfterMove = true
        model.stop()
        return .terminateLater
    }

    func moveEnded() {
        if let notice = model?.successNotice { notifier.send(notice) }
        if quitsAfterMove { return NSApp.reply(toApplicationShouldTerminate: true) }
        NSSound(named: "Glass")?.play()
        NSApp.requestUserAttention(.informationalRequest)
    }
}
