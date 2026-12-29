# MacDown

> **Apple Silicon 维护分支**　`modernize/arm64` 面向 macOS 12 及以上版本，支持 arm64 和 x86_64。请按[构建与测试说明](#构建与测试)生成本分支的应用。下方的原项目下载链接和 Homebrew 命令指向上游发行版。

[![](https://img.shields.io/github/release/MacDownApp/macdown.svg)](http://macdown.uranusjr.com/download/latest/)
![Total downloads](https://img.shields.io/github/downloads/MacDownApp/macdown/latest/total.svg)
[![Build Status](https://travis-ci.org/MacDownApp/macdown.svg?branch=master)](https://travis-ci.org/MacDownApp/macdown)


MacDown is an open source Markdown editor for OS X, released under the MIT License. The author stole the idea from [Chen Luo](https://twitter.com/chenluois)’s [Mou](http://mouapp.com) so that people can make crappy clones.

Visit the [project site](http://macdown.uranusjr.com/) for more information, or download [MacDown.app.zip](http://macdown.uranusjr.com/download/latest/) directly from the [latest releases](https://github.com/MacDownApp/macdown/releases/latest) page.

## Install

[Download](http://macdown.uranusjr.com/download/latest/), unzip, and drag the app to Applications folder. MacDown is also available through [Homebrew Cask](https://caskroom.github.io/):

    brew install --cask macdown

## Screenshot

![screenshot](assets/screenshot.png)

## License

MacDown is released under the terms of MIT License. You may find the content of the license [here](http://opensource.org/licenses/MIT), or inside the `LICENSE` directory.

You may find full text of licenses about third-party components in the `LICENSE` directory, or the **About MacDown** panel in the application.

The following editor themes and CSS files are extracted from [Mou](http://mouapp.com), courtesy of Chen Luo:

* Mou Fresh Air
* Mou Fresh Air+
* Mou Night
* Mou Night+
* Mou Paper
* Mou Paper+
* Tomorrow
* Tomorrow Blue
* Tomorrow+
* Writer
* Writer+
* Clearness
* Clearness Dark
* GitHub
* GitHub2

## 构建与测试

本分支使用完整的 Xcode、Git、CocoaPods、Node.js 和 npm。本次在 Apple Silicon、macOS 27.3、Xcode 27.1、CocoaPods 1.17.0、Node.js 24 和 npm 11 上构建。请在仓库根目录执行以下命令。

```sh
git submodule update --init --depth 1
pod install --deployment
npm ci --prefix Tools/GitHub-style-generator
xcodebuild -workspace MacDown.xcworkspace -scheme MacDown \
  -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath Build/DerivedData build
```

应用位于 `Build/DerivedData/Build/Products/Release/MacDown.app`。生成的通用应用包含 Apple Silicon 和 Intel 两种架构。默认使用 Xcode 的本机签名，供本机开发调试。

Prism 子模块提供预览代码高亮资源。CocoaPods 按锁文件安装依赖。Xcode 构建时会调用 Make 生成 Markdown 解析器和 GitHub 样式。使用 Xcode 图形界面前，可先在终端执行 `make -C Tools/GitHub-style-generator` 生成样式，避免图形界面的 PATH 找不到 Node.js。打开 `MacDown.xcworkspace`，选择 MacDown 方案。

在 Apple Silicon 上运行测试并查看主程序的架构。

```sh
xcodebuild -workspace MacDown.xcworkspace -scheme MacDown \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath Build/DerivedData test
lipo -archs Build/DerivedData/Build/Products/Release/MacDown.app/Contents/MacOS/MacDown
```

要测试 Release 优化后的代码，将测试命令中的 `Debug` 改为 `Release`，并附加 `ENABLE_TESTABILITY=YES GCC_SYMBOLS_PRIVATE_EXTERN=NO`，供 XCTest 链接应用内部符号。分发构建请单独执行上方的 Release 构建命令。

### 本轮合入的上游改动

- [#1391](https://github.com/MacDownApp/macdown/pull/1391) 采用 Lucas Gunn 的构建和忽略规则提交。将最低系统版本统一到 macOS 12，升级 Sparkle 到 1.27.3，以 Dart Sass 生成 GitHub 样式。
- [#1385](https://github.com/MacDownApp/macdown/pull/1385) 采用 Keith Adler 的解析器生成阶段，移除重复执行 Make 的目标依赖。首次构建无需预先生成 `pmh_parser.c`。
- [#1387](https://github.com/MacDownApp/macdown/pull/1387)、[#1377](https://github.com/MacDownApp/macdown/pull/1377) 和 [#1234](https://github.com/MacDownApp/macdown/pull/1234) 涉及的工具栏越界和 ARM 调用问题已合并处理。间距按按钮标识设置，按钮动作由 AppKit 派发。
- [#1379](https://github.com/MacDownApp/macdown/pull/1379) 选用 Roberto Bissanti 的按钮派发、尺寸约束、编辑器弱引用和构建路径修复。当前保留原有 WebView 预览及上游更新源。发布独立版本前需确认更新源和签名配置。

### Translation

Please help translation on [Transifex](https://www.transifex.com/macdown/macdown/).

![Transifex translation percentage](https://www.transifex.com/projects/p/macdown/resource/macdownxliff/chart/image_png/)

## Discussion

[![Gitter](https://badges.gitter.im/Join%20Chat.svg)](https://gitter.im/MacDownApp/macdown)

Join our [Gitter channel](https://gitter.im/MacDownApp/macdown) if you have any problems with MacDown. Any suggestions are welcomed, too!

You can also [file an issue directly](https://github.com/MacDownApp/macdown/issues/new) on GitHub if you prefer so. But please, **search first to make sure no-one has reported the same issue already** before opening one yourself. MacDown does not update in your computer immediately when we make changes, so something you experienced might be known, or even fixed in the development version.

MacDown depends a lot on other open source projects, such as [Hoedown](https://github.com/hoedown/hoedown) for Markdown-to-HTML rendering, [Prism](http://prismjs.com) for syntax highlighting (in code blocks), and [PEG Markdown Highlight](https://github.com/ali-rantakari/peg-markdown-highlight) for editor highlighting. If you find problems when using those particular features, you can also consider reporting them directly to upstream projects as well as to MacDown’s issue tracker. I will do what I can if you report it here, but sometimes it can be more beneficial to interact with them directly.

## Tipping

If you find MacDown suitable for your needs, please consider [giving me a tip through PayPal](http://macdown.uranusjr.com/faq/#donation). Or, if you prefer to buy me a drink *personally* instead, just [send me a tweet](https://twitter.com/uranusjr) when you visit [Taipei, Taiwan](http://en.wikipedia.org/wiki/Taipei), where I live. I look forward to meeting you!

