//
//  ContentView.swift
//  2027 跨年倒计时 · iOS 版
//
//  兼容 iOS 16 及以上系统。
//

import SwiftUI
import AVFoundation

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

    // 烟花设置（持久化）
    @AppStorage("fw_gap") private var burstGap: Double = 1.4
    @AppStorage("fw_life") private var lifeScale: Double = 1.0
    @AppStorage("fw_color") private var colorModeRaw: String = "normal"
    @AppStorage("fw_sound") private var soundOn: Bool = false
    @State private var showSettings = false

    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    private var colorMode: FireworksColorMode {
        FireworksColorMode(rawValue: colorModeRaw) ?? .normal
    }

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
                    FireworksView(gap: burstGap, lifeScale: lifeScale, colorMode: colorMode)
                    celebrationView
                }
            } else {
                countdownView
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .bottomTrailing) {
            VStack(alignment: .trailing, spacing: 12) {
                if showSettings { settingsPanel }
                controlButtons
            }
            .padding(.trailing, 16)
            .padding(.bottom, 20)
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .onReceive(timer) { now = $0 }
        .onAppear { SoundPlayer.shared.enabled = soundOn }
    }

    // MARK: 右下角按钮

    private var controlButtons: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.easeOut(duration: 0.22)) { showSettings.toggle() }
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(showSettings ? CtrlColor.cyan : Color(red: 0.74, green: 0.86, blue: 0.94))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color(red: 0.04, green: 0.08, blue: 0.14).opacity(0.6)))
                    .overlay(Circle().stroke(showSettings ? CtrlColor.cyan.opacity(0.7) : Color.white.opacity(0.18), lineWidth: 1))
            }

            Button {
                soundOn.toggle()
                SoundPlayer.shared.enabled = soundOn
                if soundOn { SoundPlayer.shared.play() }
            } label: {
                Image(systemName: soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color(red: 0.74, green: 0.86, blue: 0.94))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color(red: 0.04, green: 0.08, blue: 0.14).opacity(0.6)))
                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
            }
        }
    }

    // MARK: 烟花设置面板

    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("烟花设置")
                    .font(.system(size: 12, weight: .bold))
                    .tracking(2)
                    .foregroundColor(Color(red: 0.66, green: 0.84, blue: 0.94))
                Spacer()
                Text("点屏幕随手放")
                    .font(.system(size: 9))
                    .foregroundColor(Color(red: 0.37, green: 0.50, blue: 0.59))
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("绽放间隔").font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color(red: 0.81, green: 0.91, blue: 0.97))
                    Spacer()
                    Text(String(format: "%.1f s", burstGap))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(CtrlColor.cyan)
                }
                Slider(value: $burstGap, in: 0.4...3.5, step: 0.1)
                    .tint(CtrlColor.cyan)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("绽放时长").font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color(red: 0.81, green: 0.91, blue: 0.97))
                    Spacer()
                    Text(lifeLabel).font(.system(size: 10)).foregroundColor(CtrlColor.cyan)
                }
                Slider(value: $lifeScale, in: 0.6...1.8, step: 0.05)
                    .tint(CtrlColor.cyan)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("颜色").font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color(red: 0.81, green: 0.91, blue: 0.97))
                    Spacer()
                    Text(colorMode == .normal ? "正常配色" : "混色")
                        .font(.system(size: 10)).foregroundColor(CtrlColor.cyan)
                }
                HStack(spacing: 8) {
                    colorChip("正常配色", mode: .normal)
                    colorChip("混色", mode: .mixed)
                }
            }

            HStack {
                Text("音效").font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(red: 0.81, green: 0.91, blue: 0.97))
                Spacer()
                Toggle("", isOn: $soundOn)
                    .labelsHidden()
                    .tint(CtrlColor.cyan)
                    .onChange(of: soundOn) { v in
                        SoundPlayer.shared.enabled = v
                        if v { SoundPlayer.shared.play() }
                    }
            }
        }
        .padding(16)
        .frame(width: 292)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(red: 0.05, green: 0.11, blue: 0.20).opacity(0.97))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color(red: 0.59, green: 0.84, blue: 1.0).opacity(0.22), lineWidth: 1)
                )
        )
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    private var lifeLabel: String {
        if lifeScale < 0.85 { return "短暂" }
        if lifeScale < 1.15 { return "标准" }
        if lifeScale < 1.5 { return "较长" }
        return "绵长"
    }

    private func colorChip(_ title: String, mode: FireworksColorMode) -> some View {
        let on = (colorMode == mode)
        return Button {
            colorModeRaw = mode.rawValue
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .foregroundColor(on ? Color(red: 0.92, green: 0.99, blue: 1.0) : Color(red: 0.62, green: 0.76, blue: 0.84))
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(on ? CtrlColor.cyan.opacity(0.22) : Color.white.opacity(0.05))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(on ? CtrlColor.cyan.opacity(0.6) : Color.white.opacity(0.14), lineWidth: 1)
                        )
                )
        }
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

enum FireworksColorMode: String {
    case normal
    case mixed
}

struct FireworksView: View {
    var gap: Double = 1.4
    var lifeScale: Double = 1.0
    var colorMode: FireworksColorMode = .normal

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
    @State private var lastSpawn = Date(timeIntervalSince1970: 0)

    private let spawner = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()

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
        .onReceive(spawner) { now in
            guard now.timeIntervalSince(lastSpawn) >= max(0.35, gap) else { return }
            lastSpawn = now
            spawn()
            SoundPlayer.shared.play()
        }
        .allowsHitTesting(false)
    }

    private func pickHue() -> Double {
        switch colorMode {
        case .mixed:
            return Double.random(in: 0...1)
        case .normal:
            let bases: [Double] = [0.53, 0.56, 0.60, 0.74, 0.125]
            let base = bases.randomElement() ?? 0.55
            return min(1.0, max(0.0, base + Double.random(in: -0.02...0.02)))
        }
    }

    private func spawn() {
        let hue = pickHue()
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
                lifetime: Double.random(in: 1.8...2.4) * lifeScale
            )
        )

        if bursts.count > 6 { bursts.removeFirst() }
    }
}

// MARK: - 音效（代码实时合成一段爆破声，不依赖音频文件）

func makeBoomWAV() -> Data {
    let sampleRate = 44100
    let duration = 1.1
    let count = Int(Double(sampleRate) * duration)

    func le16(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)] }
    func le32(_ v: Int) -> [UInt8] {
        [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 24) & 0xFF)]
    }

    let dataSize = count * 2
    var bytes: [UInt8] = []
    bytes += Array("RIFF".utf8)
    bytes += le32(36 + dataSize)
    bytes += Array("WAVE".utf8)
    bytes += Array("fmt ".utf8)
    bytes += le32(16)
    bytes += le16(1)
    bytes += le16(1)
    bytes += le32(sampleRate)
    bytes += le32(sampleRate * 2)
    bytes += le16(2)
    bytes += le16(16)
    bytes += Array("data".utf8)
    bytes += le32(dataSize)

    for i in 0..<count {
        let t = Double(i) / Double(sampleRate)
        let env = exp(-t * 5.5)
        let noise = Double.random(in: -1.0...1.0)
        let low = sin(2.0 * Double.pi * 58.0 * t) * 0.65
        let v = max(-1.0, min(1.0, (noise * 0.75 + low) * env * 0.55))
        let s = UInt16(bitPattern: Int16(v * 32000))
        bytes.append(UInt8(s & 0xFF))
        bytes.append(UInt8((s >> 8) & 0xFF))
    }
    return Data(bytes)
}

final class SoundPlayer {
    static let shared = SoundPlayer()
    var enabled = false
    private var player: AVAudioPlayer?

    private init() {
        if let p = try? AVAudioPlayer(data: makeBoomWAV()) {
            p.prepareToPlay()
            player = p
        }
    }

    func play() {
        guard enabled, let p = player else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        p.currentTime = 0
        p.play()
    }
}
