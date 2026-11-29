import SwiftUI

struct WatchListView: View {
    @EnvironmentObject var state: AppState
    @State private var editing: EditTarget?
    @State private var confirmDelete: Watch?
    // Mehrfachauswahl (lange drücken)
    @State private var editMode: EditMode = .inactive
    @State private var selection = Set<String>()
    @State private var confirmBulk = false

    struct EditTarget: Identifiable {
        let id = UUID()
        let watch: Watch?
    }

    private var selecting: Bool { editMode == .active }
    private var allSelected: Bool { !state.watches.isEmpty && selection.count == state.watches.count }

    var body: some View {
        NavigationStack {
            Group {
                if state.watches.isEmpty && !state.loading {
                    EmptyState { editing = EditTarget(watch: nil) }
                } else {
                    List(selection: $selection) {
                        ForEach(state.watches) { w in
                            WatchRow(watch: w)
                                .tag(w.id)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if selecting { toggle(w) } else { editing = EditTarget(watch: w) }
                                }
                                .onLongPressGesture(minimumDuration: 0.45) {
                                    guard !selecting else { return }
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    selection = [w.id]
                                    withAnimation { editMode = .active }
                                }
                                .swipeActions(edge: .trailing) {
                                    if !selecting {
                                        Button(role: .destructive) { confirmDelete = w } label: {
                                            Label("Löschen", systemImage: "trash")
                                        }
                                        Button { Task { await state.toggleActive(w) } } label: {
                                            Label(w.isActive ? "Pause" : "Start",
                                                  systemImage: w.isActive ? "pause.fill" : "play.fill")
                                        }
                                        .tint(w.isActive ? .orange : .green)
                                    }
                                }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .environment(\.editMode, $editMode)
                }
            }
            .refreshable { if !selecting { await state.refresh() } }
            .navigationTitle(selecting ? (selection.isEmpty ? "Auswählen" : "\(selection.count) ausgewählt") : "Suchaufträge")
            .navigationBarTitleDisplayMode(selecting ? .inline : .large)
            .toolbar {
                if selecting {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(allSelected ? "Keine" : "Alle") {
                            selection = allSelected ? [] : Set(state.watches.map(\.id))
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("Fertig") { endSelection() }.bold()
                    }
                } else {
                    ToolbarItem(placement: .primaryAction) {
                        Button { editing = EditTarget(watch: nil) } label: {
                            Image(systemName: "plus.circle.fill").font(.title3)
                        }
                    }
                    ToolbarItem(placement: .navigationBarLeading) {
                        if state.loading { ProgressView() }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if selecting {
                    Button(role: .destructive) { confirmBulk = true } label: {
                        Text(selection.isEmpty ? "Löschen"
                             : allSelected ? "Alle löschen (\(selection.count))" : "Löschen (\(selection.count))")
                            .bold()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundStyle(.white)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(selection.isEmpty ? Color.red.opacity(0.4) : Color.red))
                    }
                    .disabled(selection.isEmpty)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                }
            }
            .sheet(item: $editing) { target in
                WatchEditView(original: target.watch)
                    .environmentObject(state)
            }
            .confirmationDialog("Suchauftrag löschen?", isPresented: Binding(
                get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }
            ), titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    if let w = confirmDelete { Task { _ = await state.delete(w) } }
                }
            } message: {
                Text(confirmDelete?.name ?? "")
            }
            .confirmationDialog(allSelected ? "Alle Suchaufträge löschen?" : "\(selection.count) Suchaufträge löschen?",
                                isPresented: $confirmBulk, titleVisibility: .visible) {
                Button(allSelected ? "Alle löschen" : "Löschen", role: .destructive) {
                    let names = state.watches.filter { selection.contains($0.id) }.map(\.name)
                    Task {
                        if await state.deleteMany(names) { endSelection() }
                    }
                }
            } message: {
                Text(state.watches.filter { selection.contains($0.id) }.map(\.name).joined(separator: ", "))
            }
        }
    }

    private func toggle(_ w: Watch) {
        if selection.contains(w.id) { selection.remove(w.id) } else { selection.insert(w.id) }
    }

    private func endSelection() {
        withAnimation { editMode = .inactive }
        selection = []
    }
}

struct WatchRow: View {
    let watch: Watch

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(watch.isActive ? Color.green : Color.secondary.opacity(0.4))
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(watch.name).font(.headline)
                    if !watch.isActive {
                        Text("pausiert").font(.caption2.bold())
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(Color.secondary.opacity(0.15)))
                    }
                }
                Text(watch.query).font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(watch.sources, id: \.self) { s in
                        SourceChip(source: s)
                    }
                    Text(watch.priceLabel).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }
}

struct SourceChip: View {
    let source: String

    var body: some View {
        let isEbay = source == "ebay"
        Text(isEbay ? "eBay" : "Kleinanzeigen")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .foregroundStyle(isEbay ? Color.blue : Color.green)
            .background(Capsule().fill((isEbay ? Color.blue : Color.green).opacity(0.12)))
    }
}

private struct EmptyState: View {
    let add: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "binoculars").font(.system(size: 48)).foregroundStyle(.tint)
            Text("Noch keine Suchaufträge").font(.title3.bold())
            Text("Lege deinen ersten Auftrag an. Beim ersten Lauf werden vorhandene Angebote nur gemerkt, danach meldet der Watcher nur neue.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button(action: add) {
                Label("Suchauftrag anlegen", systemImage: "plus").bold()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
