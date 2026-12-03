import SwiftUI

struct WorkoutLibrary: View {
    let create: () -> Void
    @Environment(WorkoutStore.self) private var store

    var body: some View {
        List {
            if let error = store.loadError {
                Text(error).font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(store.sheets.reversed()) { sheet in
                NavigationLink(value: sheet.id) {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(WorkoutMarkdown.title(in: sheet.markdown)).font(.headline)
                            Text(sheet.startDay.date, format: .dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "it_IT")))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if sheet.id == store.current?.id {
                            Text("In corso").font(.caption.weight(.semibold)).foregroundStyle(.tint)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .overlay {
            if store.sheets.isEmpty && store.loadError == nil {
                ContentUnavailableView {
                    Label("Nessuna scheda", systemImage: "list.bullet.clipboard")
                } actions: {
                    Button("Nuova scheda", action: create).buttonStyle(.glassProminent)
                }
            }
        }
        .navigationTitle("Schede")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Nuova scheda", systemImage: "plus", action: create)
                    .accessibilityIdentifier("new-workout")
            }
        }
    }
}

struct WorkoutDetail: View {
    let id: WorkoutSheet.ID
    let edit: (WorkoutSheet) -> Void
    @Environment(WorkoutStore.self) private var store

    var body: some View {
        if let sheet = store.sheet(id: id) {
            let current = sheet.id == store.current?.id
            VStack(alignment: .leading, spacing: 12) {
                if current {
                    Label("Scheda in corso", systemImage: "circle.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                        .labelStyle(CurrentSheetLabelStyle())
                }
                WorkoutSummary(sheet: sheet, current: current, compact: false)
                Divider()
                WorkoutPreview(markdown: sheet.markdown, titleIsShownAbove: true) {
                    try store.updateMarkdown(of: sheet, to: $0)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Modifica scheda", systemImage: "pencil") { edit(sheet) }
                        .accessibilityIdentifier("edit-workout")
                }
            }
        } else {
            ContentUnavailableView("Scheda non disponibile", systemImage: "doc.text")
        }
    }
}

struct WorkoutSummary: View {
    let sheet: WorkoutSheet
    let current: Bool
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 5) {
            Text(WorkoutMarkdown.title(in: sheet.markdown))
                .font(compact ? .headline : .largeTitle.bold())
                .lineLimit(compact ? 1 : nil)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: compact ? 5 : 8) {
                Text("Dal \(sheet.startDay.date.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "it_IT"))))")
                    .font(.footnote).foregroundStyle(.secondary)
                if current {
                    TimelineView(.everyMinute) { context in
                        Text(sheet.startDay.usage(on: context.date))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tint)
                            .padding(.horizontal, compact ? 6 : 8).padding(.vertical, compact ? 2 : 3)
                            .background(.tint.opacity(0.10), in: .capsule)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WorkoutEditor: View {
    enum Mode: String, CaseIterable { case markdown = "Markdown", preview = "Anteprima" }

    let sheet: WorkoutSheet?
    let saved: (WorkoutSheet.ID) -> Void
    let cancel: () -> Void

    @Environment(WorkoutStore.self) private var store
    @State private var date: Date
    @State private var source: String
    @State private var mode: Mode = .markdown
    @State private var error: String?
    @State private var confirmDiscard = false
    @FocusState private var writing: Bool

    init(sheet: WorkoutSheet?, saved: @escaping (WorkoutSheet.ID) -> Void, cancel: @escaping () -> Void) {
        self.sheet = sheet
        self.saved = saved
        self.cancel = cancel
        _date = State(initialValue: sheet?.startDay.date ?? Calendar.current.startOfDay(for: .now))
        _source = State(initialValue: sheet?.markdown ?? "")
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 11) {
                DatePicker("Data di inizio", selection: $date, displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .environment(\.locale, Locale(identifier: "it_IT"))
                Picker("Visualizzazione", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
                }
                .pickerStyle(.segmented)
                .onChange(of: mode) { _, selectedMode in
                    if selectedMode == .preview { writing = false }
                }

                Group {
                    if mode == .markdown {
                        TextEditor(text: $source)
                            .font(.system(.body, design: .monospaced))
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .scrollDismissesKeyboard(.interactively)
                            .scrollContentBackground(.hidden)
                            .focused($writing)
                            .accessibilityLabel("Testo Markdown")
                            .accessibilityIdentifier("markdown-source")
                            .padding(6)
                    } else {
                        WorkoutPreview(markdown: source) { source = $0 }.padding(12)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
                .clipShape(.rect(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16).strokeBorder(.quaternary, lineWidth: 1).allowsHitTesting(false)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .navigationTitle(sheet == nil ? "Nuova scheda" : "Modifica scheda")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla", role: .cancel) {
                        if hasChanges { confirmDiscard = true } else { cancel() }
                    }
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    if mode == .markdown {
                        Button("Inserisci tabella esercizi", systemImage: "tablecells", action: insertTable)
                            .accessibilityIdentifier("insert-exercise-table")
                    }
                    Button(role: .confirm, action: commit) {
                        Label("Salva scheda", systemImage: "checkmark").labelStyle(.iconOnly)
                    }
                    .disabled(source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Eliminare le modifiche?", isPresented: $confirmDiscard) {
                Button("Elimina modifiche", role: .destructive, action: cancel)
                Button("Continua a modificare", role: .cancel) {}
            }
            .alert("Scheda", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private var hasChanges: Bool {
        source != (sheet?.markdown ?? "") || WorkoutDay(date) != (sheet?.startDay ?? WorkoutDay(.now))
    }

    private func insertTable() {
        if !source.isEmpty {
            source += source.hasSuffix("\n") ? "\n" : "\n\n"
        }
        source += """
        | Esercizio | Serie | Ripetizioni | Peso (kg) | Recupero (s) |
        | --- | ---: | ---: | ---: | ---: |
        |  |  |  |  |  |

        """
        writing = true
    }

    private func commit() {
        do {
            let result = try store.save(id: sheet?.id, startDay: WorkoutDay(date), markdown: source)
            saved(result.id)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
