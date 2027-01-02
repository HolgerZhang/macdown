# MacDown+

[简体中文](README.md) · English · [User guide](MacDown/Resources/en.lproj/help.md) · [Contributing](CONTRIBUTING.md) · [Review and verification](docs/modernization.en.md)

MacDown+ is an open source Markdown editor for macOS. Write on the left and see the formatted result on the right. Swap the panes, hide the preview or switch to manual refresh with ⌘R. [Holger Zhang](https://github.com/HolgerZhang) maintains this fork of [MacDown](https://github.com/MacDownApp/macdown), originally developed by Tzu-ping Chung and the community.

[Release downloads](https://github.com/HolgerZhang/macdown/releases) · [Development branch](https://github.com/HolgerZhang/macdown/tree/modernize/arm64)

## Writing with MacDown+

Press ⌘, for Settings. Appearance follows macOS with separate editor, preview and code themes for light and dark mode. Click the sidebar button or press ⌃⌘S for the outline or file tree. Press ⌘L to go to a line and ⇧⌘F to search the preview. The [user guide](MacDown/Resources/en.lproj/help.md) covers shortcuts, screenshots, reloading and settings transfer.

- **Editing and preview**　WKWebView supports outline links, synchronized scrolling and zoom. Choose a dark editor theme independently of the preview stylesheet. With list completion enabled, press Return after `- [x] Done` to create an unchecked task.
- **Code, math and diagrams**　Syntax highlighting, tables, task checkboxes, math, Mermaid and Graphviz are enabled by default. You can turn them off in Markdown and Preview & Export settings. The bundled libraries work offline. Open the [diagram examples](assets/demo.md) to try them.
- **Quick Look and export**　Select a Markdown file in Finder and press Space. The read-only extension handles regular UTF-8 files up to 4 MiB. Print and PDF export use Page Setup margins. HTML export offers optional styles and syntax highlighting.
- **Command line**　Install `macdown` in Terminal settings. Use `macdown "Reading notes.md"` to open or create a file, or `printf '# Draft\n' | macdown` to start a draft. Use `macdown --export notes.pdf notes.md` or `macdown --export notes.html notes.md` to create a new file. Supported installation directories include `/opt/homebrew/bin` and `/usr/local/bin`.

Preview uses an in-memory page. It writes no temporary HTML beside your document and grants WebKit no root directory access. Document scripts are disabled in preview. Remote images still contact their servers. **Export preserves raw HTML.** Inspect unfamiliar content before opening an exported file in a browser. See [preview and file access](docs/modernization.en.md) for details.

## Install and upgrade

MacDown+ requires macOS 12 or later. Choose `arm64.dmg` for an Apple silicon Mac or `x86_64.dmg` for an Intel Mac. Open the disk image and double-click **MacDown+ Installer**.

If MacDown is already installed, choose **Replace** to upgrade and keep your settings, themes and existing `macdown` command. Choose **Keep Both** to continue using the previous app. Both versions share settings.

## Build and test

Install Xcode with Icon Composer, Git, CocoaPods, Node.js and npm. The verification environment used Apple Silicon, macOS 27.3, Xcode 27.1, CocoaPods 1.17.0, Node.js 24 and npm 11. Keep the full project history. Only the Prism submodule uses a shallow checkout.

```sh
git clone --branch modernize/arm64 https://github.com/HolgerZhang/macdown.git
cd macdown
git submodule update --init --depth 1
pod install --deployment
npm ci --prefix Tools/GitHub-style-generator
xcodebuild -workspace MacDown.xcworkspace -scheme MacDown \
  -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath Build/DerivedData build
```

The app is at `Build/DerivedData/Build/Products/Release/MacDown+.app`. Open `MacDown.xcworkspace` and select the `MacDown` scheme for development. Xcode calls Make to generate the parser and GitHub stylesheet. If Xcode’s PATH omits Node.js, run `make -C Tools/GitHub-style-generator` in Terminal first.

The Apple silicon build uses Rust to index source lines and outline headings. Intel and default development builds use Foundation. See the [pilot instructions](docs/modernization.en.md#rust-and-swiftui-pilot) to build and test it separately.

Run tests on Apple Silicon and inspect the binary and CLI version.

```sh
xcodebuild -workspace MacDown.xcworkspace -scheme MacDown \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath Build/DerivedData test
app='Build/DerivedData/Build/Products/Release/MacDown+.app'
lipo -archs "$app/Contents/MacOS/MacDown+"
"$app/Contents/SharedSupport/bin/macdown" --version
```

## Versions and updates

About MacDown+ and `macdown --version` use the same numbers. In `26.12.30-0d69 (1148)`, `26.12.30` is the local build date, `69` counts commits since upstream `v0.8.0d71` and `1148` is the output of `git rev-list --count HEAD`. Rebuilding the same commit keeps the same build number. Sparkle compares the integer `CFBundleVersion`. Rewriting history or using a shallow clone can change that number.

The default [stable feed](Updates/stable.xml) lives on this fork’s maintenance branch. Enabling pre-releases in Settings → Updates selects the [testing feed](Updates/testing.xml). Publishing a GitHub release alone leaves the feeds unchanged. Follow the [build, signing and update steps](docs/modernization.en.md) to prepare a release.

## Contributing and licensing

See [Contribute to MacDown+](MacDown/Resources/en.lproj/contribute.md). The About panel credits the original developers and community contributors. The [community change review](docs/modernization.en.md) explains the selected pull requests and local adaptations.

The project uses the [MIT license](LICENSE/macdown.txt). Third-party notices are available in [LICENSE](LICENSE), [diagram resources](MacDown/Resources/Extensions), [MathJax](MacDown/Resources/MathJax/LICENSE) and [Prism themes](MacDown/Resources/PrismExtraThemes/LICENSE). Chen Luo, creator of Mou, provided these editor themes and styles.

* Mou Fresh Air, Mou Fresh Air+, Mou Night, Mou Night+, Mou Paper, Mou Paper+
* Tomorrow, Tomorrow Blue, Tomorrow+, Writer, Writer+
* Clearness, Clearness Dark, GitHub, GitHub2
