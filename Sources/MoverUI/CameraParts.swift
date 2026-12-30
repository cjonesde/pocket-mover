import SwiftUI

struct Tone: ShapeStyle {
    let light: Double
    let dark: Double

    func resolve(in environment: EnvironmentValues) -> Color {
        Color(white: environment.colorScheme == .dark ? dark : light)
    }
}

extension ShapeStyle where Self == Tone {
    static var shell: Tone { Tone(light: 0.17, dark: 0.34) }
    static var joint: Tone { Tone(light: 0.29, dark: 0.44) }
    static var glass: Tone { Tone(light: 0.07, dark: 0.10) }
    static var marking: Tone { Tone(light: 0.62, dark: 0.74) }
}

extension Color {
    static let recordRed = Color(red: 0.86, green: 0.20, blue: 0.22)
    static let recordOrange = Color(red: 0.93, green: 0.58, blue: 0.22)
    static let lensGold = Color(red: 0.72, green: 0.58, blue: 0.40)
}

extension View {
    func centred(x: CGFloat = CameraIllustration.size.width / 2, y: CGFloat) -> some View {
        position(x: x, y: y)
    }
}

struct Slab: View {
    let width: CGFloat
    let height: CGFloat
    let corner: CGFloat
    var tone: Tone = .shell

    var body: some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous).fill(tone).frame(width: width, height: height)
    }
}

struct Lens: View {
    let diameter: CGFloat
    var accent: Color?
    var isRidged = false

    var body: some View {
        Circle().fill(.glass)
            .overlay(Circle().strokeBorder(.joint, lineWidth: diameter / 12))
            .overlay {
                if isRidged {
                    Circle().inset(by: 1.5).stroke(.marking, style: StrokeStyle(lineWidth: 3, dash: [4, 2]))
                }
            }
            .overlay {
                if let accent {
                    Circle().inset(by: diameter / 7).stroke(accent, lineWidth: 1.5)
                }
            }
            .overlay(Circle().fill(.shell).frame(width: diameter * 0.46, height: diameter * 0.46))
            .overlay(Circle().fill(.glass).frame(width: diameter * 0.26, height: diameter * 0.26))
            .frame(width: diameter, height: diameter)
    }
}

struct RoundButton: View {
    let diameter: CGFloat
    var ring: Color?
    var dot: Color?

    var body: some View {
        Circle().fill(.joint)
            .overlay {
                if let ring { Circle().strokeBorder(ring, lineWidth: 2).padding(diameter * 0.2) }
            }
            .overlay {
                if let dot { Circle().fill(dot).padding(diameter * 0.36) }
            }
            .frame(width: diameter, height: diameter)
    }
}

struct LiveScreen: View {
    let width: CGFloat
    let height: CGFloat
    let corner: CGFloat
    let display: CameraIllustration.Display
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(.glass)
            .frame(width: width, height: height)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(fill)
                    .frame(height: height * level)
                    .animation(reducesMotion ? nil : .smooth(duration: 0.35), value: level)
            }
            .overlay { readout }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }

    private var textSize: CGFloat { min(width * 19 / 60, height * 0.42) }

    @ViewBuilder private var readout: some View {
        switch display {
        case .off:
            EmptyView()
        case .progress(let fraction):
            Text("\(Int(fraction * 100))%")
                .font(.system(size: textSize, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
        case .done:
            symbol("checkmark")
        case .problem:
            symbol("exclamationmark")
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: textSize * 28 / 19, weight: .bold)).foregroundStyle(.white)
    }

    private var level: Double {
        switch display {
        case .off: 0
        case .progress(let fraction): min(max(fraction, 0), 1)
        case .done, .problem: 1
        }
    }

    private var fill: Color {
        switch display {
        case .off, .progress: .accentColor
        case .done: Color(red: 0.13, green: 0.55, blue: 0.33)
        case .problem: Color(red: 0.80, green: 0.38, blue: 0.05)
        }
    }
}
