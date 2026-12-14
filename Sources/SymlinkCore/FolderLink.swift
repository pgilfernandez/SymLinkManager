import Foundation
import Darwin

public struct FolderLink {
    public let original: URL
    public let link: URL
    public let contents: [String]
    private let identities: [UInt64]

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
        init(_ message: String) { self.message = message }
    }

    private static func identity(_ url: URL) throws -> [UInt64] {
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attrs[.type] as? FileAttributeType == .typeDirectory,
              let device = attrs[.systemNumber] as? NSNumber,
              let inode = attrs[.systemFileNumber] as? NSNumber else {
            throw Failure("Selecciona una carpeta real en lugar de \(url.path).")
        }
        return [device.uint64Value, inode.uint64Value]
    }

    private static func canonical(_ url: URL) throws -> URL {
        guard let path = realpath(url.path, nil) else { throw Failure("No se puede acceder a " + url.path) }
        defer { free(path) }
        return URL(fileURLWithPath: String(cString: path), isDirectory: true)
    }

    public init(original: URL, link: URL) throws {
        let fm = FileManager.default
        let a = try Self.identity(original)
        let b = try Self.identity(link)
        identities = a + b
        self.original = try Self.canonical(original)
        self.link = try Self.canonical(link)
        for (folder, other) in [(self.original, b), (self.link, a)] {
            var current = folder
            while true {
                if try Self.identity(current) == other {
                    throw Failure("Las carpetas deben ser distintas y ninguna puede estar dentro de la otra.")
                }
                if current.path == "/" { break }
                current.deleteLastPathComponent()
            }
        }
        guard self.link.path != "/", try Self.identity(fm.homeDirectoryForCurrentUser) != b,
              try Self.identity(self.link.deletingLastPathComponent()).first == b.first else {
            throw Failure("No se puede sustituir la carpeta de usuario ni la raíz de un volumen.")
        }
        for item in try fm.contentsOfDirectory(at: self.original, includingPropertiesForKeys: [.isSymbolicLinkKey]) {
            if try item.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true,
               (try? Self.identity(item.resolvingSymlinksInPath())) == b {
                throw Failure("El enlace «\(item.lastPathComponent)» ya apunta a la carpeta que quieres sustituir. Elimina primero ese enlace para evitar un bucle.")
            }
        }
        contents = try fm.contentsOfDirectory(atPath: self.link.path).sorted()
    }

    public func apply() throws -> (link: SymbolicLink, warning: String?) {
        let current = try FolderLink(original: original, link: link)
        guard current.identities == identities, current.contents == contents else {
            throw Failure("Las carpetas han cambiado. Revisa la vista previa de nuevo.")
        }
        // Install the link before removing any files so a failed swap preserves both folders.
        let staging = link.deletingLastPathComponent()
            .appendingPathComponent(".SymlinkManager-\(UUID().uuidString)", isDirectory: false)
        let fm = FileManager.default
        try fm.createSymbolicLink(atPath: staging.path, withDestinationPath: original.path)
        guard renamex_np(staging.path, link.path, UInt32(RENAME_SWAP)) == 0 else {
            let code = errno
            if (try? fm.destinationOfSymbolicLink(atPath: staging.path)) == original.path {
                try? SymlinkService.remove(staging)
            }
            throw Failure("No se pudo intercambiar la carpeta y el enlace. " + String(cString: strerror(code)))
        }
        let installed = SymbolicLink(url: URL(fileURLWithPath: link.path, isDirectory: false),
                                     destination: original.path, destinationExists: true)
        do {
            guard try Self.identity(staging) == Array(identities.suffix(2)),
                  try fm.contentsOfDirectory(atPath: staging.path).sorted() == contents else {
                throw Failure("La carpeta cambió durante la operación.")
            }
            try fm.removeItem(at: staging)
            return (installed, nil)
        } catch {
            return (installed, "Enlace creado. No se pudo completar la eliminación en \(staging.path). \(error.localizedDescription)")
        }
    }
}
