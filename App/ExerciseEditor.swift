import SwiftUI

struct ExerciseEditor: View {
    let selection: ExerciseSelection
    let save: (ExerciseValues, Bool) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var sets: String
    @State private var reps: String
    @State private var weight: String
    @State private var recovery: String
    @State private var updateMatches = false
    @State private var error: String?

    init(selection: ExerciseSelection, save: @escaping (ExerciseValues, Bool) throws -> Void) {
        self.selection = selection
        self.save = save
        let values = selection.exercise.values
        _sets = State(initialValue: String(values.sets))
        _reps = State(initialValue: values.reps.interval.text)
        _weight = State(initialValue: values.weight.map(ExerciseValues.displayWeight) ?? "")
        _recovery = State(initialValue: values.recovery.map(String.init) ?? "")
    }

    private var values: ExerciseValues? {
        guard let setCount = ExerciseValues.count(sets), let repetitions = ExerciseInterval.parse(reps)
        else { return nil }
        let kg = ExerciseValues.parseWeight(weight)
        let seconds = ExerciseValues.count(recovery, minimum: 0)
        guard kg != nil || weight.trimmingCharacters(in: .whitespaces).isEmpty,
              seconds != nil || recovery.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let prescription = ExerciseRepetitions(interval: repetitions, perSide: selection.exercise.values.reps.perSide)
        return ExerciseValues(sets: setCount, reps: prescription, weight: kg, recovery: seconds)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    countRow("Serie", input: $sets)
                    repetitionsRow
                    weightRow
                    countRow("Recupero (s)", input: $recovery, minimum: 0, step: 5, identifier: "exercise-recovery")
                } header: {
                    Text(selection.exercise.name)
                } footer: {
                    Text("Per un intervallo di ripetizioni usa il trattino, ad esempio 8–12.")
                }
                if !selection.matches.isEmpty {
                    Section {
                        Button {
                            updateMatches.toggle()
                        } label: {
                            Label(
                                selection.matches.count == 1 ? "Aggiorna anche l’altra riga uguale" : "Aggiorna anche le altre \(selection.matches.count) righe uguali",
                                systemImage: updateMatches ? "checkmark.square.fill" : "square"
                            )
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(updateMatches ? [.isSelected] : [])
                        .accessibilityValue(updateMatches ? "Sì" : "No")
                        .accessibilityIdentifier("update-duplicates")
                    }
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .formStyle(.grouped)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Modifica esercizio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva", role: .confirm, action: commit).disabled(values == nil)
                }
            }
        }
        .presentationDetents([.fraction(selection.matches.isEmpty ? 0.65 : 0.76), .large])
        .presentationContentInteraction(.scrolls)
        .presentationDragIndicator(.visible)
    }

    private func countRow(_ title: String, input: Binding<String>, minimum: Int = 1, step: Int = 1,
                          identifier: String = "exercise-sets") -> some View {
        let count = ExerciseValues.count(input.wrappedValue, minimum: minimum)
        let previous = count.map { max(minimum, $0 - step) }
        let next = count.flatMap { $0 <= Int.max - step ? $0 + step : nil }
        let adjustment = step == 1 ? "" : " di \(step) secondi"
        return HStack(spacing: 8) {
            Text(title)
            Spacer(minLength: 0)
            TextField("–", text: input)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .font(.body.monospacedDigit())
                .frame(maxWidth: 65)
                .accessibilityLabel(title)
                .accessibilityIdentifier(identifier)
            stepButton("chevron.down", label: "Diminuisci \(title.lowercased())\(adjustment)", enabled: (count ?? minimum) > minimum) {
                if let previous { input.wrappedValue = String(previous) }
            }
            stepButton("chevron.up", label: "Aumenta \(title.lowercased())\(adjustment)", enabled: next != nil || input.wrappedValue.isEmpty) {
                input.wrappedValue = String(next ?? max(minimum, step))
            }
        }
    }

    private var weightRow: some View {
        let kg = ExerciseValues.parseWeight(weight)
        let next = kg.map { $0 + 1 }
        return HStack(spacing: 8) {
            Text("Peso (kg)")
            Spacer(minLength: 0)
            TextField("–", text: $weight)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.body.monospacedDigit())
                .frame(maxWidth: 82)
                .accessibilityLabel("Peso in chilogrammi")
                .accessibilityIdentifier("exercise-weight")
            stepButton("chevron.down", label: "Diminuisci il peso di 1 kg", enabled: (kg ?? 0) > 0) {
                if let kg { weight = ExerciseValues.displayWeight(max(0, kg - 1)) }
            }
            stepButton("chevron.up", label: "Aumenta il peso di 1 kg", enabled: weight.trimmingCharacters(in: .whitespaces).isEmpty || (next.map { !$0.isNaN && $0 != kg } ?? false)) {
                weight = ExerciseValues.displayWeight(next ?? 1)
            }
        }
    }

    private var repetitionsRow: some View {
        let interval = ExerciseInterval.parse(reps)
        let previous = interval?.shifted(by: -1, minimum: 1)
        let next = interval?.shifted(by: 1, minimum: 1)
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ripetizioni")
                if selection.exercise.values.reps.perSide {
                    Text("Per lato").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            TextField("–", text: $reps)
                .keyboardType(.numbersAndPunctuation)
                .multilineTextAlignment(.trailing)
                .font(.body.monospacedDigit())
                .frame(maxWidth: 82)
                .accessibilityLabel("Ripetizioni")
                .accessibilityIdentifier("exercise-reps")
            stepButton("chevron.down", label: "Diminuisci ripetizioni", enabled: previous != nil) {
                if let previous { reps = previous.text }
            }
            stepButton("chevron.up", label: "Aumenta ripetizioni", enabled: next != nil || reps.isEmpty) {
                reps = next?.text ?? "1"
            }
        }
    }

    private func stepButton(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold)).frame(width: 44, height: 44)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(label)
        .disabled(!enabled)
    }

    private func commit() {
        guard let values else { return }
        do {
            try save(values, updateMatches)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
