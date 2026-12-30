import MoverCore
import SwiftUI

public struct CameraIllustration: View {
    public enum Display: Equatable {
        case off
        case progress(Double)
        case done
        case problem
    }

    static let size = CGSize(width: 150, height: 330)

    let model: CameraModel?
    let display: Display
    let isConnected: Bool
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    public init(model: CameraModel?, display: Display, isConnected: Bool) {
        self.model = model
        self.display = display
        self.isConnected = isConnected
    }

    public var body: some View {
        ZStack(alignment: .top) {
            ZStack(alignment: .top) {
                Cable(socket: socket, isConnected: isConnected)
                camera
            }
            .id(model)
            .transition(.opacity)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .animation(reducesMotion ? nil : .smooth(duration: 0.3), value: model)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var camera: some View {
        if let model {
            switch model.family {
            case .pocket: PocketIllustration(model: model, display: display)
            case .action where model.generation == 2: StackedActionIllustration(display: display)
            case .action: ActionIllustration(model: model, display: display)
            case .nano: NanoIllustration(display: display)
            case .panorama: PanoramaIllustration(hasRedButton: model.generation == 2, display: display)
            }
        } else {
            PlainCameraIllustration(display: display)
        }
    }

    private var socket: CGFloat {
        switch model?.family {
        case .pocket: PocketIllustration.bottom
        case .action where model?.generation == 2: StackedActionIllustration.bottom
        case .action: ActionIllustration.bottom
        case .nano: NanoIllustration.bottom
        case .panorama: PanoramaIllustration.bottom
        case nil: PlainCameraIllustration.bottom
        }
    }

    private var accessibilityText: String {
        let name = model?.name ?? "Camera"
        return switch display {
        case .off: isConnected ? "\(name) connected" : "Camera not connected"
        case .progress(let fraction): "\(name), \(Int(fraction * 100)) percent done"
        case .done: "\(name), done"
        case .problem: "\(name), needs attention"
        }
    }
}

struct Cable: View {
    let socket: CGFloat
    let isConnected: Bool
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2).fill(.joint).frame(width: 14, height: 9)
            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(.shell).frame(width: 22, height: 20)
            Rectangle().fill(.shell).frame(width: 7, height: CameraIllustration.size.height - socket + 20)
        }
        .offset(y: isConnected ? socket - 7 : socket + 16)
        .animation(reducesMotion ? nil : .snappy(duration: 0.45), value: isConnected)
        .frame(height: CameraIllustration.size.height, alignment: .top)
    }
}
