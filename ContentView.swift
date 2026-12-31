//
//  ContentView.swift
//  2027 跨年倒计时 · iOS 版
//
//  兼容 iOS 16 及以上系统。
//

import SwiftUI

// MARK: - 时间基准（北京时间 2027-01-01 00:00:00）

enum NewYearTimeline {
    static let timeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone.current

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        return c
    }

    static let yearStart: Date = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0)) ?? Date()
    static let target: Date = calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 0, minute: 0, second: 0)) ?? Date()
}

// MARK: - 剩余时间拆分

struct TimeSegments {
    let days: Int
    let hours: Int
    let minutes: Int
    let seconds: Int

    init(interval: TimeInterval) {
        let total = max(0, Int(interval.rounded(.up)))
        days = total / 86_400
        hours = total % 86_400 / 3_600
        minutes = total % 3_600 / 60
        seconds = total % 60
    }
}

// MARK: - 主界面

struct ContentView: View {
    @State private var now = Date()

    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    private var remaining: TimeInterval { NewYearTimeline.target.timeIntervalSince(now) }
    private var isNewYear: Bool { remaining <= 0 }
    private var segments: TimeSegments { TimeSegments(interval: remaining) }

    private var yearProgress: Double {
        let total = NewYearTimeline.target.timeIntervalSince(NewYearTimeline.yearStart)
        guard total > 0 else { return 1 }
        let passed = now.timeIntervalSince(NewYearTimeline.yearStart)
        return min(1, max(0, passed / total))
    }

    private var elapsedText: String {
        let t = max(0, Int(now.timeIntervalSince(NewYearTimeline.target)))
        return String(format: "%02d:%02d:%02d", t / 3600, t % 3600 / 60, t % 60)
    }

    var body: some View {
        ZStack {
            NightSky()
            if isNewYear {
                ZStack {
                    FireworksView()
                    celebrationView
                }
            } else {
                countdownView
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .onReceive(timer) { now = $0 }
    }

    // MARK: 倒计时

    private var countdownView: some View {
        VStack(spacing: 20) {
            brandRow

            Text("跨年倒计时")
                .font(.system(size: 30, weight: .bold))
                .tracking(8)
                .foregroundColor(Color(red: 0.87, green: 0.96, blue: 1.0))
                .shadow(color: Color(red: 0.36, green: 0.90, blue: 1.0).opacity(0.6), radius: 14)

            Text("2027 年 1 月 1 日 · 00:00:00 北京时间")
                .font(.system(size: 11, weight: .light))
                .tracking(2)
                .foregroundColor(Color(red: 0.44, green: 0.56, blue: 0.66))
                .padding(.top, -8)

            HStack(spacing: 10) {
                if segments.days > 0 {
                    NumberCard(value: segments.days, label: "天", tint: CtrlColor.cyan)
                }
                NumberCard(value: segments.hours, label: "时", tint: CtrlColor.cyan)
                NumberCard(value: segments.minutes, label: "分", tint: CtrlColor.cyan)
                NumberCard(value: segments.seconds, label: "秒", tint: CtrlColor.gold)
            }
            .padding(.horizontal, 18)

            progressView

            Text("轻触屏幕放一朵烟花")
                .font(.system(size: 11, weight: .light))
                .tracking(2)
                .foregroundColor(.white.opacity(0.35))
        }
        .animation(.easeOut(duration: 0.2), value: segments.seconds)
    }

    private var brandRow: some View {
        HStack(spacing: 9) {
            LinearGradient(
                colors: [.clear, Color(red: 0.59, green: 0.82, blue: 0.94).opacity(0.55)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 34, height: 1)

            Text("NEW YEAR ")
                .font(.system(size: 11, weight: .medium))
                .tracking(5)
                .foregroundColor(Color(red: 0.50, green: 0.65, blue: 0.76))

            Text("2027")
                .font(.system(size: 11, weight: .bold))
                .tracking(5)
                .foregroundColor(CtrlColor.gold)

            LinearGradient(
                colors: [Color(red: 0.59, green: 0.82, blue: 0.94).opacity(0.55), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 34, height: 1)
        }
    }

    private var progressView: some View {
        VStack(spacing: 7) {
            HStack {
                Text("2026 已走过")
                Spacer()
                Text(String(format: "%.2f%%", yearProgress * 100))
                    .monospacedDigit()
            }
            .font(.system(size: 11))
            .foregroundColor(.white.opacity(0.45))

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(LinearGradient(colors: [CtrlColor.cyan, CtrlColor.pink],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, geo.size.width * yearProgress))
                        .shadow(color: CtrlColor.cyan.opacity(0.7), radius: 8)
                }
            }
            .frame(height: 6)
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 18)
    }

    // MARK: 跨年后

    private var celebrationView: some View {
        VStack(spacing: 14) {
            Text("HAPPY NEW YEAR")
                .font(.system(size: 12, weight: .semibold))
                .tracking(7)
                .foregroundColor(Color(red: 1.0, green: 0.70, blue: 0.90))
                .shadow(color: CtrlColor.pink.opacity(0.5), radius: 12)

            Text("2027")
                .font(.system(size: 118, weight: .black, design: .rounded))
                .minimumScaleFactor(0.35)
                .lineLimit(1)
                .foregroundColor(CtrlColor.gold)
                .shadow(color: Color(red: 1.0, green: 0.62, blue: 0.25).opacity(0.85), radius: 28)

            Text("新年快乐")
                .font(.system(size: 26, weight: .bold))
                .tracking(10)
                .foregroundColor(Color(red: 1.0, green: 0.85, blue: 0.95))
                .shadow(color: CtrlColor.pink.opacity(0.6), radius: 16)

            Text("2027 已经开始了 \(elapsedText)")
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(.white.opacity(0.55))
                .padding(.top, 4)
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - 配色

enum CtrlColor {
    static let cyan = Color(red: 0.36, green: 0.90, blue: 1.00)
    static let pink = Color(red: 1.00, green: 0.37, blue: 0.82)
    static let gold = Color(red: 1.00, green: 0.89, blue: 0.55)
}

// MARK: - 数字卡片

struct NumberCard: View {
    let value: Int
    let label: String
    let tint: Color

    var body: some View {
        VStack(spacing: 6) {
            Text(String(format: "%02d", value))
                .font(.system(size: 52, weight: .black, design: .monospaced))
                .minimumScaleFactor(0.4)
                .lineLimit(1)
                .foregroundColor(tint)
                .shadow(color: tint.opacity(0.65), radius: 14)

            Text(label)
                .font(.system(size: 11, weight: .light))
                .tracking(3)
                .foregroundColor(Color(red: 0.62, green: 0.76, blue: 0.85))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.11), Color.white.opacity(0.02)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color(red: 0.63, green: 0.86, blue: 1.0).opacity(0.20), lineWidth: 1)
                )
                .overlay(alignment: .top) {
                    LinearGradient(
                        colors: [.clear, Color.white.opacity(0.55), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(height: 1)
                    .padding(.horizontal, 24)
                }
        )
    }
}

// MARK: - 夜空背景

struct NightSky: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.012, green: 0.016, blue: 0.043),
                    Color(red: 0.023, green: 0.043, blue: 0.098),
                    Color(red: 0.016, green: 0.071, blue: 0.114)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [Color(red: 1.0, green: 0.37, blue: 0.82).opacity(0.30), .clear],
                center: UnitPoint(x: 0.08, y: 0.02),
                startRadius: 8,
                endRadius: 400
            )

            RadialGradient(
                colors: [Color(red: 0.36, green: 0.90, blue: 1.0).opacity(0.24), .clear],
                center: UnitPoint(x: 0.92, y: 0.96),
                startRadius: 8,
                endRadius: 440
            )

            StarField()

            Color.clear
        }
    }
}

struct StarField: View {
    private static let stars: [(CGFloat, CGFloat, CGFloat)] = (0..<80).map { _ in
        (CGFloat.random(in: 0.02...0.98),
         CGFloat.random(in: 0.02...0.98),
         CGFloat.random(in: 0.8...2.2))
    }

    var body: some View {
        GeometryReader { geo in
            ForEach(0..<StarField.stars.count, id: \.self) { index in
                let star = StarField.stars[index]
                Circle()
                    .fill(Color.white.opacity(0.72))
                    .frame(width: star.2, height: star.2)
                    .position(x: star.0 * geo.size.width,
                              y: star.1 * geo.size.height)
            }
        }
        .allowsHitTesting(false)
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}


// MARK: - 跨年烟花

struct FireworksView: View {
    struct Particle {
        var vx: Double
        var vy: Double
        var hue: Double
        var size: Double
    }

    struct Burst {
        var start: Date
        var ox: Double
        var oy: Double
        var particles: [Particle]
        var lifetime: Double
    }

    @State private var bursts: [Burst] = []

    private let spawner = Timer.publish(every: 0.42, on: .main, in: .common).autoconnect()

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let now = timeline.date
                for burst in bursts {
                    let t = now.timeIntervalSince(burst.start)
                    if t < 0 || t > burst.lifetime { continue }

                    let fade = max(0.0, 1.0 - t / burst.lifetime)
                    let ox = burst.ox * Double(size.width)
                    let oy = burst.oy * Double(size.height)

                    for p in burst.particles {
                        let x = ox + p.vx * t * Double(size.width) * 0.42
                        let y = oy + (p.vy * t + 0.55 * t * t) * Double(size.height) * 0.55
                        let r = p.size * (0.35 + fade)
                        if r <= 0.2 { continue }

                        let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                        context.fill(
                            Path(ellipseIn: rect),
                            with: .color(Color(hue: p.hue, saturation: 1.0, brightness: 1.0).opacity(fade))
                        )
                    }
                }
            }
        }
        .onReceive(spawner) { _ in spawn() }
        .allowsHitTesting(false)
    }

    private func spawn() {
        let hue = Double.random(in: 0...1)
        var particles: [Particle] = []

        for _ in 0..<54 {
            let angle = Double.random(in: 0...(2 * Double.pi))
            let speed = Double.random(in: 0.25...1.0)
            particles.append(
                Particle(
                    vx: cos(angle) * speed,
                    vy: sin(angle) * speed,
                    hue: min(1.0, max(0.0, hue + Double.random(in: -0.08...0.08))),
                    size: Double.random(in: 1.2...3.2)
                )
            )
        }

        bursts.append(
            Burst(
                start: Date(),
                ox: Double.random(in: 0.18...0.82),
                oy: Double.random(in: 0.14...0.46),
                particles: particles,
                lifetime: Double.random(in: 1.8...2.4)
            )
        )

        if bursts.count > 6 { bursts.removeFirst() }
    }
}
