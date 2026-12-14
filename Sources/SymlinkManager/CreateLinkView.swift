import SwiftUI
import AppKit
import SymlinkCore

struct CreateLinkView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var directory: URL?
    @State private var target: URL?
    @State private var error: String?
    @State private var existing = false
    @State private var plan: FolderLink?
    let onCreated: (SymbolicLink, String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Nuevo enlace simbólico").font(.title2)
            Picker("Modalidad", selection: $existing) {
                Text("Enlace nuevo").tag(false)
                Text("Vincular carpetas existentes").tag(true)
            }.pickerStyle(.segmented).labelsHidden()
            .onChange(of: existing) { _ in
                name = ""
                directory = nil
                target = nil
                error = nil
                plan = nil
            }
            if let plan {
                Text("Al abrir esta ruta accederás a la carpeta original").bold()
                Text(plan.link.path + " → " + plan.original.path)
                Label("Eliminación permanente", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red).bold()
                Text("Se eliminará todo el contenido de esta carpeta, incluidas las subcarpetas y los archivos ocultos. No habrá copia de seguridad ni se usará la Papelera.")
                Text(plan.link.path).bold().textSelection(.enabled)
                Text("Elementos en el primer nivel (\(plan.contents.count))")
                if !plan.contents.isEmpty {
                    ScrollView {
                        Text(plan.contents.joined(separator: "\n")).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 90)
                }
            } else if existing {
                TextField("Nombre en la tabla (opcional)", text: $name,
                          prompt: Text(target?.lastPathComponent ?? "Nombre de la carpeta original"))
                    .textFieldStyle(.roundedBorder)
                Text("El nombre solo cambia cómo se muestra el enlace en la tabla.").font(.caption)
                folder("Carpeta original · conserva los archivos activos", $target)
                folder("Carpeta que se sustituirá por un enlace", $directory)
                Text("Ambas rutas abrirán la carpeta original. Revisa qué se eliminará antes de confirmar.").foregroundStyle(.secondary)
            } else {
                Form {
                    TextField("Nombre del enlace (opcional)", text: $name, prompt: Text(target?.lastPathComponent ?? "Nombre del destino"))
                    HStack {
                        Text("Carpeta del enlace")
                        Spacer()
                        Button("Seleccionar…") { directory = choose(directoryOnly: true) ?? directory }
                            .help("Elegir dónde se creará el nuevo enlace.")
                    }
                    Text(directory?.path ?? "Sin seleccionar").foregroundStyle(.secondary).textSelection(.enabled)
                    HStack {
                        Text("Destino (archivo o carpeta)")
                        Spacer()
                        Button("Seleccionar…") {
                            if let chosen = choose(directoryOnly: false) {
                                target = chosen
                            }
                        }
                            .help("Elegir el archivo o la carpeta que abrirá el enlace.")
                    }
                    Text(target?.path ?? "Sin seleccionar").foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            if let error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                    .help("Cerrar el formulario sin crear el enlace.")
                if plan != nil {
                    Button("Volver") { plan = nil; error = nil }
                        .help("Cambiar las carpetas o el nombre antes de vincular.")
                    Button("Eliminar contenido y vincular", role: .destructive) { create() }
                        .help("Borrar definitivamente el contenido de la segunda carpeta y sustituirla por un enlace.")
                } else {
                    Button(existing ? "Revisar cambios…" : "Crear enlace") { create() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(directory == nil || target == nil)
                        .help(existing ? "Ver qué se eliminará antes de confirmar." : "Crear el enlace en la carpeta elegida sin sobrescribir archivos.")
                }
            }
        }.padding(24).frame(width: 560)
    }

    private func folder(_ title: String, _ path: Binding<URL?>) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title).bold()
                Spacer()
                Button("Seleccionar…") {
                    if let url = choose(directoryOnly: true) {
                        path.wrappedValue = url
                        error = nil
                    }
                }
                    .help("Seleccionar: " + title)
            }
            Text(path.wrappedValue?.path ?? "Sin seleccionar").foregroundStyle(.secondary)
        }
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
            error = nil
            let link: SymbolicLink
            if existing {
                guard let plan else {
                    self.plan = try FolderLink(original: target, link: directory)
                    return
                }
                let result = try plan.apply()
                link = result.link
                if let warning = result.warning {
                    let alert = NSAlert()
                    alert.messageText = "Eliminación incompleta"
                    alert.informativeText = warning
                    alert.runModal()
                }
            } else {
                link = try SymlinkService.create(name: name, directory: directory, target: target)
            }
            onCreated(link, name)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
