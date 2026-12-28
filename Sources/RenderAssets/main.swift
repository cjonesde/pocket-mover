import AppKit
import MoverCore
import MoverUI
import SwiftUI

@MainActor
func savePNG(_ image: NSBitmapImageRep, to url: URL) throws {
    guard let data = image.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try data.write(to: url)
}

@MainActor
func renderIcon(to folder: URL) throws {
    let renderer = ImageRenderer(content: IconArt())
    renderer.scale = 1
    guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
    try savePNG(NSBitmapImageRep(cgImage: image), to: folder.appendingPathComponent("icon.png"))
}

@MainActor
func renderScreen(_ name: String, _ model: MoverModel, dark: Bool, to folder: URL) throws {
    let view = NSHostingView(rootView: MoverView(model: model).background(Color(nsColor: .windowBackgroundColor)))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 380), styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
    guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw CocoaError(.fileWriteUnknown) }
    view.cacheDisplay(in: view.bounds, to: image)
    try savePNG(image, to: folder.appendingPathComponent("\(name).png"))
}

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
NSApplication.shared.setActivationPolicy(.prohibited)

let inbox = URL(fileURLWithPath: "/Users/me/Library/CloudStorage/GoogleDrive-me/My Drive/inbox")
let moved = (1...60).map { inbox.appendingPathComponent("\($0).MP4") }
func result(moved: [URL], left: [String] = [], kept: Bool = false, ejected: Bool = true) -> MoverModel.Screen {
    .finished(MoveResult(moved: moved, leftOnCamera: left, originalsKept: kept, ejected: ejected))
}

let screens: [(String, MoverModel)] = [
    ("folder", MoverModel(example: .needsFolder, folder: nil)),
    ("waiting", MoverModel(example: .waiting, folder: inbox)),
    ("moving", MoverModel(example: .moving(MoveProgress(stage: .check, fileCount: 60, fraction: 0.62)), folder: inbox, timeLeft: "Less than a minute left")),
    ("moved", MoverModel(example: result(moved: moved), folder: inbox)),
    ("uploading", MoverModel(example: result(moved: moved), folder: inbox, safety: VaultStatus(waiting: 48))),
    ("kept", MoverModel(example: result(moved: moved, kept: true), folder: inbox, keepsOriginals: true)),
    ("left", MoverModel(example: result(moved: moved, left: ["A", "B", "C"], ejected: false), folder: inbox)),
    ("missing", MoverModel(example: .waiting, folder: inbox, safety: VaultStatus(missing: 2))),
    ("space", MoverModel(example: .failed(Problem(headline: "Not enough space on this Mac", detail: "Free up 12.4 GB. Nothing was removed.")), folder: inbox)),
]

try renderIcon(to: output)
for (name, model) in screens {
    try renderScreen(name, model, dark: false, to: output)
    try renderScreen("\(name)-dark", model, dark: true, to: output)
}
