# MacDown+

简体中文 · [English](README.en.md) · [使用指南](MacDown/Resources/zh-Hans.lproj/help.md) · [贡献指南](CONTRIBUTING.zh-CN.md) · [改动审查与验证](docs/modernization.zh-CN.md)

MacDown+ 是一款开源的 macOS Markdown 编辑器。左边写 Markdown，右边看排版。你可以交换两栏、隐藏预览，或关闭自动刷新后按 ⌘R 查看结果。项目由 [Holger Zhang](https://github.com/HolgerZhang) 维护，源自 Tzu-ping Chung 和社区开发的 [MacDown](https://github.com/MacDownApp/macdown)。

[查看发行版本](https://github.com/HolgerZhang/macdown/releases) · [查看开发分支](https://github.com/HolgerZhang/macdown/tree/modernize/arm64)

## 用 MacDown+ 写作

按 ⌘, 打开设置。外观可跟随系统，浅色、深色各有一套编辑器主题、预览样式和代码配色。点击工具栏的侧边栏按钮或按 ⌃⌘S，查看大纲或浏览文件夹。按 ⌘L 跳转到指定行，按 ⇧⌘F 搜索预览。更多快捷键、截图粘贴、自动刷新和设置迁移见[使用指南](MacDown/Resources/zh-Hans.lproj/help.md)。

- **编辑和预览**　WKWebView 支持目录跳转、同步滚动与缩放。深色编辑器主题和预览 CSS 可单独选择。开启列表补全后，在 `- [x] 完成` 后按回车会新建一条未勾选的任务。
- **代码、公式和图表**　代码高亮、表格、任务复选框、数学公式、Mermaid 和 Graphviz 默认开启，可在 Markdown 和预览与导出设置中分别关闭。内置资源可以离线使用。可直接打开[图表示例](assets/demo.md)。
- **快速查看和导出**　在访达选中 Markdown 文件后按空格键。快速查看提供只读预览，适用于不超过 4 MiB 的 UTF-8 普通文件。打印和 PDF 导出沿用页面设置的边距。导出 HTML 可以选配样式和高亮。
- **命令行**　在终端设置中安装 `macdown`，使用 `macdown "读书笔记.md"` 打开或创建文件，或通过 `printf '# 草稿\n' | macdown` 新建草稿。用 `macdown --export 笔记.pdf 笔记.md` 或 `macdown --export 笔记.html 笔记.md` 导出到新文件。安装位置支持 `/opt/homebrew/bin` 和 `/usr/local/bin`。

应用预览不会在文档旁写入临时 HTML，也没有向 WebKit 授予整个文件系统的读取范围。文档内脚本在预览中关闭。远程图片仍会向其服务器发起请求。**导出的 HTML 保留原始 HTML**，用浏览器打开陌生来源的导出文件前请检查内容。详细行为见[预览和文件访问](docs/modernization.zh-CN.md)。

## 安装与升级

MacDown+ 支持 macOS 12 及以上版本。搭载 Apple 芯片的 Mac 选 `arm64.dmg`，Intel Mac 选 `x86_64.dmg`。打开镜像，双击 **MacDown+ Installer**。

已安装 MacDown 时，选**替换**即可升级，原有设置、主题和 `macdown` 命令会保留。想继续使用旧版，选**保留两者**。两个版本共用设置。

## 构建与测试

需要包含 Icon Composer 的完整 Xcode、Git、CocoaPods、Node.js 和 npm。此次验证环境为 Apple Silicon、macOS 27.3、Xcode 27.1、CocoaPods 1.17.0、Node.js 24 和 npm 11。保留主仓库的完整历史，只有 Prism 子模块使用浅检出。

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

输出位于 `Build/DerivedData/Build/Products/Release/MacDown+.app`。日常开发请打开 `MacDown.xcworkspace`，选择 `MacDown` 方案。Xcode 调用 Make 生成解析器和 GitHub 样式。如果图形界面的 PATH 找不到 Node.js，请先在终端执行 `make -C Tools/GitHub-style-generator`。

Apple 芯片版用 Rust 建立源码行号和大纲的标题索引。Intel 版和默认开发构建使用 Foundation。单独构建和测试的方法见[试点说明](docs/modernization.zh-CN.md#rust-与-swiftui-试点)。

在 Apple Silicon 上运行测试、检查架构和命令行版本。

```sh
xcodebuild -workspace MacDown.xcworkspace -scheme MacDown \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath Build/DerivedData test
app='Build/DerivedData/Build/Products/Release/MacDown+.app'
lipo -archs "$app/Contents/MacOS/MacDown+"
"$app/Contents/SharedSupport/bin/macdown" --version
```

## 版本号和更新

“关于 MacDown+”与 `macdown --version` 使用同一组数字。以 `26.12.30-0d69 (1148)` 为例，`26.12.30` 是构建机的本地日期，`69` 是上游 `v0.8.0d71` 之后的提交数，`1148` 是 `git rev-list --count HEAD` 的结果。重复构建同一提交不会增加构建号。Sparkle 使用整数 `CFBundleVersion` 比较更新。变更历史或浅克隆可能改变结果。

默认读取本仓库维护分支的[稳定版清单](Updates/stable.xml)。在“设置 → 更新”中开启“检查更新时包含测试版”后使用[测试版清单](Updates/testing.xml)。单独创建 GitHub Release 不会改动这两份清单。[构建、签名和更新步骤](docs/modernization.zh-CN.md)介绍如何准备发行包。

## 贡献与许可

欢迎[参与 MacDown+ 项目](MacDown/Resources/zh-Hans.lproj/contribute.md)。本分支保留原作者与社区贡献者署名，应用的关于窗口列出贡献者。[社区改动说明](docs/modernization.zh-CN.md)列出采用的 PR 和本分支的调整。

项目使用 [MIT 许可证](LICENSE/macdown.txt)。第三方声明见 [LICENSE](LICENSE)、[图表资源](MacDown/Resources/Extensions)、[MathJax](MacDown/Resources/MathJax/LICENSE) 和 [Prism 主题](MacDown/Resources/PrismExtraThemes/LICENSE)。下列编辑器主题和样式由 Mou 的作者 Chen Luo 提供。

* Mou Fresh Air, Mou Fresh Air+, Mou Night, Mou Night+, Mou Paper, Mou Paper+
* Tomorrow, Tomorrow Blue, Tomorrow+, Writer, Writer+
* Clearness, Clearness Dark, GitHub, GitHub2
