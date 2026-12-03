import SwiftUI

struct TimerScreen: View {
    let open: (WorkoutSheet.ID) -> Void
    let create: () -> Void

    @Environment(RecoveryTimer.self) private var timer
    @Environment(WorkoutStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("splitTimer") private var split = true
    @State private var editingPresets = false

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            if split {
                VStack(spacing: 8) {
                    splitControls(dialSize: min(size.width * 0.38, size.height * 0.23, 154))
                    currentSheet
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ZStack {
                    let dial = min(size.width * 0.75, size.height * 0.54, 300)
                    TimerDial(timer: timer, compact: false).frame(width: dial, height: dial)
                    VStack {
                        Spacer()
                        presetControls.padding(.horizontal, 18).padding(.bottom, 14)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(uiColor: .systemBackground))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Image("EngravedPlate")
                    .resizable().scaledToFit().frame(width: 38, height: 38)
                    .accessibilityLabel("BOES Gym")
                    .accessibilityAddTraits(.isImage)
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.28)) { split.toggle() }
                } label: {
                    Label("Vista divisa", systemImage: split ? "rectangle.split.1x2.fill" : "rectangle.split.1x2")
                }
                .tint(split ? .accentColor : nil)
                .accessibilityLabel(split ? "Disattiva vista divisa" : "Attiva vista divisa")
                .accessibilityIdentifier("split-timer")
            }
        }
        .sheet(isPresented: $editingPresets) {
            PresetEditor(durations: timer.presets, save: timer.updatePresets)
        }
        .onChange(of: timer.phase) { _, phase in
            if phase == .expired { AccessibilityNotification.Announcement("Tempo scaduto").post() }
        }
    }

    private var presetControls: some View {
        VStack(spacing: 4) {
            HStack {
                Text("Preset").font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    editingPresets = true
                } label: {
                    Label("Modifica", systemImage: "slider.horizontal.3").font(.subheadline)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Modifica preset")
            }
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(timer.presets.indices, id: \.self) { index in
                        preset(index)
                    }
                }
            }
        }
    }

    private func splitControls(dialSize: CGFloat) -> some View {
        let panel = RoundedRectangle(cornerRadius: 24)
        let accent = Color.accentColor
        let columns = Array(repeating: GridItem(.flexible(minimum: 44), spacing: 6), count: 2)
        return HStack(spacing: 10) {
            TimerDial(timer: timer, compact: true)
                .frame(width: dialSize, height: dialSize)
            GlassEffectContainer(spacing: 6) {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(timer.presets.indices, id: \.self) { index in
                        preset(index)
                    }
                    Button {
                        editingPresets = true
                    } label: {
                        Label("Preset", systemImage: "slider.horizontal.3")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .controlSize(.small)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .accessibilityLabel("Modifica preset")
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background {
            panel.fill(Color(uiColor: .secondarySystemGroupedBackground))
                .overlay {
                    RadialGradient(
                        colors: [accent.opacity(colorScheme == .dark ? 0.28 : 0.19), accent.opacity(0.04), .clear],
                        center: .init(x: 0.19, y: 0.5), startRadius: 22, endRadius: 235
                    )
                    .clipShape(panel)
                }
        }
        .overlay {
            panel.strokeBorder(accent.opacity(0.21), lineWidth: 1).allowsHitTesting(false)
        }
        .padding(.horizontal, 10)
    }

    @ViewBuilder private func preset(_ index: Int) -> some View {
        let running = timer.phase == .running && timer.selectedPreset == index
        let duration = timer.presets[index]
        let seconds = running ? timer.run?.seconds ?? duration : duration
        let button = Button {
            timer.select(index)
        } label: {
            HStack(spacing: 6) {
                Text(RecoveryTimer.clock(seconds))
                    .font(.body.weight(.semibold).monospacedDigit())
                    .minimumScaleFactor(0.65)
                Image(systemName: running ? "stop.fill" : "play.fill").font(.caption2.weight(.semibold))
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .controlSize(.small)
        .buttonBorderShape(.capsule)
        .accessibilityLabel("\(running ? "Ferma" : "Avvia") timer di \(seconds) secondi")
        .accessibilityIdentifier("timer-preset-\(index)")
        if running {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.glass)
        }
    }

    private var currentSheet: some View {
        Group {
            if let sheet = store.current {
                WorkoutPreview(markdown: sheet.markdown, compactHeader: .init(sheet: sheet, open: { open(sheet.id) })) {
                    try store.updateMarkdown(of: sheet, to: $0)
                }
                .padding(.horizontal, 13)
                .padding(.top, 6)
                .padding(.bottom, 6)
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                VStack(spacing: 12) {
                    Label("Nessuna scheda in corso", systemImage: "list.bullet.clipboard")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button("Crea scheda", systemImage: "plus", action: create)
                        .buttonStyle(.glass)
                        .controlSize(.large)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24).strokeBorder(.quaternary, lineWidth: 1).allowsHitTesting(false)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }
}

struct CurrentSheetLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 6)).accessibilityHidden(true)
            configuration.title
        }
    }
}

private struct TimerDial: View {
    let timer: RecoveryTimer
    let compact: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moving = timer.phase == .running || (timer.phase == .expired && !reduceMotion)
        TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 1.0 / 30, paused: !moving)) { context in
            GeometryReader { proxy in
                let length = min(proxy.size.width, proxy.size.height)
                let remaining = timer.run.map { max(0, $0.deadline.timeIntervalSince(context.date)) } ?? 0
                let running = timer.phase == .running
                let finished = timer.phase == .expired || timer.phase == .acknowledged
                let seconds = running ? Int(ceil(remaining)) : finished ? 0 : timer.presets[timer.selectedPreset]
                let progress = running ? min(1, remaining / Double(timer.run?.seconds ?? 1)) : 1
                let lastSeconds = running && seconds <= 5
                let warning = colorScheme == .dark ? Color.orange : Color(red: 0.65, green: 0.27, blue: 0.02)
                let color = finished || lastSeconds ? warning : Color.accentColor
                let period = context.date.timeIntervalSinceReferenceDate * .pi / 0.66
                let glow = timer.phase == .expired && !reduceMotion ? 0.33 + 0.67 * (1 + cos(period)) / 2 : 1.0
                let status = lastSeconds ? "Ultimi secondi" : timer.phase.label

                ZStack {
                    dialRing(length: length, color: color, progress: progress, running: running, glow: glow)
                        .accessibilityHidden(true)
                    VStack(spacing: compact ? 4 : 7) {
                        Text(RecoveryTimer.clock(seconds))
                            .font(.system(size: length * 0.265, weight: .semibold, design: .rounded).monospacedDigit())
                            .tracking(-length * 0.01)
                            .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.19), value: seconds)
                            .foregroundStyle(finished || lastSeconds ? color : .primary)
                            .accessibilityIdentifier("timer-readout")
                        Text(status)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(lastSeconds || finished ? color : Color.secondary)
                            .accessibilityIdentifier("timer-status")
                        if timer.phase == .expired {
                            Text("Tocca per fermare").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .overlay {
                    if timer.phase == .expired {
                        Button(action: timer.acknowledge) {
                            Circle().fill(.clear).contentShape(.circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Disattiva l’avviso di fine timer")
                        .accessibilityIdentifier("acknowledge-timer")
                    }
                }
            }
        }
    }

    private func dialRing(length: CGFloat, color: Color, progress: Double, running: Bool, glow: Double) -> some View {
        let radius = length * 0.45
        let stroke = max(4, length * 0.026)
        let angle = progress * 2 * Double.pi - Double.pi / 2
        return ZStack {
            Circle()
                .fill(RadialGradient(colors: [color.opacity(0.03), color.opacity(0.14 * glow), .clear],
                                     center: .center, startRadius: radius * 0.45, endRadius: length * 0.53))
            Circle().strokeBorder(.quaternary, lineWidth: 1).frame(width: radius * 1.72, height: radius * 1.72)
            Circle().stroke(.quaternary, lineWidth: stroke).frame(width: radius * 2, height: radius * 2)
            Circle().trim(from: 0, to: progress)
                .stroke(color.opacity(glow), style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: radius * 2, height: radius * 2)
                .shadow(color: color.opacity(0.30 * glow), radius: 8)
            if running && progress > 0 {
                Circle().fill(color.mix(with: .white, by: 0.42)).frame(width: stroke * 0.75)
                    .offset(x: cos(angle) * radius, y: sin(angle) * radius)
            }
            ForEach(0..<4) { quarter in
                Capsule().fill(.tertiary).frame(width: 1.5, height: 4)
                    .offset(y: -length * 0.49)
                    .rotationEffect(.degrees(Double(quarter) * 90))
            }
        }
    }
}

private struct PresetEditor: View {
    struct Fields { var minutes: String; var seconds: String }

    let save: ([Int]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var fields: [Fields]

    init(durations: [Int], save: @escaping ([Int]) -> Void) {
        self.save = save
        _fields = State(initialValue: durations.map { Fields(minutes: String($0 / 60), seconds: String($0 % 60)) })
    }

    private var durations: [Int]? {
        var result: [Int] = []
        for field in fields {
            guard let minutes = Int(field.minutes), (0...99).contains(minutes),
                  let seconds = Int(field.seconds), (0...59).contains(seconds), minutes > 0 || seconds > 0 else { return nil }
            result.append(minutes * 60 + seconds)
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                ForEach(fields.indices, id: \.self) { index in
                    Section("Preset \(index + 1)") {
                        HStack(spacing: 18) {
                            durationField("Minuti", value: $fields[index].minutes, identifier: "preset-minutes-\(index)")
                            durationField("Secondi", value: $fields[index].seconds, identifier: "preset-seconds-\(index)")
                        }
                    }
                }
                if durations == nil {
                    Text("Ogni preset deve durare da 1 secondo a 99 minuti e 59 secondi.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Modifica preset")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva", role: .confirm) {
                        if let durations { save(durations); dismiss() }
                    }
                    .disabled(durations == nil)
                }
            }
        }
    }

    private func durationField(_ title: String, value: Binding<String>, identifier: String) -> some View {
        LabeledContent(title) {
            TextField(title, text: value)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .font(.body.monospacedDigit())
                .accessibilityLabel(title)
                .accessibilityIdentifier(identifier)
        }
    }
}
