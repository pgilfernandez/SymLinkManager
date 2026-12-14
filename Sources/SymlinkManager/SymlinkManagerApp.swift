import SwiftUI
import AppKit
import SymlinkCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct SymlinkManagerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @StateObject private var store = LinkStore()

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .environment(\.layoutDirection, AppLanguage.current == "ar" ? .rightToLeft : .leftToRight)
                .frame(minWidth: 850, minHeight: 480)
        }
    }
}

@MainActor
final class LinkStore: ObservableObject {
    @Published var links: [SymbolicLink] = []
    @Published var scanning = false
    @Published var status = ""
    @Published var error: String?
    private var scanTask: Task<Void, Never>?

    private let registry = LinkRegistry()

    init() {
        links = registry.load()
        updateStatus()
    }

    private func updateStatus() {
        status = links.isEmpty ? L("Create a link, add an existing one or scan your home folder.") : L("Available links: %@", links.count)
    }

    func register(_ link: SymbolicLink, name: String, createdByApp: Bool = false) {
        registry.save(link, name: name, createdByApp: createdByApp)
        links = registry.load(merging: links.filter { $0.id != link.id } + [link])
        updateStatus()
    }

    func scan(includeLibrary: Bool) {
        guard !scanning else { return }
        scanning = true
        status = L("Scanning %@…", FileManager.default.homeDirectoryForCurrentUser.path)
        let home = FileManager.default.homeDirectoryForCurrentUser
        let worker = Task.detached(priority: .userInitiated) {
            SymlinkService.scan(home: home, includeLibrary: includeLibrary)
        }
        scanTask = Task {
            let result = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
            links = registry.load(merging: result.links)
            scanning = false
            status = L("Links: %@ · Inaccessible paths: %@", links.count, result.inaccessiblePaths.count)
                + (result.cancelled ? " · " + L("Scan canceled (partial results)") : "")
                + (result.inaccessiblePaths.isEmpty ? "" : ". " + L("Check macOS privacy permissions for missing results."))
        }
    }

    func cancel() { scanTask?.cancel() }

    func refresh() {
        links = registry.load(merging: links.compactMap { try? SymlinkService.inspect($0.url) })
        updateStatus()
    }

    func remove(_ link: SymbolicLink) {
        do {
            try SymlinkService.remove(link.url)
            registry.forget(link)
            links.removeAll { $0.id == link.id }
            updateStatus()
        } catch { self.error = error.localizedDescription }
    }
}

struct ContentView: View {
    @ObservedObject var store: LinkStore
    @State private var includeLibrary = false
    @State private var onlyCreated = false
    @State private var query = ""
    @State private var selection: String?
    @State private var sortOrder: [KeyPathComparator<SymbolicLink>] = []
    @State private var creating = false
    @State private var editing: SymbolicLink?
    @State private var label = ""

    private func editName(_ link: SymbolicLink) {
        label = store.links.first { $0.id == link.id }?.name ?? ""
        editing = link
    }

    @State private var pendingDeletion: SymbolicLink?
    private var selected: SymbolicLink? { store.links.first { $0.id == selection } }
    private var filtered: [SymbolicLink] {
        let terms = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let matches = terms.isEmpty && !onlyCreated ? store.links : store.links.filter { link in
            guard !onlyCreated || link.createdByApp else { return false }
            let path = link.url.path
            return terms.allSatisfy { term in
                link.name.localizedCaseInsensitiveContains(term)
                    || path.localizedCaseInsensitiveContains(term)
                    || link.destination.localizedCaseInsensitiveContains(term)
            }
        }
        return sortOrder.isEmpty ? matches : matches.sorted(using: sortOrder)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { store.scan(includeLibrary: includeLibrary) } label: {
                    Label(L("Scan Home Folder"), systemImage: "magnifyingglass")
                }
                    .disabled(store.scanning)
                    .help(L("Find links in your home folder, including hidden ones."))
                Button(L("Add Existing Link…")) {
                    let panel = NSOpenPanel()
                    panel.resolvesAliases = false
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = true
                    panel.showsHiddenFiles = true
                    guard panel.runModal() == .OK, let url = panel.url else { return }
                    do {
                        let link = try SymlinkService.inspect(url)
                        editName(link)
                    } catch { store.error = L("Choose an accessible symbolic link.") }
                }.disabled(store.scanning)
                    .help(L("Save an existing link to the list."))
                Toggle(L("Include ~/Library"), isOn: $includeLibrary).disabled(store.scanning)
                    .help(L("Include the user Library in the next scan."))
                if store.scanning {
                    ProgressView().controlSize(.small)
                    Button(L("Cancel")) { store.cancel() }
                        .help(L("Stop scanning and show partial results."))
                }
                Spacer()
            }
            Table(filtered, selection: $selection, sortOrder: $sortOrder) {
                TableColumn(L("Link Name"), value: \.name) { link in
                    HStack {
                        Circle().fill(link.destinationExists ? Color.green : Color.red).frame(width: 9, height: 9)
                            .accessibilityLabel(link.destinationExists ? L("Target exists") : L("Broken or inaccessible"))
                        Text(link.name)
                    }
                    .help(link.destinationExists ? L("Target exists") : L("Broken or inaccessible"))
                }.width(min: 180, ideal: 220)
                TableColumn(L("Link Path"), value: \.url.path) { link in Text(link.url.path).help(link.url.path) }
                TableColumn(L("Target Path"), value: \.destination) { link in Text(link.destination).help(link.destination) }
            }
            HStack {
                Toggle(L("Created by this app only"), isOn: $onlyCreated)
                    .toggleStyle(.checkbox)
                    .onChange(of: onlyCreated) { _ in selection = nil }
                    .help(L("Older versions did not track link origins."))
                Divider().frame(height: 14)
                Label(L("Target exists"), systemImage: "circle.fill").foregroundStyle(.green)
                Label(L("Broken or inaccessible"), systemImage: "circle.fill").foregroundStyle(.red)
                Spacer()
                Button(L("Check Targets")) { store.refresh() }.disabled(store.scanning)
                    .help(L("Refresh link status without scanning again."))
            }.font(.caption)
            Text(store.status).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
        }
        .padding()
        .searchable(text: $query, prompt: L("Filter by name or path"))
        .navigationTitle("SymlinkManager")
        .toolbar {
            Button {
                if let selected { editName(selected) }
            } label: { Label(L("Save As…"), systemImage: "pencil") }
            .help(L("Edit and remember the display name."))
            .disabled(selected == nil || store.scanning)
            Button { creating = true } label: { Label(L("New Link"), systemImage: "plus") }.disabled(store.scanning)
                .help(L("Create a symbolic link or link two existing folders."))
            Button {
                if let selected { NSWorkspace.shared.activateFileViewerSelecting([selected.url]) }
            } label: { Label(L("Show in Finder"), systemImage: "folder") }.disabled(selected == nil)
                .help(L("Show the selected link in Finder."))
            Button {
                pendingDeletion = selected
            } label: { Label(L("Delete Link"), systemImage: "trash") }.disabled(selected == nil || store.scanning)
                .help(L("Ask before deleting only the link and keeping the target."))
        }
        .sheet(isPresented: $creating) {
            CreateLinkView { link, name in
                store.register(link, name: name, createdByApp: true)
                query = ""
                selection = link.id
            }
        }
        .alert(L("Save Link to List"), isPresented: Binding(
            get: { editing != nil }, set: { if !$0 { editing = nil } }
        ), presenting: editing) { link in
            TextField(L("Optional name"), text: $label)
            Button(L("Cancel"), role: .cancel) {}
                .help(L("Discard name changes."))
            Button(L("Save")) {
                store.register(link, name: label)
                if !link.createdByApp { onlyCreated = false }
                query = ""
                selection = link.id
            }
                .help(L("Remember the link and its name on launch."))
        } message: { link in
            Text(L("Only the table name changes. Leave blank to use the target name.") + "\n" + link.url.path)
        }
        .alert(L("Operation failed"), isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button(L("OK")) { store.error = nil }
                .help(L("Close the error message."))
        } message: { Text(store.error ?? "") }
        .alert(L("Delete symbolic link?"), isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })) {
            Button(L("Cancel"), role: .cancel) { pendingDeletion = nil }
                .help(L("Keep the link."))
            Button(L("Delete Link"), role: .destructive) {
                if let link = pendingDeletion { store.remove(link) }
                pendingDeletion = nil
            }
                .help(L("Delete only the link without moving it to the Trash."))
        } message: {
            Text(L("Only %@ will be deleted. The target will be kept.", pendingDeletion?.url.path ?? ""))
        }
    }
}
