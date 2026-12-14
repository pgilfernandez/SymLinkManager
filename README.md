# SymlinkManager

A native macOS 13+ app built with SwiftUI and AppKit, with no external dependencies. The app follows the primary macOS language automatically. It supports Arabic, Bengali, Chinese (Simplified), English, French, German, Hindi, Italian, Portuguese and Spanish. Other languages fall back to English.

## Build and run

```sh
swift build
swift run SymlinkManager
```

Alternatively, open `Package.swift` in Xcode, select the SymlinkManager scheme and press ⌘R.

Run `Scripts/build-app.sh` to package the release executable and icon as `.build/SymlinkManager.app` with a local ad hoc signature. After editing `Assets/AppIcon.svg`, run `Scripts/build-app.sh --refresh-icon` to regenerate the bundled ICNS using `rsvg-convert` and macOS `iconutil`.

## Manage symbolic links

- Scan your home folder, including hidden files. The scan skips `~/Library` by default and does not follow symbolic links. You can include Library or cancel to see partial results.
- Use the checkbox below the table to show only links created by this app. Imported links and entries saved before origin tracking remain visible in the full list.
- Filter by display name, link path or target path. Each search term can match a different column, regardless of case. Green means the target exists. Red means it is missing or inaccessible. Recheck targets to refresh their status.
- To create a new link, choose a parent folder and a target, then optionally enter a name. The default is the target name. Existing items are never overwritten in this mode.
- Select a link to reveal it in Finder or delete it. After confirmation, the app checks that the path is still a symlink and calls `FileManager.default.removeItem(at:)` on the link itself. This bypasses the Trash. The check and removal are separate operations, so another process could change the path between them.

The status bar reports inaccessible paths. If results are missing, check macOS Privacy & Security settings for the app, Terminal or Xcode. The app remembers links created in either mode in local preferences. On launch it checks only saved paths. Scans merge saved links, including those outside the home folder, without duplicates.

Use the existing link picker to register links from earlier versions, or select a row and click the pencil to remember it. An optional display name changes only the table label for existing links and folder replacements. Leave it blank to use the target name. Click a column header to sort by that column.

## Link two existing folders

In the new link dialog, select the existing folders option. First choose the folder containing the files you want to use. Then choose the folder whose path should open those files. Review the paths and the list of top-level items, including hidden files.

**Confirming permanently deletes the second folder’s contents**, including subfolders and hidden files such as `.htaccess`. There is no backup or Trash recovery. Both paths then access the first folder. Removing the link later does not restore deleted files.

The app atomically exchanges the second folder with a symbolic link before deleting the displaced directory. If cleanup fails, the app reports the remaining location.

## Tests

```sh
swift test
```

If the selected Command Line Tools lack XCTest, use Xcode for this command.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

Tests use temporary directories to cover relative and broken links, Library exclusion, overwrite protection, target preservation, folder validation and permanent removal of replaced contents.
