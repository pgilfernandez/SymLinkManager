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
                .frame(minWidth: 850, minHeight: 480)
        }
    }
}

@MainActor
final class LinkStore: ObservableObject {
    @Published var links: [SymbolicLink] = []
    @Published var scanning = false
    @Published var status = "Escanea tu carpeta de usuario para encontrar enlaces simbólicos."
    @Published var error: String?
    private var scanTask: Task<Void, Never>?

    private let registry = LinkRegistry()

    init() {
        links = registry.load()
        updateStatus()
    }

    private func updateStatus() {
        status = links.isEmpty ? "Crea un enlace, añade uno existente o escanea tu carpeta de usuario." : "Enlaces disponibles: \(links.count)"
    }

    func register(_ link: SymbolicLink, name: String) {
        registry.save(link, name: name)
        links = registry.load(merging: links.filter { $0.id != link.id } + [link])
        updateStatus()
    }

    func scan(includeLibrary: Bool) {
        guard !scanning else { return }
        scanning = true
        status = "Escaneando \(FileManager.default.homeDirectoryForCurrentUser.path)…"
        let home = FileManager.default.homeDirectoryForCurrentUser
        let worker = Task.detached(priority: .userInitiated) {
            SymlinkService.scan(home: home, includeLibrary: includeLibrary)
        }
        scanTask = Task {
            let result = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
            links = registry.load(merging: result.links)
            scanning = false
            status = "\(links.count) enlaces · \(result.inaccessiblePaths.count) rutas no accesibles"
                + (result.cancelled ? " · Escaneo cancelado (resultados parciales)" : "")
                + (result.inaccessiblePaths.isEmpty ? "" : ". Revisa los permisos de privacidad de macOS si faltan resultados.")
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
        let matches = terms.isEmpty ? store.links : store.links.filter { link in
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
                    Label("Escanear carpeta de usuario", systemImage: "magnifyingglass")
                }
                    .disabled(store.scanning)
                Button("Añadir enlace existente…") {
                    let panel = NSOpenPanel()
                    panel.resolvesAliases = false
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = true
                    panel.showsHiddenFiles = true
                    guard panel.runModal() == .OK, let url = panel.url else { return }
                    do {
                        let link = try SymlinkService.inspect(url)
                        editName(link)
                    } catch { store.error = "Selecciona un enlace simbólico accesible." }
                }.disabled(store.scanning)
                Toggle("Incluir ~/Library", isOn: $includeLibrary).disabled(store.scanning)
                if store.scanning {
                    ProgressView().controlSize(.small)
                    Button("Cancelar") { store.cancel() }
                }
                Spacer()
            }
            Table(filtered, selection: $selection, sortOrder: $sortOrder) {
                TableColumn("Nombre del enlace", value: \.name) { link in
                    HStack {
                        Circle().fill(link.destinationExists ? Color.green : Color.red).frame(width: 9, height: 9)
                            .accessibilityLabel(link.destinationExists ? "Destino existente" : "Destino roto o inaccesible")
                        Text(link.name)
                    }
                    .help(link.destinationExists ? "El destino existe" : "El destino está roto o no es accesible")
                }.width(min: 180, ideal: 220)
                TableColumn("Ruta del enlace", value: \.url.path) { link in Text(link.url.path).help(link.url.path) }
                TableColumn("Ruta de destino", value: \.destination) { link in Text(link.destination).help(link.destination) }
            }
            HStack {
                Label("Destino existente", systemImage: "circle.fill").foregroundStyle(.green)
                Label("Roto o inaccesible", systemImage: "circle.fill").foregroundStyle(.red)
                Spacer()
                Button("Comprobar destinos") { store.refresh() }.disabled(store.scanning)
            }.font(.caption)
            Text(store.status).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
        }
        .padding()
        .searchable(text: $query, prompt: "Filtrar por nombre o ruta")
        .navigationTitle("SymlinkManager")
        .toolbar {
            Button {
                if let selected { editName(selected) }
            } label: { Label("Guardar con nombre…", systemImage: "pencil") }
            .help("Cambiar el nombre en la tabla y recordar al abrir")
            .disabled(selected == nil || store.scanning)
            Button { creating = true } label: { Label("Nuevo enlace", systemImage: "plus") }.disabled(store.scanning)
            Button {
                if let selected { NSWorkspace.shared.activateFileViewerSelecting([selected.url]) }
            } label: { Label("Revelar en Finder", systemImage: "folder") }.disabled(selected == nil)
            Button {
                pendingDeletion = selected
            } label: { Label("Eliminar enlace", systemImage: "trash") }.disabled(selected == nil || store.scanning)
        }
        .sheet(isPresented: $creating) {
            CreateLinkView { link, name in
                store.register(link, name: name)
                query = ""
                selection = link.id
            }
        }
        .alert("Guardar enlace en la lista", isPresented: Binding(
            get: { editing != nil }, set: { if !$0 { editing = nil } }
        ), presenting: editing) { link in
            TextField("Nombre opcional", text: $label)
            Button("Cancelar", role: .cancel) {}
            Button("Guardar") {
                store.register(link, name: label)
                query = ""
                selection = link.id
            }
        } message: { link in
            Text("El nombre solo cambia en la tabla. Si lo dejas vacío, se usará el del destino.\n" + link.url.path)
        }
        .alert("No se pudo completar la operación", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("Aceptar") { store.error = nil }
        } message: { Text(store.error ?? "") }
        .alert("¿Eliminar el enlace simbólico?", isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })) {
            Button("Cancelar", role: .cancel) { pendingDeletion = nil }
            Button("Eliminar enlace", role: .destructive) {
                if let link = pendingDeletion { store.remove(link) }
                pendingDeletion = nil
            }
        } message: {
            Text("Se eliminará únicamente \(pendingDeletion?.url.path ?? ""). El destino se conservará.")
        }
    }
}
