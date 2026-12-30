import MoverCore
import SwiftUI

struct ActionIllustration: View {
    static let bottom: CGFloat = 182

    let model: CameraModel
    let display: CameraIllustration.Display

    private var hasLargeLens: Bool { model.generation >= 6 }

    var body: some View {
        ZStack {
            Slab(width: 30, height: 10, corner: 4, tone: .joint).centred(x: 38, y: 82)
            Slab(width: 150, height: 102, corner: 15).centred(y: 131)
            Slab(width: 62, height: 70, corner: 8, tone: .glass).centred(x: 43, y: 126)
            LiveScreen(width: 54, height: 60, corner: 4, display: display).centred(x: 43, y: 125)
            Lens(diameter: hasLargeLens ? 74 : 66, accent: accent, isRidged: model.generation == 1)
                .centred(x: hasLargeLens ? 112 : 113, y: hasLargeLens ? 117 : 113)
            badge
        }
    }

    private var accent: Color? {
        switch model.generation {
        case 4: .lensGold
        case 5: .recordRed
        default: nil
        }
    }

    @ViewBuilder private var badge: some View {
        if hasLargeLens {
            number(size: 15).centred(x: 134, y: 168)
        } else if model.generation == 1 {
            HStack(spacing: 3) {
                ForEach(0..<11, id: \.self) { _ in Slab(width: 2, height: 9, corner: 0, tone: .glass) }
            }
            .centred(x: 113, y: 165)
        } else {
            Slab(width: 58, height: 17, corner: 4, tone: .glass)
                .overlay { number(size: 12) }
                .centred(x: 113, y: 164)
        }
    }

    private func number(size: CGFloat) -> some View {
        Text([String(model.generation), model.variant].compactMap { $0 }.joined(separator: " "))
            .font(.system(size: size, weight: .bold, design: .rounded))
            .foregroundStyle(.marking)
    }
}

struct StackedActionIllustration: View {
    static let bottom: CGFloat = 224

    let display: CameraIllustration.Display

    var body: some View {
        ZStack {
            Slab(width: 88, height: 86, corner: 14).centred(y: 91)
            Lens(diameter: 72).centred(y: 91)
            Slab(width: 88, height: 88, corner: 14).centred(y: 180)
            LiveScreen(width: 78, height: 78, corner: 9, display: display).centred(y: 180)
        }
    }
}

struct NanoIllustration: View {
    static let bottom: CGFloat = 213

    let display: CameraIllustration.Display

    var body: some View {
        ZStack {
            Slab(width: 142, height: 72, corner: 17).centred(y: 83)
            Slab(width: 5, height: 11, corner: 2.5, tone: .marking).centred(x: 17, y: 83)
            Lens(diameter: 70).centred(x: 110, y: 81)
            Slab(width: 142, height: 92, corner: 17, tone: .joint).centred(y: 167)
            Slab(width: 134, height: 84, corner: 13, tone: .glass).centred(y: 167)
            LiveScreen(width: 112, height: 64, corner: 4, display: display).centred(y: 167)
        }
    }
}

struct PanoramaIllustration: View {
    static let bottom: CGFloat = 220

    let hasRedButton: Bool
    let display: CameraIllustration.Display

    var body: some View {
        ZStack {
            Slab(width: 130, height: 176, corner: 19).centred(y: 132)
            Lens(diameter: 76).centred(y: 86)
            Slab(width: 120, height: 86, corner: 10, tone: .glass).centred(y: 172)
            LiveScreen(width: 108, height: 58, corner: 4, display: display).centred(y: 163)
            Circle()
                .strokeBorder(hasRedButton ? AnyShapeStyle(Color.recordRed) : AnyShapeStyle(.marking), lineWidth: 1.5)
                .frame(width: 11, height: 11)
                .centred(x: 50, y: 204)
            Rectangle()
                .strokeBorder(.marking, lineWidth: 1.5)
                .frame(width: 10, height: 10)
                .centred(x: 100, y: 204)
        }
    }
}

struct PlainCameraIllustration: View {
    static let bottom: CGFloat = 184

    let display: CameraIllustration.Display

    var body: some View {
        ZStack {
            Slab(width: 46, height: 24, corner: 8).centred(y: 86)
            Slab(width: 146, height: 98, corner: 15).centred(y: 135)
            LiveScreen(width: 94, height: 70, corner: 6, display: display).centred(x: 62, y: 135)
            RoundButton(diameter: 20).centred(x: 128, y: 122)
            RoundButton(diameter: 11).centred(x: 128, y: 150)
        }
    }
}
