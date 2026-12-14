import SwiftUI
import UIKit

struct RecordsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selected: Set<UUID> = []
    @State private var search = ""
    @State private var editing: Note?
    @State private var confirmDelete = false
    @State private var copied = false
    private var filtered: [Note] {
        model.notes.filter { search.isEmpty || $0.transcript.localizedCaseInsensitiveContains(search) || ($0.translation?.localizedCaseInsensitiveContains(search) ?? false) }
    }
    private var groups: [(Date, [Note])] {
        Dictionary(grouping: filtered) { Calendar.current.startOfDay(for: $0.createdAt) }
            .sorted { $0.key > $1.key }.map { ($0.key, $0.value) }
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(model.notes.count) notes · On this iPhone").font(.caption).foregroundStyle(Palette.muted)
                Spacer()
                Button(selected.count == filtered.count && !selected.isEmpty ? "Deselect all" : "Select all") {
                    selected = selected.count == filtered.count ? [] : Set(filtered.map(\.id))
                }.font(.caption).disabled(filtered.isEmpty)
            }.padding(.horizontal, 20).padding(.vertical, 12)
            if !selected.isEmpty {
                HStack {
                    Button { copySelected() } label: { Label("Copy \(selected.count)", systemImage: copied ? "checkmark" : "doc.on.doc") }
                    Spacer()
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
                }.font(.subheadline).padding(.horizontal, 20).padding(.bottom, 12)
            }
            if !model.deleted.isEmpty {
                HStack {
                    Text("\(model.deleted.count) deleted").font(.caption)
                    Spacer(); Button("Undo") { model.undoDelete() }.font(.caption.weight(.semibold))
                }.padding(12).background(Palette.accent.opacity(0.12)).padding(.horizontal, 20)
            }
            if filtered.isEmpty {
                ContentUnavailableView(search.isEmpty ? "A home for your thoughts" : "No matching notes",
                    systemImage: "text.book.closed", description: Text(search.isEmpty ? "Save a recording here, or dictate with the Wispr Note keyboard." : "Try another word."))
            } else {
                List {
                    ForEach(groups, id: \.0) { day, notes in
                        Section(day.formatted(date: .abbreviated, time: .omitted)) {
                            ForEach(notes) { note in
                                HStack(alignment: .top, spacing: 12) {
                                    Button { toggle(note.id) } label: {
                                        Image(systemName: selected.contains(note.id) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(selected.contains(note.id) ? Palette.accent : Palette.muted)
                                            .frame(width: 28, height: 44)
                                    }.buttonStyle(.borderless).accessibilityLabel("Select note")
                                    Button { editing = note } label: {
                                        VStack(alignment: .leading, spacing: 9) {
                                            Text(note.transcript).font(.body).foregroundStyle(.primary).lineLimit(4)
                                            if let translation = note.translation {
                                                Text(translation).font(.subheadline).foregroundStyle(Palette.muted).lineLimit(2)
                                            }
                                            HStack(spacing: 8) {
                                                Text(note.createdAt, style: .time)
                                                if note.fromKeyboard { Label("Keyboard", systemImage: "keyboard") }
                                                if note.translation != nil { Text("Translated") }
                                            }.font(.caption2).foregroundStyle(Palette.muted)
                                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                                    }.buttonStyle(.plain)
                                }.listRowBackground(Palette.panel)
                            }
                        }
                    }
                }.scrollContentBackground(.hidden)
            }
        }.background(Palette.background).navigationTitle("Records").navigationBarTitleDisplayMode(.large)
            .searchable(text: $search, prompt: "Search your notes")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Copy all") {
                        UIPasteboard.general.string = filtered.map(\.displayText).joined(separator: "\n\n")
                    }.disabled(filtered.isEmpty)
                }
            }
            .sheet(item: $editing) { note in NoteEditor(note: note) { model.updateNote($0) } }
            .confirmationDialog("Delete \(selected.count) notes?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete notes", role: .destructive) { model.removeNotes(selected); selected = [] }
            } message: { Text("You can undo this while the app stays open.") }
    }
    private func toggle(_ id: UUID) { copied = false; if selected.contains(id) { selected.remove(id) } else { selected.insert(id) } }
    private func copySelected() {
        UIPasteboard.general.string = model.notes.filter { selected.contains($0.id) }.map(\.displayText).joined(separator: "\n\n")
        copied = true
    }
}

private struct NoteEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var note: Note
    let save: (Note) -> Void
    var body: some View {
        NavigationStack {
            Form {
                Section("Transcript") { TextEditor(text: $note.transcript).frame(minHeight: 220) }
                if note.translation != nil {
                    Section(note.direction?.label ?? "Translation") {
                        TextEditor(text: Binding(get: { note.translation ?? "" }, set: { note.translation = $0 })).frame(minHeight: 160)
                    }
                }
                Section { ShareLink(item: note.displayText) { Label("Share note", systemImage: "square.and.arrow.up") } }
            }.navigationTitle("Note").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Save") { save(note); dismiss() }.disabled(note.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
                }
        }.tint(Palette.accent)
    }
}

