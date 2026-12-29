# MacDown

> **Apple Silicon 维护分支**　`modernize/arm64` 面向 macOS 12 及以上版本，支持 arm64 和 x86_64。从 [GitHub Releases](https://github.com/HolgerZhang/macdown/releases/latest) 下载通用安装包，或按[构建与测试说明](#构建与测试)自行构建。下方的原项目下载链接和 Homebrew 命令指向上游发行版。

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

### 版本号与更新渠道

本分支由 [Holger Zhang](https://github.com/HolgerZhang) 维护。“关于 MacDown”和 `macdown --version` 显示完整版本。例如 `26.12.29-0d43 (1111.11)`，前半段是构建机的本地日期，`0d43` 中的 43 是上游 `v0.8.0d71` 之后的提交数。括号内为 Sparkle 比较的 `CFBundleVersion`，1111 是分支起点的提交总数，11 是此后的提交数。同一提交次日重新构建只改变日期。请保留完整 Git 历史，浅克隆的计数只覆盖本地可见的历史。

“检查更新”默认读取本分支的[稳定版清单](Updates/stable.xml)。在偏好设置的通用页面勾选“包括预发行版本”后读取[预发行版清单](Updates/testing.xml)。两个渠道均可下载已签名并通过 Apple 公证的 [v26.12.29 正式版](https://github.com/HolgerZhang/macdown/releases/tag/v26.12.29)。创建 GitHub Release 后，还需在对应清单中写入可下载的版本。

在已配置 Developer ID Application 证书和本分支 Sparkle 签名密钥的维护者电脑上执行 `python3 Tools/build_for_release.py`。脚本在 `Build/<版本号>/` 下生成签名应用，在 `Build/` 下生成通用 ZIP，并打印 Sparkle 的 `<item>`。脚本只在本机打包，不提交公证或发布。多张证书可用 `--identity` 指定完整证书名称。

本次发布使用 `v26.12.29` 标签和 `MacDown-26.12.29-universal.zip` 文件名。发布时请按实际标签和文件名更新脚本输出的下载地址，将最终 ZIP 放到 [GitHub Releases](https://github.com/HolgerZhang/macdown/releases)。如公证后装订票据并重新打包，用 `Pods/Sparkle/bin/sign_update <最终 ZIP 路径>` 重新生成签名和长度。确认下载链接与签名对应同一个包，再将条目写入清单。预发行版只更新 `testing.xml`，稳定版同步到两个清单。可下载版本的构建号应高于已分发的测试包。

### 本轮合入的上游改动

- [#1391](https://github.com/MacDownApp/macdown/pull/1391) 采用 Lucas Gunn 的构建和忽略规则提交。将最低系统版本统一到 macOS 12，升级 Sparkle 到 1.27.3，以 Dart Sass 生成 GitHub 样式。
- [#1385](https://github.com/MacDownApp/macdown/pull/1385) 采用 Keith Adler 的解析器生成阶段，移除重复执行 Make 的目标依赖。首次构建无需预先生成 `pmh_parser.c`。
- [#1379](https://github.com/MacDownApp/macdown/pull/1379) 选用 Roberto Bissanti 的按钮派发、尺寸约束、编辑器弱引用和构建路径修复。当前保留原有 WebView 预览。
- 参考 Pavel Polikashin 的 [#1387](https://github.com/MacDownApp/macdown/pull/1387)、Andrew Mavliev 的 [#1377](https://github.com/MacDownApp/macdown/pull/1377) 和 gnattu 的 [#1234](https://github.com/MacDownApp/macdown/pull/1234) 对工具栏越界和 ARM 调用问题的分析及修复。本分支按按钮标识设置间距，由 AppKit 派发按钮动作。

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

