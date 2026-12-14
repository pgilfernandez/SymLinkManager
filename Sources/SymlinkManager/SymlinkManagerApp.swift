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

    var body: some Scene {
        WindowGroup {
            ContentView()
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
            links = result.links
            scanning = false
            status = "\(links.count) enlaces · \(result.inaccessiblePaths.count) rutas no accesibles"
                + (result.cancelled ? " · Escaneo cancelado (resultados parciales)" : "")
                + (result.inaccessiblePaths.isEmpty ? "" : ". Revisa los permisos de privacidad de macOS si faltan resultados.")
        }
    }

    func cancel() { scanTask?.cancel() }

    func refresh() {
        links = links.compactMap { try? SymlinkService.inspect($0.url) }
    }

    func remove(_ link: SymbolicLink) {
        do {
            try SymlinkService.remove(link.url)
            links.removeAll { $0.id == link.id }
        } catch { self.error = error.localizedDescription }
    }
}

struct ContentView: View {
    @StateObject private var store = LinkStore()
    @State private var includeLibrary = false
    @State private var query = ""
    @State private var selection: String?
    @State private var creating = false
    @State private var pendingDeletion: SymbolicLink?
    private var selected: SymbolicLink? { store.links.first { $0.id == selection } }
    private var filtered: [SymbolicLink] {
        store.links.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { store.scan(includeLibrary: includeLibrary) } label: {
                    Label("Escanear carpeta de usuario", systemImage: "magnifyingglass")
                }
                    .disabled(store.scanning)
                Toggle("Incluir ~/Library", isOn: $includeLibrary).disabled(store.scanning)
                if store.scanning {
                    ProgressView().controlSize(.small)
                    Button("Cancelar") { store.cancel() }
                }
                Spacer()
            }
            Table(filtered, selection: $selection) {
                TableColumn("Nombre del enlace") { link in
                    HStack {
                        Circle().fill(link.destinationExists ? Color.green : Color.red).frame(width: 9, height: 9)
                            .accessibilityLabel(link.destinationExists ? "Destino existente" : "Destino roto o inaccesible")
                        Text(link.name)
                    }
                    .help(link.destinationExists ? "El destino existe" : "El destino está roto o no es accesible")
                }.width(min: 180, ideal: 220)
                TableColumn("Ruta del enlace") { link in Text(link.url.path).help(link.url.path) }
                TableColumn("Ruta de destino") { link in Text(link.destination).help(link.destination) }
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
        .searchable(text: $query, prompt: "Filtrar por nombre")
        .navigationTitle("SymlinkManager")
        .toolbar {
            Button { creating = true } label: { Label("Nuevo enlace", systemImage: "plus") }.disabled(store.scanning)
            Button {
                if let selected { NSWorkspace.shared.activateFileViewerSelecting([selected.url]) }
            } label: { Label("Revelar en Finder", systemImage: "folder") }.disabled(selected == nil)
            Button {
                pendingDeletion = selected
            } label: { Label("Eliminar enlace", systemImage: "trash") }.disabled(selected == nil || store.scanning)
        }
        .sheet(isPresented: $creating) {
            CreateLinkView { link in
                store.links.removeAll { $0.id == link.id }
                store.links.append(link)
                selection = link.id
            }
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
