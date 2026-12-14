# SymlinkManager

Aplicación nativa para macOS 13 o posterior, escrita en SwiftUI y AppKit, sin dependencias externas.

## Ejecutar

Con las herramientas de Xcode instaladas:

```sh
swift build
swift run SymlinkManager
```

También puedes abrir `Package.swift` con Xcode, seleccionar el esquema **SymlinkManager** y ejecutar con **⌘R**.

## Uso

- Pulsa **Escanear carpeta de usuario**. Se incluyen archivos ocultos, se excluye `~/Library` por defecto y no se recorren los destinos de enlaces simbólicos. Puedes incluir Library antes del escaneo o cancelar para ver los resultados parciales.
- Filtra por nombre con el buscador. El punto verde indica un destino existente; el rojo, un destino roto o no accesible. **Comprobar destinos** actualiza su estado.
- **Nuevo enlace** permite elegir la carpeta contenedora y un destino con selectores nativos, y escribir el nombre del enlace. No sobrescribe elementos existentes.
- Selecciona una fila para **Revelar en Finder** o **Eliminar enlace**. La eliminación solicita confirmación, comprueba que la ruta siga siendo un symlink y usa `FileManager.default.removeItem(at:)` sobre esa ruta, sin resolver el destino. No mueve el enlace a la Papelera.

macOS puede impedir leer carpetas protegidas. El estado muestra cuántas rutas no se pudieron inspeccionar; si necesitas acceso, revisa Ajustes del Sistema → Privacidad y seguridad para Terminal, Xcode o la aplicación que ejecute el proceso. Los resultados reflejan el momento del último escaneo o comprobación.

## Pruebas

```sh
swift test
```

Si las Command Line Tools no incluyen XCTest, ejecuta las pruebas con Xcode seleccionado para ese comando:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

Las pruebas usan una carpeta temporal y cubren destinos relativos y rotos, exclusión de Library, creación sin sobrescritura y eliminación conservando el destino. La comprobación previa a la eliminación no constituye una operación atómica frente a modificaciones concurrentes por otros procesos.
