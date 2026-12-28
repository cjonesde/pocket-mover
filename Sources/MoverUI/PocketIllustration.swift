import SwiftUI

public struct PocketIllustration: View {
    public enum Display: Equatable {
        case off
        case progress(Double)
        case done
        case problem
    }

    let display: Display
    let isConnected: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    public init(display: Display, isConnected: Bool) {
        self.display = display
        self.isConnected = isConnected
    }

    private var shell: Color { scheme == .dark ? Color(white: 0.34) : Color(white: 0.17) }
    private var joint: Color { scheme == .dark ? Color(white: 0.44) : Color(white: 0.29) }
    private var glass: Color { scheme == .dark ? Color(white: 0.10) : Color(white: 0.07) }

    public var body: some View {
        ZStack(alignment: .top) {
            cable
            head.offset(x: -7, y: 0)
            arm
            handle.offset(y: 78)
        }
        .frame(width: 150, height: 330, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var head: some View {
        RoundedRectangle(cornerRadius: 17, style: .continuous)
            .fill(shell)
            .frame(width: 70, height: 50)
            .overlay(alignment: .leading) {
                Circle().fill(glass).frame(width: 36, height: 36)
                    .overlay(Circle().strokeBorder(joint, lineWidth: 3))
                    .padding(.leading, 7)
            }
            .overlay(alignment: .trailing) {
                Circle().fill(glass).frame(width: 15, height: 15)
                    .overlay(Circle().strokeBorder(joint, lineWidth: 2))
                    .padding(.trailing, 6)
            }
    }

    private var arm: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(joint).frame(width: 11, height: 52).offset(x: 27, y: 16)
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(joint).frame(width: 39, height: 11).offset(x: -1, y: 57)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(joint).frame(width: 26, height: 14).offset(x: -13, y: 66)
        }
        .frame(width: 0, height: 0, alignment: .topLeading)
    }

    private var handle: some View {
        RoundedRectangle(cornerRadius: 19, style: .continuous)
            .fill(shell)
            .frame(width: 80, height: 212)
            .overlay(alignment: .top) { screen.padding(.top, 10) }
            .overlay(alignment: .bottom) {
                VStack(spacing: 11) {
                    Circle().fill(joint).frame(width: 22, height: 22)
                    Capsule().fill(joint).frame(width: 22, height: 8)
                }
                .padding(.bottom, 26)
            }
    }

    private var screen: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(glass)
            .frame(width: 60, height: 106)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(fill)
                    .frame(height: 106 * level)
                    .animation(reducesMotion ? nil : .smooth(duration: 0.35), value: level)
            }
            .overlay { readout }
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    @ViewBuilder private var readout: some View {
        switch display {
        case .off:
            EmptyView()
        case .progress(let fraction):
            Text("\(Int(fraction * 100))%")
                .font(.system(size: 19, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
        case .done:
            Image(systemName: "checkmark").font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
        case .problem:
            Image(systemName: "exclamationmark").font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
        }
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

    private var cable: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2).fill(joint).frame(width: 14, height: 9)
            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(shell).frame(width: 22, height: 20)
            Rectangle().fill(shell).frame(width: 7, height: 60)
        }
        .offset(y: isConnected ? 283 : 306)
        .animation(reducesMotion ? nil : .snappy(duration: 0.45), value: isConnected)
    }

    private var accessibilityText: String {
        switch display {
        case .off: isConnected ? "Camera connected" : "Camera not connected"
        case .progress(let fraction): "\(Int(fraction * 100)) percent done"
        case .done: "Done"
        case .problem: "Needs attention"
        }
    }
}
