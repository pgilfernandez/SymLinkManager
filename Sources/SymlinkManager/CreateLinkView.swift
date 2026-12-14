import SwiftUI
import AppKit
import SymlinkCore

struct CreateLinkView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var directory: URL?
    @State private var target: URL?
    @State private var error: String?
    let onCreated: (SymbolicLink) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Nuevo enlace simbólico").font(.title2)
            Form {
                TextField("Nombre del enlace", text: $name)
                HStack {
                    Text("Carpeta del enlace")
                    Spacer()
                    Button("Seleccionar…") { directory = choose(directoryOnly: true) ?? directory }
                }
                Text(directory?.path ?? "Sin seleccionar").foregroundStyle(.secondary).textSelection(.enabled)
                HStack {
                    Text("Destino (archivo o carpeta)")
                    Spacer()
                    Button("Seleccionar…") {
                        if let chosen = choose(directoryOnly: false) {
                            target = chosen
                            if name.isEmpty { name = chosen.lastPathComponent }
                        }
                    }
                }
                Text(target?.path ?? "Sin seleccionar").foregroundStyle(.secondary).textSelection(.enabled)
            }
            if let error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Crear enlace") { create() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.isEmpty || directory == nil || target == nil)
            }
        }.padding(24).frame(width: 560)
    }

    private func choose(directoryOnly: Bool) -> URL? {
        let panel = NSOpenPanel()
        panel.title = directoryOnly ? "Selecciona la carpeta del enlace" : "Selecciona el destino"
        panel.canChooseDirectories = true
        panel.canChooseFiles = !directoryOnly
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.resolvesAliases = false
        panel.prompt = "Seleccionar"
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func create() {
        guard let directory, let target else { return }
        do {
            let link = try SymlinkService.create(name: name, directory: directory, target: target)
            onCreated(link)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
