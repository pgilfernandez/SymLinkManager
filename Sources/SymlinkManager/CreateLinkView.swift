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
            Text(L("New Symbolic Link")).font(.title2)
            Picker(L("Mode"), selection: $existing) {
                Text(L("New Link")).tag(false)
                Text(L("Link Existing Folders")).tag(true)
            }.pickerStyle(.segmented).labelsHidden()
            .onChange(of: existing) { _ in
                name = ""
                directory = nil
                target = nil
                error = nil
                plan = nil
            }
            if let plan {
                Text(L("This path will open the original folder")).bold()
                Text(plan.link.path + " → " + plan.original.path)
                Label(L("Permanent deletion"), systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red).bold()
                Text(L("All contents, including subfolders and hidden files, will be permanently deleted without a backup or Trash recovery."))
                Text(plan.link.path).bold().textSelection(.enabled)
                Text(L("Top-level items (%@)", plan.contents.count))
                if !plan.contents.isEmpty {
                    ScrollView {
                        Text(plan.contents.joined(separator: "\n")).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 90)
                }
            } else if existing {
                TextField(L("Display name (optional)"), text: $name,
                          prompt: Text(target?.lastPathComponent ?? L("Original folder name")))
                    .textFieldStyle(.roundedBorder)
                Text(L("This name only affects the table.")).font(.caption)
                folder(L("Original folder · files to keep"), $target)
                folder(L("Folder to replace with a link"), $directory)
                Text(L("Both paths will open the original folder. Review deletions before confirming.")).foregroundStyle(.secondary)
            } else {
                Form {
                    TextField(L("Link name (optional)"), text: $name, prompt: Text(target?.lastPathComponent ?? L("Target name")))
                    HStack {
                        Text(L("Link folder"))
                        Spacer()
                        Button(L("Choose…")) { directory = choose(directoryOnly: true) ?? directory }
                            .help(L("Choose where to create the link."))
                    }
                    Text(directory?.path ?? L("Not selected")).foregroundStyle(.secondary).textSelection(.enabled)
                    HStack {
                        Text(L("Target (file or folder)"))
                        Spacer()
                        Button(L("Choose…")) {
                            if let chosen = choose(directoryOnly: false) {
                                target = chosen
                            }
                        }
                            .help(L("Choose the file or folder to open."))
                    }
                    Text(target?.path ?? L("Not selected")).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            if let error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                Spacer()
                Button(L("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                    .help(L("Close without creating a link."))
                if plan != nil {
                    Button(L("Back")) { plan = nil; error = nil }
                        .help(L("Change the folders or name."))
                    Button(L("Delete Contents and Link"), role: .destructive) { create() }
                        .help(L("Permanently delete the second folder’s contents and replace it with a link."))
                } else {
                    Button(existing ? L("Review Changes…") : L("Create Link")) { create() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(directory == nil || target == nil)
                        .help(existing ? L("Check what will be deleted.") : L("Create a link without overwriting files."))
                }
            }
        }.padding(24).frame(width: 620)
    }

    private func folder(_ title: String, _ path: Binding<URL?>) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title).bold()
                Spacer()
                Button(L("Choose…")) {
                    if let url = choose(directoryOnly: true) {
                        path.wrappedValue = url
                        error = nil
                    }
                }
                    .help(L("Choose %@", title))
            }
            Text(path.wrappedValue?.path ?? L("Not selected")).foregroundStyle(.secondary)
        }
    }

    private func choose(directoryOnly: Bool) -> URL? {
        let panel = NSOpenPanel()
        panel.title = directoryOnly ? L("Choose a folder") : L("Choose the target")
        panel.canChooseDirectories = true
        panel.canChooseFiles = !directoryOnly
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.resolvesAliases = false
        panel.prompt = L("Choose")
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
                    alert.messageText = L("Incomplete deletion")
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
