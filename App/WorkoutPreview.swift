import Markdown
import SwiftUI

struct WorkoutPreview: View {
    struct CompactHeader {
        let sheet: WorkoutSheet
        let open: () -> Void
    }

    let markdown: String
    var titleIsShownAbove = false
    var compactHeader: CompactHeader?
    let save: (String) throws -> Void

    @State private var selection: ExerciseSelection?

    var body: some View {
        let parsed = WorkoutMarkdown(markdown)
        let compact = compactHeader != nil
        let showsTitle = titleIsShownAbove || compact
        let blocks = Array(parsed.document.children.dropFirst(showsTitle && parsed.titleIsHeading ? 1 : 0))
        let sections = blocks.enumerated().compactMap { index, block -> (id: Int, title: String)? in
            guard let heading = block as? Heading, heading.level == 2 else { return nil }
            return (index, heading.plainText)
        }
        ScrollViewReader { reader in
            VStack(alignment: .leading, spacing: compact ? 3 : 4) {
                if let compactHeader {
                    HStack(spacing: 6) {
                        Capsule().fill(.tint).frame(width: 3, height: 28).accessibilityHidden(true)
                        WorkoutSummary(sheet: compactHeader.sheet, current: true, compact: true)
                        HStack(spacing: 0) {
                            if sections.count > 1 {
                                sectionMenu(sections, scroll: reader, compact: true)
                            }
                            Button(action: compactHeader.open) {
                                Image(systemName: "arrow.up.right")
                                    .font(.subheadline.weight(.medium))
                                    .frame(width: 44, height: 44)
                                    .contentShape(.rect)
                            }
                            .accessibilityLabel("Apri la scheda in corso")
                        }
                    }
                    Divider()
                } else if sections.count > 1 {
                    sectionMenu(sections, scroll: reader, compact: false)
                }
                ScrollView {
                    if markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        ContentUnavailableView("Anteprima vuota", systemImage: "doc.text")
                    } else {
                        LazyVStack(alignment: .leading, spacing: compact ? 8 : 12) {
                            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                                MarkdownBlock(block: block, document: parsed,
                                              edit: { selection = parsed.select($0) }, compact: compact)
                                .id(index)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 2)
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .accessibilityIdentifier("workout-preview-content")
            }
        }
        .sheet(item: $selection) { selected in
            ExerciseEditor(selection: selected) { values, all in
                try save(selected.updatedSource(values, all: all))
            }
        }
    }

    private func sectionMenu(_ sections: [(id: Int, title: String)], scroll: ScrollViewProxy, compact: Bool) -> some View {
        Menu {
            ForEach(sections, id: \.id) { section in
                Button(section.title) { scroll.scrollTo(section.id, anchor: .top) }
            }
        } label: {
            Group {
                if compact {
                    Image(systemName: "list.bullet.indent").frame(width: 44, height: 44)
                } else {
                    Label("Vai alla sezione", systemImage: "list.bullet.indent")
                }
            }
            .font(.subheadline.weight(.medium))
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityLabel("Vai alla sezione")
        .accessibilityIdentifier("workout-sections")
    }
}

private struct MarkdownBlock: View {
    let block: any Markup
    let document: WorkoutMarkdown
    let edit: (EditableExercise) -> Void
    var compact = false
    var omittedListItem: Int?

    var body: some View {
        switch block {
        case let heading as Heading:
            Text(inline(heading.children))
                .font(heading.level == 1 ? .title2.bold() : heading.level == 2 ? .title3.bold() : .headline)
                .foregroundStyle(compact && heading.level == 2 ? Color.accentColor : Color.primary)
                .padding(.top, heading.level == 2 ? (compact ? 4 : 10) : 0)
                .accessibilityAddTraits(.isHeader)
        case let paragraph as Paragraph:
            Text(inline(paragraph.children)).font(.subheadline).lineSpacing(compact ? 1 : 3)
        case let table as Markdown.Table:
            tableView(table)
        case let ordered as OrderedList:
            list(ordered.children, start: ordered.startIndex)
        case let unordered as UnorderedList:
            list(unordered.children, start: nil)
        case let quote as BlockQuote:
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2).fill(.tint.opacity(0.35)).frame(width: 3)
                children(quote.children).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        case let code as CodeBlock:
            ScrollView(.horizontal) {
                Text(code.code).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                    .padding(10)
            }
            .background(.quaternary, in: .rect(cornerRadius: 10))
        case is ThematicBreak:
            Divider()
        default:
            SwiftUI.Text(block.format())
        }
    }

    private func inline(_ children: MarkupChildren) -> AttributedString {
        let source = children.map { child in
            child is LineBreak || child is SoftBreak ? "\n" : child.format()
        }.joined()
        return (try? AttributedString(markdown: source, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(source)
    }

    private func children(_ blocks: MarkupChildren) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, child in
                MarkdownBlock(block: child, document: document, edit: edit, compact: compact)
            }
        }
    }

    private func list(_ items: MarkupChildren, start: UInt?) -> some View {
        let entries = items.enumerated().filter { _, item in
            sourceLine(of: item) != omittedListItem || omittedListItem == nil
        }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(entries, id: \.offset) { index, item in
                if let exercise = document.exercise(for: item) {
                    exerciseRow(exercise)
                    exerciseNotes(item, omitting: exercise.metadataLine)
                    if index != entries.last?.offset { Divider() }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let checkbox = (item as? ListItem)?.checkbox {
                            Image(systemName: checkbox == .checked ? "checkmark.square" : "square").foregroundStyle(.secondary)
                        } else {
                            Text(start.map { "\($0 + UInt(index))." } ?? "•").foregroundStyle(.secondary)
                        }
                        children(item.children)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
    }

    private func exerciseNotes(_ item: any Markup, omitting line: Int?) -> some View {
        let notes = item.children.dropFirst().filter { child in
            guard let line, child is UnorderedList || child is OrderedList,
                  child.childCount == 1, let first = child.child(at: 0) else { return true }
            return sourceLine(of: first) != line
        }
        return ForEach(Array(notes.enumerated()), id: \.offset) { _, child in
            MarkdownBlock(block: child, document: document, edit: edit, compact: compact, omittedListItem: line)
                .foregroundStyle(.secondary)
                .padding(.leading, 10)
                .padding(.bottom, 6)
        }
    }

    private func sourceLine(of item: any Markup) -> Int? {
        (item.range?.lowerBound.line).map { $0 - 1 }
    }

    @ViewBuilder private func tableView(_ table: Markdown.Table) -> some View {
        let rows = Array(table.body.rows)
        if rows.contains(where: { document.exercise(for: $0) != nil }) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index != 0 { Divider() }
                    if let exercise = document.exercise(for: row) {
                        exerciseRow(exercise)
                    } else {
                        Text(row.cells.map(\.plainText).joined(separator: " · "))
                            .font(.subheadline)
                            .padding(.vertical, 10)
                    }
                }
            }
        } else {
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                    GridRow { tableCells(Array(table.head.cells)).font(.subheadline.bold()) }
                    Divider()
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        GridRow { tableCells(Array(row.cells)) }
                    }
                }
                .font(.subheadline)
            }
        }
    }

    private func tableCells(_ cells: [Markdown.Table.Cell]) -> some View {
        ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
            Text(inline(cell.children))
        }
    }

    private func exerciseRow(_ exercise: EditableExercise) -> some View {
        Button {
            edit(exercise)
        } label: {
            VStack(alignment: .leading, spacing: compact ? 3 : 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(exercise.name).font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { metrics(exercise.values) }
                        .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) { metrics(exercise.values) }
                }
                .font(.footnote.weight(.medium).monospacedDigit())
                if let detail = exercise.detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, compact ? 4 : 0)
            .frame(minHeight: 44)
            .padding(.vertical, compact ? 0 : 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(exercise.name)
        .accessibilityValue(exerciseDescription(exercise))
        .accessibilityHint("Modifica esercizio")
        .accessibilityIdentifier("exercise-row-\(exercise.id)")
    }

    @ViewBuilder private func metrics(_ values: ExerciseValues) -> some View {
        Text("\(values.sets) × \(values.reps.text)").foregroundStyle(.tint)
        if let weight = values.weight {
            Text("\(ExerciseValues.displayWeight(weight)) kg").foregroundStyle(.secondary)
        }
        if let recovery = values.recovery {
            Label("\(recovery) s", systemImage: "timer")
                .foregroundStyle(.secondary)
        }
    }

    private func exerciseDescription(_ exercise: EditableExercise) -> String {
        let values = exercise.values
        let side = values.reps.perSide ? " per lato" : ""
        var description = "\(values.sets) serie, \(values.reps.interval.text) ripetizioni" + side
        if let weight = values.weight { description += ", \(ExerciseValues.displayWeight(weight)) kg" }
        if let recovery = values.recovery { description += ", recupero \(recovery) secondi" }
        if let detail = exercise.detail { description += ", \(detail)" }
        return description
    }
}
