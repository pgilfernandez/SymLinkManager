# SymlinkManager

A native macOS 13+ app built with SwiftUI and AppKit, with no external dependencies. The interface is in Spanish.

## Build and run

```sh
swift build
swift run SymlinkManager
```

Alternatively, open `Package.swift` in Xcode, select the SymlinkManager scheme and press ⌘R.

## Manage symbolic links

- Scan your home folder, including hidden files. The scan skips `~/Library` by default and does not follow symbolic links. You can include Library or cancel to see partial results.
- Filter by name. Green means the target exists. Red means it is missing or inaccessible. Recheck targets to refresh their status.
- To create a new link, choose a parent folder and a target, then enter a name. Existing items are never overwritten in this mode.
- Select a link to reveal it in Finder or delete it. After confirmation, the app checks that the path is still a symlink and calls `FileManager.default.removeItem(at:)` on the link itself. This bypasses the Trash. The check and removal are separate operations, so another process could change the path between them.

The status bar reports inaccessible paths. If results are missing, check macOS Privacy & Security settings for the app, Terminal or Xcode. Links outside your home folder appear when created but are outside the scope of subsequent home scans.

## Link two existing folders

In the new link dialog, select the existing folders option. First choose the folder containing the files you want to use. Then choose the folder whose path should open those files. Review both paths, the backup location and the list of items before confirming.

On supported file systems, the app atomically swaps the second folder with a symbolic link. Both paths now access the first folder. The previous second folder remains beside the link as a separate backup, including hidden files. Contents are never merged. For example, an existing `.htaccess` in the backup will no longer apply at the linked path.

To undo the change, remove only the link and rename the backup to the previous folder name. Edits made through the link remain in the first folder.

## Tests

```sh
swift test
```

If the selected Command Line Tools lack XCTest, use Xcode for this command.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

Tests use temporary directories to cover relative and broken links, Library exclusion, overwrite protection, target preservation, folder validation and backup recovery.
