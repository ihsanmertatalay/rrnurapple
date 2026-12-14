import SwiftUI

private let minimumCustomMinutes = 5
private let maximumCustomMinutes = 23 * 60 + 55

/// Uyku zamanlayıcısı: hazır süreler, özel süre seçimi ve çalışan zamanlayıcı.
struct TimerView: View {
    @Binding var customOpen: Bool

    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var store: RadioStore
    @EnvironmentObject private var sleepTimer: SleepTimer
    @State private var customMinutes = 60

    var body: some View {
        VStack(spacing: 0) {
            if let endAt = sleepTimer.endAt, !customOpen {
                ActiveTimer(endAt: endAt)
            } else if customOpen {
                CustomTimer(minutes: $customMinutes) {
                    environment.startSleepTimer(minutes: customMinutes)
                    customOpen = false
                }
            } else {
                presets
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var presets: some View {
        VStack(spacing: 0) {
            InfoText(text: Strings.timerIntro)
                .padding(.bottom, rem(1))
            VStack(spacing: rem(0.75)) {
                HStack(spacing: rem(0.75)) {
                    TimerOption(value: "15", unit: Strings.timerMinutes, identifier: "timer15") {
                        environment.startSleepTimer(minutes: 15)
                    }
                    TimerOption(value: "30", unit: Strings.timerMinutes, identifier: "timer30") {
                        environment.startSleepTimer(minutes: 30)
                    }
                }
                HStack(spacing: rem(0.75)) {
                    TimerOption(value: "2", unit: Strings.timerHours, identifier: "timer120") {
                        environment.startSleepTimer(minutes: 120)
                    }
                    TimerOption(value: "⋯", unit: Strings.timerOther, identifier: "timerOther", highlight: true) {
                        customOpen = true
                    }
                }
            }
            if !store.radioState.isPlaying {
                InfoText(text: Strings.timerBroadcastOff, opacity: 0.6)
                    .padding(.top, rem(1))
                    .accessibilityIdentifier("timerBroadcastOff")
            }
        }
    }
}

// MARK: - Çalışan zamanlayıcı

private struct ActiveTimer: View {
    let endAt: Date

    @EnvironmentObject private var sleepTimer: SleepTimer
    @EnvironmentObject private var ticker: SecondTicker

    var body: some View {
        let remaining = ListenerMath.sleepRemaining(endAtMs: endAt.timeIntervalSince1970 * 1000, nowMs: ticker.nowMs)
        VStack(spacing: 0) {
            // Halka + parıltı (box-shadow: 0 0 30px rgba(245,230,163,.15))
            VStack(spacing: 0) {
                Text(Formatting.sleepTime(remaining))
                    .font(.rem(2.2, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(Palette.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(Formatting.uppercased(Strings.timerLeft))
                    .font(.rem(0.8))
                    .kerning(rem(0.8) * 0.1)
                    .foregroundColor(Color.white.opacity(0.6))
            }
            .padding(.horizontal, 12)
            .frame(width: 170, height: 170)
            .background(
                Circle()
                    .fill(Color.black.opacity(0.12))
                    .shadow(color: Palette.gold.opacity(0.15), radius: 15)
            )
            .overlay(Circle().strokeBorder(Palette.gold.opacity(0.6), lineWidth: 3))
            .padding(.top, rem(0.5))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("timerRemaining")

            ClosingTime(date: endAt)

            HStack(spacing: rem(0.75)) {
                TimerButton(
                    title: Strings.timerExtend,
                    background: Color.white.opacity(0.1),
                    foreground: .white,
                    border: Color.white.opacity(0.15),
                    identifier: "timerExtend"
                ) {
                    sleepTimer.extend(minutes: 15)
                }
                TimerButton(
                    title: Strings.timerCancel,
                    background: Color.black.opacity(0.3),
                    foreground: Palette.dangerText,
                    border: Palette.dangerText.opacity(0.3),
                    identifier: "timerCancel"
                ) {
                    sleepTimer.cancel()
                }
            }
        }
    }
}

// MARK: - Özel süre

private struct CustomTimer: View {
    @Binding var minutes: Int
    let onStart: () -> Void

    @EnvironmentObject private var ticker: SecondTicker
    @Environment(\.viewport) private var vp

    var body: some View {
        let narrow = vp.width <= 380
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: rem(0.75)) {
                PickerColumn(
                    value: minutes / 60,
                    unit: Strings.timerHours,
                    upLabel: Strings.timerHoursUp,
                    downLabel: Strings.timerHoursDown,
                    narrow: narrow,
                    onUp: { change(by: 60) },
                    onDown: { change(by: -60) }
                )
                Text(":")
                    .font(.rem(2.5, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.5))
                    .offset(y: -rem(0.8))
                    .accessibilityHidden(true)
                PickerColumn(
                    value: minutes % 60,
                    unit: Strings.timerMinutes,
                    upLabel: Strings.timerMinutesUp,
                    downLabel: Strings.timerMinutesDown,
                    narrow: narrow,
                    onUp: { change(by: 5) },
                    onDown: { change(by: -5) }
                )
            }
            .padding(.top, rem(0.5))
            .padding(.bottom, rem(1.25))

            CenteredFlowLayout(horizontalSpacing: rem(0.5), verticalSpacing: rem(0.5)) {
                ForEach([45, 60, 90, 180], id: \.self) { preset in
                    Chip(title: Formatting.presetLabel(minutes: preset), active: minutes == preset) {
                        minutes = preset
                    }
                }
            }
            .frame(maxWidth: .infinity)

            ClosingTime(date: ticker.now.addingTimeInterval(TimeInterval(minutes) * 60))

            TimerButton(
                title: Strings.timerStart,
                background: Palette.gold,
                foreground: Palette.bgOuter,
                border: nil,
                identifier: "timerStart",
                action: onStart
            )
        }
    }

    private func change(by delta: Int) {
        minutes = min(max(minutes + delta, minimumCustomMinutes), maximumCustomMinutes)
    }
}

private struct PickerColumn: View {
    let value: Int
    let unit: String
    let upLabel: String
    let downLabel: String
    let narrow: Bool
    let onUp: () -> Void
    let onDown: () -> Void

    var body: some View {
        VStack(spacing: rem(0.35)) {
            StepButton(symbol: "▲", label: upLabel, action: onUp)
            Text(Formatting.twoDigits(value))
                .font(.rem(narrow ? 2.4 : 3, weight: .bold))
                .monospacedDigit()
                .foregroundColor(.white)
                .frame(minWidth: narrow ? 70 : 84)
                .padding(.vertical, rem(0.35))
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.2)))
                .accessibilityLabel("\(value) \(unit)")
            StepButton(symbol: "▼", label: downLabel, action: onDown)
            Text(Formatting.uppercased(unit))
                .font(.rem(0.75))
                .kerning(rem(0.75) * 0.08)
                .foregroundColor(Color.white.opacity(0.55))
                .accessibilityHidden(true)
        }
    }
}

private struct StepButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(symbol)
                .font(.rem(0.9))
                .foregroundColor(Color.white.opacity(0.85))
                .frame(width: 56, height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.08)))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.93))
        .accessibilityLabel(label)
    }
}

private struct Chip: View {
    let title: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.rem(0.85))
                .foregroundColor(active ? Palette.gold : Color.white.opacity(0.8))
                .padding(.horizontal, rem(0.85))
                .padding(.vertical, rem(0.4))
                .background(Capsule().fill(active ? Palette.gold.opacity(0.18) : Color.white.opacity(0.06)))
                .overlay(
                    Capsule().strokeBorder(active ? Palette.gold.opacity(0.5) : Color.white.opacity(0.12), lineWidth: 1)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

// MARK: - Ortak parçalar

private struct TimerOption: View {
    let value: String
    let unit: String
    let identifier: String
    var highlight = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: rem(0.15)) {
                Text(value)
                    .font(.rem(1.9, weight: .bold))
                    .foregroundColor(highlight ? Palette.gold : .white)
                    .frame(height: rem(1.9))
                Text(Formatting.uppercased(unit))
                    .font(.rem(0.8))
                    .kerning(rem(0.8) * 0.08)
                    .foregroundColor(Color.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, rem(0.5))
            .padding(.vertical, rem(1.1))
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.97))
        .accessibilityLabel(highlight ? unit : "\(value) \(unit)")
        .accessibilityIdentifier(identifier)
    }
}

private struct TimerButton: View {
    let title: String
    let background: Color
    let foreground: Color
    let border: Color?
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.rem(1, weight: .semibold))
                .foregroundColor(foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, rem(1.5))
                .padding(.vertical, rem(0.85))
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(background))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(border ?? Color.clear, lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.97))
        .accessibilityIdentifier(identifier)
    }
}

private struct ClosingTime: View {
    let date: Date

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Formatting.turkish
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    var body: some View {
        (Text(Strings.timerClosingAt) + Text(Self.formatter.string(from: date)).foregroundColor(Palette.gold).bold())
            .font(.rem(0.9))
            .foregroundColor(Color.white.opacity(0.75))
            .multilineTextAlignment(.center)
            .padding(.vertical, rem(1))
            .accessibilityIdentifier("closingTime")
    }
}

private struct InfoText: View {
    let text: String
    var opacity: Double = 1

    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    var body: some View {
        let size = rem(0.9) * min(textScale, 1.4)
        Text(text)
            .font(.system(size: size))
            .lineSpacing(size * 0.3)
            .foregroundColor(Color.white.opacity(0.75 * opacity))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}
