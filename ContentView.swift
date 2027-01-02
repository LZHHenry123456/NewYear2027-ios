//
//  ContentView.swift
//  2027 跨年倒计时 · iOS 版
//
//  兼容 iOS 16 及以上系统。
//

import SwiftUI
import CoreMotion
import UIKit
import AVFoundation
import UniformTypeIdentifiers

// MARK: - 时间基准（北京时间 2027-01-01 00:00:00）

enum NewYearTimeline {
    static let timeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone.current

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        return c
    }

    struct Bounds {
        let year: Int
        let start: Date
        let next: Date
    }

    /// 每年自动：以传入时间为准，取“今年 1 月 1 日”和“明年 1 月 1 日”
    static func bounds(for date: Date) -> Bounds {
        let y = calendar.component(.year, from: date)
        let start = calendar.date(from: DateComponents(year: y, month: 1, day: 1, hour: 0, minute: 0, second: 0)) ?? date
        let next = calendar.date(from: DateComponents(year: y + 1, month: 1, day: 1, hour: 0, minute: 0, second: 0))
            ?? start.addingTimeInterval(365 * 86_400)
        return Bounds(year: y, start: start, next: next)
    }

    static var yearStart: Date { bounds(for: Date()).start }
    static var target: Date { bounds(for: Date()).next }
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
    /// 背景音乐可选的文件类型（写全，避免系统把非音频文件置灰）
    static let musicTypes: [UTType] = [
        UTType.audio, UTType.mp3, UTType.mpeg4Audio, UTType.mp4Audio,
        UTType.wav, UTType.aiff, UTType.midi, UTType.data, UTType.zip, UTType.item
    ]
    @State private var now = Date()

    // 烟花设置（持久化）
    @AppStorage("fw_gap") private var burstGap: Double = 1.4
    @AppStorage("fw_life") private var lifeScale: Double = 1.0
    @AppStorage("fw_palette") private var paletteRaw: String = "0.53,0.56,0.60,0.74,0.125"
    @AppStorage("fw_custom") private var customHue: Double = 0.5
    @AppStorage("fw_custom_on") private var customOn: Bool = false
    @AppStorage("fw_mixed") private var mixedOn: Bool = false
    @AppStorage("fw_sound_v2") private var soundOn: Bool = true
    @Environment(\.verticalSizeClass) private var vSizeClass
    @AppStorage("fw_bgm") private var bgmOn: Bool = false
    @AppStorage("fw_bless") private var blessingRaw: String = Blessings.defaultText
    @State private var showSettings = false
    @State private var showBlessingEditor = false
    @State private var showMusicPicker = false
    @State private var customColor: Color = Color(hue: 0.5, saturation: 0.85, brightness: 1.0)
    @State private var musicName: String = BGMPlayer.shared.trackName
    @State private var musicAlert = ""
    @State private var showMusicAlert = false

    @StateObject private var engine = FireworksEngine()
    @StateObject private var gyro = GyroManager()
    @AppStorage("gyro_on") private var gyroOn: Bool = false

    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    private var blessings: [String] { Blessings.parse(blessingRaw) }

    /// 当前参与取色的色相（预设色块 + 自由调色盘）
    private var activeHues: [Double] {
        var arr = paletteRaw
            .split(separator: ",")
            .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        if customOn { arr.append(customHue) }
        if arr.isEmpty { arr = [0.53, 0.56, 0.60, 0.74, 0.125] }
        return arr
    }

    private func applyColors() {
        engine.hues = activeHues
        engine.mixed = mixedOn
    }

    private var isLandscape: Bool { vSizeClass == .compact }

    /// 选到音乐文件后的导入流程
    private func importMusicFile(_ u: URL) {
        if BGMPlayer.shared.importAudio(from: u) {
            BGMPlayer.shared.trackName = u.lastPathComponent
            musicName = u.lastPathComponent
            bgmOn = true
            BGMPlayer.shared.setEnabled(true)
        } else {
            musicAlert = "这个文件读不出来。正版音乐（Apple Music 下载的）带版权保护，不能当背景音乐；请换成 mp3 / m4a / wav 文件再选。"
            showMusicAlert = true
        }
    }

    private func syncGyro() {
        if gyroOn {
            engine.gravityX = gyro.gravityX
            engine.gravityY = gyro.gravityY
        } else {
            engine.gravityX = 0
            engine.gravityY = 0
        }
    }

    private var bounds: NewYearTimeline.Bounds { NewYearTimeline.bounds(for: now) }

    /// 今年已经走过多少秒
    private var passedSeconds: Int { max(0, Int(now.timeIntervalSince(bounds.start))) }

    /// 距离下一个元旦还有多少秒
    private var leftSeconds: Int { max(0, Int(bounds.next.timeIntervalSince(now))) }

    /// 最后 24 小时：上面切成“还剩”，下面显示“已过”
    private var urgent: Bool { leftSeconds <= 86_400 }

    /// 刚跨年的 8 秒内显示庆祝标题
    private var isCelebrating: Bool { now.timeIntervalSince(bounds.start) < 8 }

    private var yearProgress: Double {
        let total = bounds.next.timeIntervalSince(bounds.start)
        guard total > 0 else { return 0 }
        return min(1, max(0, now.timeIntervalSince(bounds.start) / total))
    }

    private var elapsedText: String {
        let t = passedSeconds
        return String(format: "%02d:%02d:%02d", t / 3600, t % 3600 / 60, t % 60)
    }

    /// 主舞台（拆出来，避免整个 body 的类型推断超时）
    private var stage: AnyView {
        AnyView(ZStack {
            NightSky()

            BlessingBackdrop(texts: blessings, dimmed: engine.isBursting)

            countdownView
                .scaleEffect(isLandscape ? 0.72 : 1)
                .animation(.easeOut(duration: 0.2), value: isLandscape)

            FireworksView(engine: engine)

            MultiTouchCatcher(onTouch: { (pt: CGPoint) in
                engine.spawn(at: pt.x, and: pt.y)
            })
        })
    }

    private var cornerControls: AnyView {
        AnyView(VStack(alignment: .trailing, spacing: 12) {
            if showSettings { settingsPanel }
            controlButtons
        }
        .padding(.trailing, 16)
        .padding(.bottom, isLandscape ? 30 : 74))
    }

    var body: some View {
        stage
        .ignoresSafeArea()
        .overlay(alignment: .bottomTrailing) { cornerControls }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .onReceive(timer) { now = $0 }
        .onAppear {
            if gyroOn { gyro.start() }
            syncGyro()
            SoundPlayer.shared.enabled = soundOn
            engine.gap = burstGap
            engine.lifeScale = lifeScale
            engine.blessings = blessings
            engine.soundOn = soundOn
            applyColors()
            engine.start()
            BGMPlayer.shared.setEnabled(bgmOn)
            customColor = Color(hue: customHue, saturation: 0.85, brightness: 1.0)
        }
        .onChange(of: burstGap) { v in engine.gap = v }
        .onChange(of: lifeScale) { v in engine.lifeScale = v }
        .onChange(of: paletteRaw) { _ in applyColors() }
        .onChange(of: customOn) { _ in applyColors() }
        .onChange(of: customHue) { _ in applyColors() }
        .onChange(of: mixedOn) { _ in applyColors() }
        .onChange(of: customColor) { v in
            var h: CGFloat = 0
            var s: CGFloat = 0
            var b: CGFloat = 0
            var a: CGFloat = 0
            UIColor(v).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            customHue = Double(h)
        }
        .onChange(of: soundOn) { v in
            engine.soundOn = v
            SoundPlayer.shared.enabled = v
        }
        .onChange(of: blessingRaw) { v in engine.blessings = Blessings.parse(v) }
        .onChange(of: bgmOn) { v in BGMPlayer.shared.setEnabled(v) }
        .onChange(of: gyroOn) { v in
            if v { gyro.start() } else { engine.gravityX = 0; engine.gravityY = 0; gyro.stop() }
        }
        .onChange(of: gyro.rollDeg) { _ in syncGyro() }
        .onChange(of: gyro.pitchDeg) { _ in syncGyro() }
        .sheet(isPresented: $showBlessingEditor) {
            BlessingEditor(text: $blessingRaw)
        }
        .sheet(isPresented: $showMusicPicker) {
            MusicPickerView(handler: { (url: URL?) in
                showMusicPicker = false
                if let u = url { importMusicFile(u) }
            })
        }
        .alert("背景音乐", isPresented: $showMusicAlert) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(musicAlert)
        }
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
        ScrollView(showsIndicators: false) {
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
                        Text("自动绽放间隔").font(.system(size: 11, weight: .semibold))
                            .foregroundColor(panelTitle)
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
                        Text("单朵绽放时长").font(.system(size: 11, weight: .semibold))
                            .foregroundColor(panelTitle)
                        Spacer()
                        Text(lifeLabel).font(.system(size: 10)).foregroundColor(CtrlColor.cyan)
                    }
                    Slider(value: $lifeScale, in: 0.6...1.8, step: 0.05)
                        .tint(CtrlColor.cyan)
                }

                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("调色盘").font(.system(size: 11, weight: .semibold))
                            .foregroundColor(panelTitle)
                        Spacer()
                        Text(mixedOn ? "全彩虹" : "\(activeHues.count) 色")
                            .font(.system(size: 10))
                            .foregroundColor(CtrlColor.cyan)
                    }

                    HStack(spacing: 7) {
                        ForEach(presetColors, id: \.hue) { item in
                            presetDot(item)
                        }
                    }

                    HStack(spacing: 10) {
                        HStack(spacing: 7) {
                            ColorPicker("", selection: $customColor, supportsOpacity: false)
                                .labelsHidden()
                                .frame(width: 24, height: 24)
                            Text("自由调色盘").font(.system(size: 10))
                                .foregroundColor(Color(red: 0.72, green: 0.84, blue: 0.92))
                        }
                        Spacer()
                        Toggle("", isOn: $customOn)
                            .labelsHidden()
                            .tint(CtrlColor.cyan)
                            .scaleEffect(0.8)
                    }

                    HStack {
                        Text("全彩虹混色").font(.system(size: 10))
                            .foregroundColor(Color(red: 0.72, green: 0.84, blue: 0.92))
                        Spacer()
                        Toggle("", isOn: $mixedOn)
                            .labelsHidden()
                            .tint(CtrlColor.cyan)
                            .scaleEffect(0.8)
                    }
                }

                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)

                HStack {
                    Text("绽放音效").font(.system(size: 11, weight: .semibold))
                        .foregroundColor(panelTitle)
                    Spacer()
                    Toggle("", isOn: $soundOn)
                        .labelsHidden()
                        .tint(CtrlColor.cyan)
                }

                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("陀螺仪 · 烟花随倾斜").font(.system(size: 11, weight: .semibold))
                            .foregroundColor(panelTitle)
                        Spacer()
                        Toggle("", isOn: $gyroOn)
                            .labelsHidden()
                            .tint(CtrlColor.cyan)
                            .scaleEffect(0.8)
                    }
                    HStack {
                        Text("水平角度").font(.system(size: 10))
                            .foregroundColor(Color(red: 0.72, green: 0.84, blue: 0.92))
                        Spacer()
                        Text(gyro.angleText)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundColor(CtrlColor.cyan)
                    }
                    Button {
                        gyro.calibrate()
                        syncGyro()
                    } label: {
                        Text("将当前位置设为初始位置")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(CtrlColor.cyan.opacity(0.16))
                            )
                            .foregroundColor(Color(red: 0.87, green: 0.97, blue: 1.0))
                    }
                    if gyroOn && !gyro.isAvailable {
                        Text("当前设备没有陀螺仪数据").font(.system(size: 9))
                            .foregroundColor(Color(red: 0.9, green: 0.6, blue: 0.4))
                    }
                }

                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("背景音乐").font(.system(size: 11, weight: .semibold))
                            .foregroundColor(panelTitle)
                        Spacer()
                        Toggle("", isOn: $bgmOn)
                            .labelsHidden()
                            .tint(CtrlColor.cyan)
                    }
                    HStack(spacing: 8) {
                        Button {
                            // 先收起设置面板，避免面板遮挡 / 抢焦点导致选择器弹不出来
                            withAnimation(.easeOut(duration: 0.2)) { showSettings = false }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                showMusicPicker = true
                            }
                        } label: {
                            Text("选择音乐（mp3 / m4a）")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(CtrlColor.cyan.opacity(0.18))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .stroke(CtrlColor.cyan.opacity(0.45), lineWidth: 1)
                                        )
                                )
                                .foregroundColor(Color(red: 0.87, green: 0.97, blue: 1.0))
                        }
                        Text(musicName.isEmpty ? "未选择" : musicName)
                            .font(.system(size: 9))
                            .lineLimit(1)
                            .foregroundColor(Color(red: 0.55, green: 0.68, blue: 0.77))
                        Spacer()
                    }
                }

                HStack {
                    Text("祝福语").font(.system(size: 11, weight: .semibold))
                        .foregroundColor(panelTitle)
                    Spacer()
                    Button {
                        showBlessingEditor = true
                    } label: {
                        Text("编辑 \(blessings.count) 条")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(CtrlColor.cyan)
                    }
                }
            }
            .padding(16)
        }
        .frame(width: 292)
        .frame(maxHeight: isLandscape ? 210 : 468)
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

    private var panelTitle: Color {
        Color(red: 0.81, green: 0.91, blue: 0.97)
    }

    private struct PresetColor: Hashable {
        let hue: Double
        let name: String
    }

    private var presetColors: [PresetColor] {
        [
            PresetColor(hue: 0.53, name: "冰蓝"),
            PresetColor(hue: 0.56, name: "湖蓝"),
            PresetColor(hue: 0.60, name: "靛紫"),
            PresetColor(hue: 0.125, name: "琥珀"),
            PresetColor(hue: 0.92, name: "玫粉"),
            PresetColor(hue: 0.40, name: "翠绿"),
            PresetColor(hue: 0.80, name: "紫罗兰")
        ]
    }

    private func isHueSelected(_ hue: Double) -> Bool {
        paletteRaw
            .split(separator: ",")
            .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            .contains { abs($0 - hue) < 0.001 }
    }

    private func presetDot(_ item: PresetColor) -> some View {
        let on = isHueSelected(item.hue)
        return Button {
            var arr = paletteRaw
                .split(separator: ",")
                .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            if let idx = arr.firstIndex(where: { abs($0 - item.hue) < 0.001 }) {
                if arr.count > 1 { arr.remove(at: idx) }
            } else {
                arr.append(item.hue)
            }
            paletteRaw = arr.map { String(format: "%.3f", $0) }.joined(separator: ",")
        } label: {
            Circle()
                .fill(Color(hue: item.hue, saturation: 0.88, brightness: 1.0))
                .frame(width: 23, height: 23)
                .overlay(Circle().stroke(Color.white.opacity(on ? 0.95 : 0.16), lineWidth: on ? 2 : 1))
                .overlay(
                    Circle()
                        .stroke(CtrlColor.cyan.opacity(on ? 0.85 : 0), lineWidth: 1)
                        .padding(-3)
                )
                .opacity(on ? 1.0 : 0.42)
                .shadow(color: Color(hue: item.hue, saturation: 0.9, brightness: 1.0).opacity(on ? 0.75 : 0), radius: 6)
        }
    }

    private var lifeLabel: String {
        if lifeScale < 0.85 { return "短暂" }
        if lifeScale < 1.15 { return "标准" }
        if lifeScale < 1.5 { return "较长" }
        return "绵长"
    }

    // MARK: 倒计时

    private var countdownView: some View {
        VStack(spacing: 16) {
            brandRow

            Text(mainTitle)
                .font(.system(size: 28, weight: .bold))
                .tracking(6)
                .foregroundColor(Color(red: 0.87, green: 0.96, blue: 1.0))
                .shadow(color: Color(red: 0.36, green: 0.90, blue: 1.0).opacity(0.6), radius: 14)

            Text("\(bounds.year + 1) 年 1 月 1 日 · 00:00:00 北京时间")
                .font(.system(size: 10, weight: .light))
                .tracking(2)
                .foregroundColor(Color(red: 0.44, green: 0.56, blue: 0.66))
                .padding(.top, -6)

            mainCards
                .padding(.horizontal, 18)

            subRow

            progressView

            Text("轻触屏幕放一朵烟花")
                .font(.system(size: 11, weight: .light))
                .tracking(2)
                .foregroundColor(.white.opacity(0.35))
        }
        .padding(.horizontal, 14)
    }

    private var mainTitle: String {
        if isCelebrating { return "\(bounds.year) 已经开始了" }
        if urgent { return "距离 \(bounds.year + 1) 还有" }
        return "今年已经走过"
    }

    @ViewBuilder
    private var mainCards: some View {
        if urgent {
            HStack(spacing: 10) {
                NumberCard(value: leftSeconds / 3600, label: "时", tint: CtrlColor.cyan)
                NumberCard(value: leftSeconds % 3600 / 60, label: "分", tint: CtrlColor.cyan)
                NumberCard(value: leftSeconds % 60, label: "秒", tint: CtrlColor.gold)
            }
        } else {
            HStack(spacing: 10) {
                NumberCard(value: passedSeconds / 86_400, label: "天", tint: CtrlColor.cyan)
                NumberCard(value: passedSeconds % 86_400 / 3_600, label: "时", tint: CtrlColor.cyan)
                NumberCard(value: passedSeconds % 3_600 / 60, label: "分", tint: CtrlColor.cyan)
                NumberCard(value: passedSeconds % 60, label: "秒", tint: CtrlColor.gold)
            }
        }
    }

    private var subRow: some View {
        HStack(spacing: 8) {
            Text(subLabelText)
                .font(.system(size: 10, weight: .medium))
                .tracking(2)
                .foregroundColor(Color(red: 0.66, green: 0.80, blue: 0.90).opacity(0.75))

            Text(subValueText)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundColor(Color(red: 0.85, green: 0.95, blue: 1.0).opacity(0.95))
        }
    }

    private var subLabelText: String {
        urgent ? "\(bounds.year) 已走过" : "距离 \(bounds.year + 1) 还有"
    }

    private var subValueText: String {
        let t = urgent ? passedSeconds : leftSeconds
        let d = t / 86_400
        let h = t % 86_400 / 3_600
        let m = t % 3_600 / 60
        let sec = t % 60
        if d > 0 {
            return String(format: "%d 天 %02d:%02d:%02d", d, h, m, sec)
        }
        return String(format: "%02d:%02d:%02d", h, m, sec)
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

            Text("\(bounds.year + 1)")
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
                Text("\(bounds.year) 已走过")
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

// MARK: - 背景音乐文件选择（放开所有文件类型，不会把非音频置灰）

struct MusicPickerView: UIViewControllerRepresentable {
    /// 选到文件回调，取消时传 nil
    var handler: (URL?) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(documentTypes: ["public.item"], in: .import)
        vc.allowsMultipleSelection = false
        vc.shouldShowFileExtensions = true
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) { }

    func makeCoordinator() -> Coord {
        Coord(handler: handler)
    }

    final class Coord: NSObject, UIDocumentPickerDelegate {
        let handler: (URL?) -> Void
        init(handler: @escaping (URL?) -> Void) { self.handler = handler }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            handler(urls.first)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            handler(nil)
        }
    }
}

// MARK: - 多指连点捕获层（每根手指落点各放一朵）

struct MultiTouchCatcher: UIViewRepresentable {
    var onTouch: (CGPoint) -> Void

    func makeUIView(context: Context) -> TouchView {
        let v = TouchView()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = true
        v.onTouch = onTouch
        return v
    }

    func updateUIView(_ uiView: TouchView, context: Context) {
        uiView.onTouch = onTouch
    }

    final class TouchView: UIView {
        var onTouch: ((CGPoint) -> Void)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches {
                onTouch?(t.location(in: self))
            }
        }
    }
}

struct FireworksView: View {
    @ObservedObject var engine: FireworksEngine

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                paint(now: timeline.date, size: size, ctx: &context)
            }
        }
        .allowsHitTesting(false)
    }

    private func paint(now: Date, size: CGSize, ctx: inout GraphicsContext) {
        for burst in engine.bursts {
            let t = now.timeIntervalSince(burst.start)
            if t < 0 || t > burst.lifetime { continue }
            drawParticles(burst, t, size, &ctx)
            drawWish(burst, t, size, &ctx)
        }
    }

    private func drawParticles(_ burst: FireworksEngine.Burst, _ t: TimeInterval,
                               _ size: CGSize, _ ctx: inout GraphicsContext) {
        let fade = max(0.0, 1.0 - t / burst.lifetime)
        let ox = burst.ox * Double(size.width)
        let oy = burst.oy * Double(size.height)

        ctx.blendMode = .plusLighter
        let w = Double(size.width)
        let h = Double(size.height)
        let gx = engine.gravityX
        let gy = engine.gravityY

        for particle in burst.particles {
            // 阻尼扩散：先向外冲，随后减速停住（不会一路飞远）
            let damp = (1.0 - exp(-1.6 * t)) / 1.6
            let x = ox + (particle.vx * damp * 0.42 + 0.5 * gx * t * t) * w
            let y = oy + (particle.vy * damp * 0.55 + 0.5 * gy * t * t) * h
            let r = particle.size * (0.30 + fade * 0.95)
            if r <= 0.2 { continue }

            // 拖尾：沿轨迹回溯采样 8 个点，形成和网页版一样的断续点串
            for k in 1...18 {
                let f = Double(k) / 19.0
                let tk = max(0.0, t - f * 0.42)
                let dk = (1.0 - exp(-1.6 * tk)) / 1.6
                let tx = ox + (particle.vx * dk * 0.42 + 0.5 * gx * tk * tk) * w
                let ty = oy + (particle.vy * dk * 0.55 + 0.5 * gy * tk * tk) * h
                let tr = max(0.45, r * (1.0 - f * 0.86))
                let alpha = fade * 0.52 * pow(1.0 - f, 1.5)
                if alpha <= 0.01 { continue }
                let rect = CGRect(x: tx - tr, y: ty - tr, width: tr * 2, height: tr * 2)
                ctx.fill(Path(ellipseIn: rect),
                         with: .color(Color(hue: particle.hue, saturation: 0.92, brightness: 1.0)
                            .opacity(alpha)))
            }

            // 光晕
            let gr = r * 4.0
            let glow = CGRect(x: x - gr, y: y - gr, width: gr * 2, height: gr * 2)
            ctx.fill(Path(ellipseIn: glow),
                     with: .color(Color(hue: particle.hue, saturation: 0.8, brightness: 1.0)
                        .opacity(fade * 0.18)))

            // 亮核心
            let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
            let dot = Color(hue: particle.hue, saturation: 0.95, brightness: 1.0).opacity(fade)
            ctx.fill(Path(ellipseIn: rect), with: .color(dot))
        }
        ctx.blendMode = .normal
    }

    private func drawWish(_ burst: FireworksEngine.Burst, _ t: TimeInterval,
                          _ size: CGSize, _ ctx: inout GraphicsContext) {
        guard let text = burst.text, !text.isEmpty, t < 2.6 else { return }

        let appear = min(1.0, t / 0.22)
        let vanish = max(0.0, 1.0 - max(0.0, t - 1.2) / 1.4)
        let alpha = appear * vanish
        if alpha <= 0.01 { return }

        let ox = burst.ox * Double(size.width)
        let oy = burst.oy * Double(size.height)

        let base = Text(text).font(.system(size: 18, weight: .bold))
        var resolved = ctx.resolve(base)
        resolved.shading = .color(Color(red: 1.0, green: 0.95, blue: 0.84).opacity(alpha * 0.96))

        ctx.draw(resolved, at: CGPoint(x: ox, y: oy - 34 - t * 15), anchor: .center)
    }
}

// MARK: - 烟花引擎（自动绽放 + 手动点击 + 祝福语）

final class FireworksEngine: ObservableObject {
    struct Particle {
        var vx: Double
        var vy: Double
        var hue: Double
        var size: Double
    }

    struct Burst {
        var start: Date
        var ox: Double   // 0...1 归一化
        var oy: Double
        var particles: [Particle]
        var lifetime: Double
        var text: String?
    }

    @Published private(set) var bursts: [Burst] = []

    var gap: Double = 1.4
    var lifeScale: Double = 1.0
    var hues: [Double] = [0.53, 0.56, 0.60, 0.74, 0.125]
    var mixed: Bool = false
    var blessings: [String] = []
    /// 陀螺仪重力（归一化每秒²）：0 表示不开陀螺仪，粒子纯径向扩散不下坠
    var gravityX: Double = 0
    var gravityY: Double = 0
    var soundOn: Bool = true

    /// 手动指定像素坐标时用这两个值（0 表示没给）
    private var pendingX: Double = -1
    private var pendingY: Double = -1

    private var timer: Timer?
    private var lastSpawn = Date(timeIntervalSince1970: 0)
    private var blessingIndex = 0

    var isBursting: Bool {
        let now = Date()
        return bursts.contains { now.timeIntervalSince($0.start) < $0.lifetime }
    }

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    deinit {
        timer?.invalidate()
    }

    /// 手动点屏幕放一朵（传入点击位置，单位 pt）
    func spawn(at x: CGFloat, and y: CGFloat) {
        let size = UIScreen.main.bounds.size
        pendingX = Double(x) / Double(max(1, size.width))
        pendingY = Double(y) / Double(max(1, size.height))
        burstNow(usePending: true)
    }

    private func tick() {
        let now = Date()
        bursts.removeAll { now.timeIntervalSince($0.start) > $0.lifetime + 0.2 }

        guard now.timeIntervalSince(lastSpawn) >= max(0.35, gap) else { return }
        lastSpawn = now
        burstNow(usePending: false)
    }

    private func burstNow(usePending: Bool) {
        let hue = pickHue()
        var particles: [Particle] = []

        for _ in 0..<72 {
            let angle = Double.random(in: 0...(2 * Double.pi))
            let speed = Double.random(in: 0.30...1.05)
            particles.append(
                Particle(
                    vx: cos(angle) * speed,
                    vy: sin(angle) * speed,
                    hue: min(1.0, max(0.0, hue + Double.random(in: -0.08...0.08))),
                    size: Double.random(in: 1.2...3.2)
                )
            )
        }

        var ox = Double.random(in: 0.18...0.82)
        var oy = Double.random(in: 0.14...0.46)
        if usePending && pendingX >= 0 && pendingY >= 0 {
            ox = pendingX
            oy = pendingY
        }

        let text = nextBlessing()

        bursts.append(
            Burst(
                start: Date(),
                ox: ox,
                oy: oy,
                particles: particles,
                lifetime: Double.random(in: 1.8...2.4) * lifeScale,
                text: text
            )
        )

        if bursts.count > 8 { bursts.removeFirst() }

        if soundOn { SoundPlayer.shared.play() }
        SoundPlayer.shared.enabled = soundOn
    }

    private func nextBlessing() -> String? {
        guard !blessings.isEmpty else { return nil }
        let s = blessings[blessingIndex % blessings.count]
        blessingIndex += 1
        return s
    }

    private func pickHue() -> Double {
        if mixed {
            return Double.random(in: 0...1)
        }
        let base = hues.randomElement() ?? 0.55
        return min(1.0, max(0.0, base + Double.random(in: -0.018...0.018)))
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

// MARK: - 祝福语

enum Blessings {
    static let defaultText = """
    新年快乐
    2027 万事顺意
    平安喜乐
    心想事成
    愿你被世界温柔以待
    新的一年，好运连连
    """

    static func parse(_ raw: String) -> [String] {
        raw.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

/// 不绽放时，祝福语以淡色排在画面最底层当背景
struct BlessingBackdrop: View {
    let texts: [String]
    let dimmed: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(Array(texts.prefix(10).indices), id: \.self) { idx in
                    let text = texts[idx]
                    let col = idx % 2
                    let row = idx / 2
                    let jitterX = (idx % 3 == 0) ? -0.04 : ((idx % 3 == 1) ? 0.03 : 0.06)
                    Text(text)
                        .font(.system(size: idx % 2 == 0 ? 12 : 10, weight: .medium))
                        .foregroundColor(Color(red: 0.78, green: 0.90, blue: 1.0))
                        .opacity(dimmed ? 0.08 : 0.20)
                        .position(
                            x: geo.size.width * (col == 0 ? 0.26 + jitterX : 0.72 + jitterX),
                            y: geo.size.height * (0.11 + Double(row) * 0.158)
                        )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.6), value: dimmed)
    }
}

/// 祝福语编辑
struct BlessingEditor: View {
    @Binding var text: String
    @Environment(\.dismiss)
    private var dismiss
    @State private var draft: String = ""

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 12) {
                Text("一行一条。烟花绽放时随机飘出一句；不放烟花时以淡色排在最底层。")
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondary)
                    .padding(.horizontal, 16)

                TextEditor(text: $draft)
                    .font(.system(size: 15))
                    .scrollContentBackground(.hidden)
                    .background(Color.white.opacity(0.06))
                    .cornerRadius(12)
                    .padding(.horizontal, 16)

                Button("恢复默认") {
                    draft = Blessings.defaultText
                }
                .font(.system(size: 13))
                .padding(.horizontal, 16)

                Spacer(minLength: 0)
            }
            .padding(.top, 12)
            .navigationTitle("祝福语")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        text = draft
                        dismiss()
                    }
                }
            }
            .onAppear { draft = text }
        }
    }
}

// MARK: - 背景音乐（从「文件」App 里选一段自己有的音乐，循环播放）

final class BGMPlayer {
    static let shared = BGMPlayer()

    private var player: AVAudioPlayer?
    private var enabled = false
    private let storedName = "bgm_audio.m4a"

    private var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(storedName)
    }

    var trackName: String {
        get { UserDefaults.standard.string(forKey: "fw_bgm_name") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "fw_bgm_name") }
    }

    var hasTrack: Bool { player != nil }

    private init() {
        load()
    }

    private func activateSession() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.numberOfLoops = -1
        p.volume = 0.38
        p.prepareToPlay()
        player = p
    }

    func setEnabled(_ on: Bool) {
        enabled = on
        if on {
            activateSession()
            player?.play()
        } else {
            player?.pause()
        }
    }

    @discardableResult
    func importAudio(from src: URL) -> Bool {
        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }

        player?.stop()
        player = nil

        try? FileManager.default.removeItem(at: url)
        do {
            try FileManager.default.copyItem(at: src, to: url)
        } catch {
            return false
        }

        load()
        if enabled { player?.play() }
        return player != nil
    }
}

// MARK: - 陀螺仪（倾斜手机，烟花整体往倾斜方向飘）

final class GyroManager: ObservableObject {
    private let manager = CMMotionManager()

    @Published var rollDeg: Double = 0
    @Published var pitchDeg: Double = 0
    @Published var status: String = "未开启"

    private var baseRoll: Double = 0
    private var basePitch: Double = 0
    private var calibrated = false

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    var deltaX: Double { rollDeg - baseRoll }
    var deltaY: Double { pitchDeg - basePitch }

    var angleText: String {
        String(format: "X %+.1f° · Y %+.1f°", deltaX, deltaY)
    }

    /// 归一化重力（供烟花渲染使用）
    var gravityX: Double { max(-1.0, min(1.0, deltaX / 45.0)) * 0.18 }
    var gravityY: Double { max(-1.0, min(1.0, -deltaY / 45.0)) * 0.18 }

    func start() {
        guard isAvailable else { status = "设备不支持"; return }
        if manager.isDeviceMotionActive { return }
        manager.deviceMotionUpdateInterval = 0.05
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self = self, let m = motion else { return }
            self.rollDeg = m.attitude.roll * 180.0 / .pi
            self.pitchDeg = m.attitude.pitch * 180.0 / .pi
            if !self.calibrated {
                self.baseRoll = self.rollDeg
                self.basePitch = self.pitchDeg
                self.calibrated = true
            }
            self.status = "运行中"
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        status = "未开启"
        rollDeg = 0
        pitchDeg = 0
        calibrated = false
    }

    /// 把当前姿态设为初始位置
    func calibrate() {
        baseRoll = rollDeg
        basePitch = pitchDeg
    }
}
