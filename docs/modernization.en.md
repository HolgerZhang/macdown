# MacDown+ review and verification

[简体中文](modernization.zh-CN.md) · English · [Build instructions](../README.en.md) · [Contributing](../CONTRIBUTING.md)

## Community changes

The table maps each feature to the upstream implementation, local decisions and regression checks. Each number links to the original pull request.

| Feature | Source and author | Implementation and checks |
| --- | --- | --- |
| Live preview | [#1379](https://github.com/MacDownApp/macdown/pull/1379) Roberto Bissanti | Use WKWebView and public APIs. Load HTML from memory with a base URL. Accept only the latest parse and navigation. Check rapid edits, moves, cancellations and closing a window. |
| Updates | [#1379](https://github.com/MacDownApp/macdown/pull/1379) Roberto Bissanti | Use Sparkle 2.9.6 with the stable and testing feeds for this fork. Check the menu target, channel switching, integer version comparisons and signatures of embedded programs. |
| Recent files | [#1360](https://github.com/MacDownApp/macdown/pull/1360) Igor Schlumberger | Register successful reads and skip temporary examples. Exclusive file creation in the CLI preserves existing files. |
| Printing and PDF | [#1363](https://github.com/MacDownApp/macdown/pull/1363) Ian Shen | Use Page Setup margins and preserve custom CSS. Print asynchronously after layout of the latest preview. Check pagination, first and last content and margins with PDFKit. |
| Diagrams and highlighting | [#1391](https://github.com/MacDownApp/macdown/pull/1391) Lucas Gunn | Bundle Mermaid 10.9.8, Viz.js 3.32.0, Prism 1.30.0 and additional themes. Choose engines by code block. Keep source on failure. Check adjacent paragraphs, aliases and standalone HTML. |
| Split view | [#1175](https://github.com/MacDownApp/macdown/pull/1175) Poren Chiang | Save the physical divider position. Keep the editor width when swapping sides. Test repeated opening with the editor on the right and hiding and restoring panes. |
| Tasks | [#1380](https://github.com/MacDownApp/macdown/pull/1380) murilo-mavo and [#1391](https://github.com/MacDownApp/macdown/pull/1391) Lucas Gunn | Accept lowercase and uppercase checks and continue with an unchecked task. Check empty tasks, numbering, indentation, splitting a line and undo. |
| Finder Quick Look | [#1394](https://github.com/MacDownApp/macdown/pull/1394) 陈有卿 | Share body, heading and task processing. Handle links and images separately for Quick Look. Check sandbox permissions, invalid encoding and size boundaries. |
| Dark appearance | [#1121](https://github.com/MacDownApp/macdown/pull/1121) Poren Chiang | Dark editor themes adjust window controls. The preview follows its stylesheet. Check switching back to light and transparent styles. |

The build also uses Keith Adler’s parser generation order from [#1385](https://github.com/MacDownApp/macdown/pull/1385). Toolbar indexing and action dispatch draw on [#1387](https://github.com/MacDownApp/macdown/pull/1387) by Pavel Polikashin, [#1377](https://github.com/MacDownApp/macdown/pull/1377) by Andrew Mavliev and [#1234](https://github.com/MacDownApp/macdown/pull/1234) by gnattu. AppKit dispatches actions with the actual sender.

## Planned for 27.01.01

- **Restore Editor Pane**. The user guide and contribution guide open in preview mode. Choose Restore Editor Pane from the toolbar’s Layout menu to read the source alongside the preview. In a narrow window, the command is also available through the toolbar overflow menu.
- **Sidebar**. Use the button at the top left of the window or press ⌃⌘S to show the outline and file browser. Drag the divider to resize the sidebar. The document fills the window when the sidebar closes. Reopening it in the same window restores its width and selected folder.
- **Reading position**. The editor and preview start below the title bar and adjust when the toolbar or preview search bar appears or disappears. Resizing the sidebar keeps your reading position even when the insertion point is offscreen.

- **Editing and saving**. Backspace deletes a selection first and only removes a full indentation step in leading whitespace. New documents with list or scalar YAML metadata fall back to the body heading for a filename. Prices no longer turn the text between them into inline math. Copying source supplies both Markdown and plain text. See [#601](https://github.com/MacDownApp/macdown/issues/601), [#1359](https://github.com/MacDownApp/macdown/issues/1359) and [#1342](https://github.com/MacDownApp/macdown/issues/1342).
- **Preview and export**. Inspired by Miloš Radić’s [#1319](https://github.com/MacDownApp/macdown/pull/1319) and [#1320](https://github.com/MacDownApp/macdown/pull/1320), long links wrap in prose and code blocks retain their own setting. CocoaPods applies a shared Hoedown 3.0.7 patch for the editor and Quick Look. It handles [list numbering](https://github.com/MacDownApp/macdown/issues/1049), [escaped pipes in table headers](https://github.com/MacDownApp/macdown/issues/623) and [repeated footnotes](https://github.com/MacDownApp/macdown/issues/1233).
- **Navigation and tables**. The table of contents and outline share heading navigation. Links can target headings in this document or other local Markdown files. Existing table of contents anchors remain valid. The SwiftUI table sheet applies changes as a single editor transaction. Smart dashes preserve table separators and lines of hyphens. Leave a blank line after a paragraph before typing `---` for a horizontal rule. See [#649](https://github.com/MacDownApp/macdown/issues/649), [#1190](https://github.com/MacDownApp/macdown/issues/1190) and [#610](https://github.com/MacDownApp/macdown/issues/610).
- **Export Again**. Inspired by Adam Wulf’s [#929](https://github.com/MacDownApp/macdown/pull/929). Each document remembers its last successful export. The existing HTML and PDF paths handle writes. Failed exports leave the previous destination intact.

Run `pod install --deployment` and `MPPreviewTests`. Check selection deletion and undo, non-mapping YAML, table edits and escapes, duplicate headings across files, repeat export with the preview hidden and an output replaced by another app.

To check the layout menu, open both guides in wide and narrow windows. In a long document, leave the insertion point at the end, scroll to the top, then open, widen and close the sidebar. Check the first line, preview position and insertion point. Finally, drag two images into a saved document, check that the relative paths resolve, then undo once to remove both references.

## Rust and SwiftUI pilot

Press ⌘L to see the current line and total line count in a SwiftUI sheet. Enter a valid line number and press Return to jump, or press Esc to cancel. A confirmed jump from preview-only mode reveals the editor. Both builds work the same way.

The [gutter](../MacDown/Code/Document/MPEditing.m) and the sheet share a [source line index](../MacDown/Code/Document/MPLineIndex.swift). AppKit handles documents, input, selections and undo. The editor builds the index on demand and invalidates it on text changes. A jump uses an array lookup. The gutter finds the first visible line by binary search.

- The Apple silicon package enables `MP_RUST_INDEX=YES`. The [Rust function](../MacDown/Code/Rust/line_index.rs) borrows up to 8,192 UTF-16 code units at a time and returns offsets following line breaks. Swift owns the buffers and keeps CRLF pairs together. Empty documents have one line. A final newline adds an empty line.
- The [heading index](../MacDown/Code/Rust/outline.rs) on Apple silicon reads the renderer’s UTF-8 text and returns heading levels and UTF-16 editor offsets. When suggesting a file name, the editor uses the YAML title if available, then the first highest-ranked heading in the body. Standalone images serve as scroll markers only. The outline uses the rendered heading labels. If the number or levels of headings differ, navigation moves only the preview and preserves the editor selection.
- Intel and default development builds use Foundation for line numbers and heading locations and require no Rust toolchain.

Follow the [build instructions](../README.en.md) on a Mac with Apple silicon. For the dedicated package, install `rustc` with Rust 2021 support and the `aarch64-apple-darwin` target. Set the Xcode build setting `RUSTC` to use a specific compiler path. Run the Rust unit tests and both sets of app tests below. Check Chinese text, emoji, line breaks across blocks, line numbers after editing and undo, and Return and Escape from preview-only mode.

```sh
mkdir -p Build
rustc --edition=2021 --test MacDown/Code/Rust/line_index.rs -o Build/line-index-tests
Build/line-index-tests
for mode in NO YES; do
  xcodebuild -workspace MacDown.xcworkspace -scheme MacDown \
    -configuration Debug -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "Build/Index-$mode" ARCHS=arm64 MP_RUST_INDEX="$mode" test
done
```

## 26.12.31 integration and checks

| Community work | MacDown+ implementation |
| --- | --- |
| [#1371](https://github.com/MacDownApp/macdown/pull/1371) lexblagus and [#1121](https://github.com/MacDownApp/macdown/pull/1121) Poren Chiang | SwiftUI Settings reuses existing preferences and the AppKit Terminal pane. Sort editor and CSS names and omit minified Prism duplicates. Update open windows on appearance changes and preserve custom combinations. |
| [#942](https://github.com/MacDownApp/macdown/pull/942) Adam Wulf | Draw whitespace marks in the visible area using the existing text layout. An NSRulerView numbers lines based on source line breaks. |
| [#1321](https://github.com/MacDownApp/macdown/pull/1321) muyexi and [#1364](https://github.com/MacDownApp/macdown/pull/1364) Steve Stonebraker | Retain remembered split positions and offer initial layouts. Zoom both panes per window and keep formatting shortcuts available. |
| [#1370](https://github.com/MacDownApp/macdown/pull/1370) lowrykun | Optional external reload uses NSDocument notifications and checks modification times on activation. Skip modified files, pending autosaves and active input method composition. Compare the editor against the last successful read or save to protect edits made before the undo group closes. Saving a copy leaves this comparison unchanged. |

These changes use the fork’s document and preview interfaces. Run the tests below, including the `test31` cases in `MPPreviewTests`. With two documents open, check appearance changes, tab opening, sidebar navigation and preview search. Rapid edits to long documents coalesce preview requests. Check the last edit after typing stops, during immediate export and when closing the window.

The settings file carries theme names and portable display, editing and rendering options. Import validates types and ranges before applying changes. Local paths, pending file opens and custom style contents stay on the source Mac. The command line runs the containing app and shares the GUI renderer and PDF print path. Run `python3 Tools/test_export.py "/path/to/MacDown+.app"` for HTML and PDF creation, overwrite prevention, filenames and input errors.

## Preview and file access

- [MPDocument.m](../MacDown/Code/Document/MPDocument.m) resolves relative references using the document’s directory or the default folder for unsaved files. The upstream approach writes HTML alongside the document and grants read access from the filesystem root. This branch uses `loadHTMLString:baseURL:` and works in read-only directories. Manually entered image paths outside the folder remain subject to macOS access controls.
- Preview uses a nonpersistent website data store, disables page scripts and runs bundled highlighting, MathJax 3.2.2 and diagram code in an isolated `WKContentWorld`. Preview links do not launch apps, scripts or executable files. With automatic creation enabled, the target parent must be in the saved document’s directory tree after resolving symbolic links.
- Remote images can still make network requests. HTML export preserves the author’s raw markup. A browser may execute scripts in the exported file. Inspect both the original and exported content when handling unfamiliar documents.
- [Quick Look](../MacDownQuickLook/MPQuickLookRenderer.m) reads regular UTF-8 files up to 4 MiB, escapes raw HTML and displays image descriptions. The extension requests no network entitlement. A parser nesting limit of 32 applies only to Finder preview.
- Xcode embeds [Preview.html](../MacDownQuickLook/Preview.html) in the extension at build time. The running extension can render previews even after the app moves or changes name. The bundle also retains the same HTML file for older processes that still read it after an in-place upgrade. If the old path disappears, those older processes need macOS to reload the extension.
- [MPRenderer.m](../MacDown/Code/Document/MPRenderer.m) derives HTML and scroll reference positions from the same background snapshot. Comments inside fences and inline images are excluded. If reference counts differ, the panes synchronize proportionally. Resizing triggers measurement again to avoid stale text positions.
- The CLI prefers its containing app. The app handles requests on launch, reopen and activation. Terminal settings inspect the installation directories directly and recheck symlink ownership before removal. The Help menu opens separate temporary copies to preserve existing files with the same names.

## Reproducing the checks

Install dependencies using the [build instructions](../README.en.md). These commands target Apple Silicon. Use separate build directories for optimized tests and distribution. Run a regular Release build before distribution to avoid including XCTest permissions.

```sh
xcodebuild -workspace MacDown.xcworkspace -scheme MacDown \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath Build/DerivedData test -testLanguage en -testRegion US

xcodebuild -workspace MacDown.xcworkspace -scheme MacDown \
  -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath Build/ReleaseTests test -testLanguage zh-Hans -testRegion CN \
  ENABLE_TESTABILITY=YES GCC_SYMBOLS_PRIVATE_EXTERN=NO
```

| Action | Expected result |
| --- | --- |
| Open both Help menu items in Simplified Chinese and English | Titles and content follow the selected language. Links lead to HolgerZhang/macdown. With default settings, the guide shows two diagrams, two equations and three checkboxes. |
| Open the [diagram examples](../assets/demo.md) with the default diagram settings | All five diagrams display content. Introduce a syntax error in one block and confirm the others and their neighboring paragraphs remain visible. |
| Open a document with relative images in a read-only folder. Scroll a long document with headings and code comments | Local images load and no new HTML appears in the folder. Scrolling down moves the preview forward consistently. |
| Edit the last line in manual preview mode and export a PDF directly | The PDF includes the edited line. Page Setup margins are applied once. |
| Select a Markdown file in Finder and press Space | An outline, tables and read-only tasks are visible. The system QLPreviewView can also display the extension output. |
| Keep a Quick Look window open on the previous release, upgrade in place and switch to a different long document | Check the extension PID to confirm the same process displays the new title and the end of the document. Close the window and preview a third document. |
| In an isolated test directory, start a preview using a build with the embedded template, then replace MacDown.app with MacDown+.app | Verify the original path has disappeared. Switch to another document and check that the same extension process renders the full text. |
| Open filenames containing Chinese text, spaces and `? # %` using `macdown`, then pipe text into it | Filenames stay intact. Empty input creates no draft. Nonempty input opens an editable document. |
| Compare About, the CLI and extension metadata | The product is MacDown+, all three build numbers agree, and contributor names are clickable. |

## Installer

The [installer](../Tools/Installer/main.swift) searches `/Applications` and `~/Applications` for an existing app. A first installation uses a writable Applications folder. The release retains `com.uranusjr.macdown`, `x-macdown` and `~/Library/Application Support/MacDown` so existing settings, themes, styles and plug-ins remain available.

- **Replace** waits for the target to quit and checks the new app’s signature, signing team and version. It migrates only links in `/opt/homebrew/bin/macdown` and `/usr/local/bin/macdown` that point to the old app’s command. On failure it reverses completed moves. If both apps are present, upgrading MacDown+ leaves MacDown in place.
- **Keep Both** leaves the original app and command links in place. A same-name copy gets the next available name, such as `MacDown+ 2.app`.
- **Cancel** leaves the installation unchanged. The installer uses the current user’s permissions and stops when it encounters an unrelated file, app or symlink with the same name.

Run the following tests using the signed app from the packaging step. They work inside a temporary directory and use a fixture for the old app. Also try all three options in both languages in a test account or VM. Check the running-app prompt and the command link from an actual previous installation.

```sh
source Tools/utils.sh
version=$(get_short_version)
xcrun swiftc Tools/Installer/Install.swift Tools/Installer/Tests/main.swift \
  -o Build/installer-test
Build/installer-test "Build/$version/x86_64/MacDown+.app"
Build/installer-test "Build/$version/arm64/MacDown+.app"
```

## Packaging and updates

The app and installer share [AppIcon.icon](../MacDown/AppIcon.icon). Use [Apple Icon Composer](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer) to edit the two SVG layers in one group, the M and the plus sign with a pointed lower tip. Check light, dark and small previews after changes. Xcode and the installer packaging script each compile the icon into appearance variants and an ICNS for older systems.

On a maintainer’s Mac configured with a Developer ID Application certificate and the project’s Sparkle signing key, run `python3 Tools/build_for_release.py`. Use `--identity` with the full certificate name if multiple identities are available. The script builds the Intel and Apple silicon apps separately. The latter requires the [Rust toolchain](#rust-and-swiftui-pilot). It checks that both apps have the same version, bundle identifier and update public key before signing. It signs each app from the innermost components outward, creates ZIP archives and signs each archive separately with Sparkle. For each architecture the script builds an installer, embeds the corresponding signed app and signs both the installer and the read-only disk image.

| Archive | Architectures | Local app |
| --- | --- | --- |
| `Build/MacDownPlus-<version>-arm64.dmg` and `.zip` | Apple Silicon, arm64 | `Build/<version>/arm64/MacDown+.app` |
| `Build/MacDownPlus-<version>-x86_64.dmg` and `.zip` | Intel, x86_64 | `Build/<version>/x86_64/MacDown+.app` |

Inspect the artifacts on the same commit and build date. The distribution extension should carry only App Sandbox and user-selected read-only file access. Unpack each ZIP in a separate directory and repeat the signature, architecture, launch and file opening checks.

```sh
source Tools/utils.sh
version=$(get_short_version)
git rev-list --count HEAD
for app in "Build/$version/x86_64/MacDown+.app" "Build/$version/arm64/MacDown+.app"
do
    codesign --verify --deep --strict --verbose=2 "$app"
    lipo -archs "$app/Contents/MacOS/MacDown+"
    "$app/Contents/SharedSupport/bin/macdown" --version
    codesign -d --entitlements - "$app/Contents/PlugIns/MacDownQuickLook.appex"
done
```

The script packages locally. Before releasing, test both final apps, submit each to Apple for notarization and staple and validate the tickets. After repackaging, rerun `Pods/Sparkle/bin/sign_update <final ZIP>` for each archive and use the final signature and length. Notarize, staple and validate each DMG containing the final app. Mount and test the installers in a clean environment. Once all four assets are uploaded, check the actual tag and filenames in the download URL. Include both items in each feed with the same build number, in the order printed by the script. Put the arm64 ZIP first with `<sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>`, followed by the x86_64 ZIP. Update [testing.xml](../Updates/testing.xml) for a pre-release and both [stable.xml](../Updates/stable.xml) and the testing feed for a stable release.
