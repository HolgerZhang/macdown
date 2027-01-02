# MacDown+ 改动审查与验证

简体中文 · [English](modernization.en.md) · [构建说明](../README.md) · [贡献指南](../CONTRIBUTING.zh-CN.md)

## 社区改动

下表按功能列出参考的上游实现、维护分支的取舍和回归场景。编号链接到原始 PR。

| 功能 | 来源与作者 | 实现和验证重点 |
| --- | --- | --- |
| 实时预览 | [#1379](https://github.com/MacDownApp/macdown/pull/1379) Roberto Bissanti | 使用 WKWebView 和公开 API。通过内存加载 HTML，保留相对地址。只接受最新解析和导航的结果，检查连续编辑、切换目录、取消加载和关闭窗口。 |
| 更新 | [#1379](https://github.com/MacDownApp/macdown/pull/1379) Roberto Bissanti | 使用 Sparkle 2.9.6 和本仓库的稳定版、测试版清单。检查菜单指向、切换渠道、整数构建号比较和嵌套程序签名。 |
| 最近打开 | [#1360](https://github.com/MacDownApp/macdown/pull/1360) Igor Schlumberger | 成功读取文件后登记，略过临时示例。命令行新建文件使用独占写入，遇到已存在路径保留内容。 |
| 打印与 PDF | [#1363](https://github.com/MacDownApp/macdown/pull/1363) Ian Shen | 让页面设置负责页边距，保留用户自定义 CSS。等待最新预览排版完成，再异步打印。用 PDFKit 检查分页、首尾内容和边距。 |
| 图表与高亮 | [#1391](https://github.com/MacDownApp/macdown/pull/1391) Lucas Gunn | 本地 Mermaid 10.9.8、Viz.js 3.32.0、Prism 1.30.0 与附加主题。按代码块选择引擎。失败时保留源码，检查相邻段落、别名和独立 HTML。 |
| 分栏 | [#1175](https://github.com/MacDownApp/macdown/pull/1175) Poren Chiang | 保存物理位置，换边时保留编辑区宽度。检查右侧编辑器多次重开、隐藏和恢复。 |
| 任务列表 | [#1380](https://github.com/MacDownApp/macdown/pull/1380) murilo-mavo，[#1391](https://github.com/MacDownApp/macdown/pull/1391) Lucas Gunn | 识别大小写勾选符号，回车续写未完成任务。检查空项退出、编号、缩进、行中拆分和撤销。 |
| 访达快速查看 | [#1394](https://github.com/MacDownApp/macdown/pull/1394) 陈有卿 | 复用正文、标题与任务列表处理。快速查看单独处理图片和链接，检查只读沙盒、非法编码及大小边界。 |
| 深色外观 | [#1121](https://github.com/MacDownApp/macdown/pull/1121) Poren Chiang | 深色编辑器主题切换窗口控件外观，预览背景跟随 CSS。检查切回浅色和透明样式。 |

构建工作还采用了 Keith Adler 的 [#1385](https://github.com/MacDownApp/macdown/pull/1385) 解析器生成顺序，并参考 Pavel Polikashin 的 [#1387](https://github.com/MacDownApp/macdown/pull/1387)、Andrew Mavliev 的 [#1377](https://github.com/MacDownApp/macdown/pull/1377) 与 gnattu 的 [#1234](https://github.com/MacDownApp/macdown/pull/1234) 处理工具栏索引和按钮派发。AppKit 按动作和实际发送者派发事件。

## 27.01.01 计划更新

- **恢复编辑窗格**。使用指南和项目参与说明默认只显示预览。打开工具栏的布局菜单，选择“恢复编辑窗格”即可对照源码阅读。缩窄窗口后，在工具栏的溢出菜单中也能找到这条命令。
- **侧边栏**。用窗口左上角的按钮或 ⌃⌘S 显示大纲和文件树。拖动分隔线可以调整宽度，收起后正文会填满窗口。在同一窗口重新展开时，侧栏会保留上次的宽度和所选文件夹。
- **正文位置**。编辑区和预览区从标题栏下方开始。显示或隐藏工具栏和预览查找栏时，正文会随可用空间调整。调整侧栏宽度时，即使光标在屏幕外，也能保持当前阅读位置。

- **编辑与保存**。退格优先删除选区，连续空格只在行首按缩进删除。YAML 页头为列表或单个值时，首次保存使用正文标题。多笔美元金额之间的文字保留普通样式。复制源码时同时提供 Markdown 和纯文本。相关反馈见 [#601](https://github.com/MacDownApp/macdown/issues/601)、[#1359](https://github.com/MacDownApp/macdown/issues/1359) 和 [#1342](https://github.com/MacDownApp/macdown/issues/1342)。
- **预览与输出**。参考 Miloš Radić 的 [#1319](https://github.com/MacDownApp/macdown/pull/1319) 和 [#1320](https://github.com/MacDownApp/macdown/pull/1320)，长链接在正文中自动换行，代码块沿用独立设置。编辑器和快速查看共用 Hoedown 3.0.7 补丁，由 CocoaPods 在安装时应用。覆盖[分段编号](https://github.com/MacDownApp/macdown/issues/1049)、[表头转义竖线](https://github.com/MacDownApp/macdown/issues/623)和[脚注重复引用](https://github.com/MacDownApp/macdown/issues/1233)。
- **导航和表格**。目录点击与大纲共用标题定位逻辑。章节链接支持同一文档和其他本地 Markdown 文件，保留旧目录锚点。SwiftUI 表格面板通过现有编辑器一次提交修改。启用智能破折号时，表格分隔行和单独一行的短横线保留原样。段落后留一个空行，再输入 `---` 插入水平线。相关需求见 [#649](https://github.com/MacDownApp/macdown/issues/649)、[#1190](https://github.com/MacDownApp/macdown/issues/1190) 和 [#610](https://github.com/MacDownApp/macdown/issues/610)。
- **重新导出**。参考 Adam Wulf 的 [#929](https://github.com/MacDownApp/macdown/pull/929)。每个文档只记住上一次成功的导出。复用当前 HTML 和 PDF 导出流程，写入失败时保留原记录。

复测新增功能时，执行 `pod install --deployment` 后运行 `MPPreviewTests`。重点检查选区退格与撤销、非字典 YAML、表格增删和转义、带重复标题的跨文件跳转、隐藏预览时重新导出以及输出文件被其他程序替换的情况。

复测时，在宽窗口和窄窗口中分别打开两份帮助文档，检查布局菜单。再打开长文档，把光标留在文末，滚回顶部后展开、拖宽并收起侧栏。检查首行、预览位置和光标。最后将两张图片拖入已保存的文档，检查相对路径能否正确显示，并用一次撤销移除两条引用。

## Rust 与 SwiftUI 试点

按 ⌘L 打开 SwiftUI 面板，可查看光标所在行和总行数。输入有效的行号后按回车键，按 Esc 取消。只显示预览时，确认跳转会恢复编辑窗格。两种发行包的操作相同。

[行号栏](../MacDown/Code/Document/MPEditing.m)和跳转面板共用[源码行索引](../MacDown/Code/Document/MPLineIndex.swift)。AppKit 保留文档、输入、选区和撤销。首次访问时建立索引，修改文本后按需重建。按行号跳转直接读取数组，显示行号时用二分查找定位第一条可见行。

- Apple 芯片专用包启用 `MP_RUST_INDEX=YES`。[Rust 函数](../MacDown/Code/Rust/line_index.rs)每次借用至多 8192 个 UTF-16 码元，返回每个换行符之后的位置。Swift 管理内存，保证 CRLF 留在同一个块内。空文档有一行，末尾换行会新增空行。
- Apple 芯片版的[标题索引](../MacDown/Code/Rust/outline.rs)复用渲染器的 UTF-8 文本，返回标题级别和编辑器使用的 UTF-16 位置。首次保存时优先采用 YAML 中的标题，否则按标题级别选取正文中级别最高的第一个标题。单行图片参与滚动同步，不进入大纲。大纲显示预览中的标题。标题数量或级别与源码不符时，点击只定位预览，保留编辑器选区。
- Intel 版和默认开发构建使用 Foundation 计算行号与标题位置，无需 Rust。

在搭载 Apple 芯片的 Mac 上按[构建说明](../README.md)安装依赖。测试专用包还需提供支持 Rust 2021 和 `aarch64-apple-darwin` 的 `rustc`。可通过 Xcode 构建设置 `RUSTC` 指定编译器路径。以下命令依次运行 Rust 单元测试、Foundation 版和 Rust 版的应用测试。重点检查中文、表情、跨块换行、编辑和撤销后的行号，以及预览模式下的回车和取消。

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

## 26.12.31 的整合与复测

| 参考的社区工作 | MacDown+ 的实现 |
| --- | --- |
| [#1371](https://github.com/MacDownApp/macdown/pull/1371) lexblagus、[#1121](https://github.com/MacDownApp/macdown/pull/1121) Poren Chiang | 设置窗口使用 SwiftUI，复用原有偏好和 AppKit 终端面板。编辑器主题和 CSS 按名称排序，Prism 隐藏压缩副本。切换外观时更新各窗口，保留用户自定义配色。 |
| [#942](https://github.com/MacDownApp/macdown/pull/942) Adam Wulf | 在可见区域绘制空白符号，复用现有文本布局。行号使用 NSRulerView，按源文件中的换行定位。 |
| [#1321](https://github.com/MacDownApp/macdown/pull/1321) muyexi、[#1364](https://github.com/MacDownApp/macdown/pull/1364) Steve Stonebraker | 保留原有分栏记忆选项，支持默认布局。窗口缩放同时作用于编辑区和预览，保留现有格式快捷键。 |
| [#1370](https://github.com/MacDownApp/macdown/pull/1370) lowrykun | 可选的外部刷新使用 NSDocument 通知，也在应用重新激活时检查修改时间。已编辑、未自动保存或正在输入法组字的文档跳过刷新。刷新前再对照上次成功读取或保存的正文，保护撤销分组尚未结束时输入的文字。另存副本不会更新原文档的比对内容。 |

这些功能按维护分支现有的文档和预览接口实现。运行下方测试时关注 `MPPreviewTests` 中名称以 `test31` 开头的用例。另用两篇文档检查系统外观切换、标签页打开、侧栏定位和预览查找。大文档连续编辑会合并预览请求，检查停笔后、立即导出时和关闭窗口时的行为。

设置文件保存主题名称和可移植的显示、编辑及渲染选项。导入前先验证类型及范围。文件路径、待打开的文件和第三方自定义样式内容不随设置传输。命令行通过安装它的应用执行导出，与窗口共用渲染器和 PDF 打印路径。用 `python3 Tools/test_export.py "/path/to/MacDown+.app"` 检查新建 HTML、PDF，拒绝覆盖，以及文件名和输入错误。

## 预览和文件访问

- [MPDocument.m](../MacDown/Code/Document/MPDocument.m) 以文档所在目录或未保存文件的默认目录解析相对地址。上游方案会在文档旁写入 HTML，并把根目录作为读取范围。本分支使用 `loadHTMLString:baseURL:`，可在只读目录工作。跨目录的手写图片地址仍受 macOS 访问权限限制。
- 应用预览使用非持久网站数据存储，关闭网页脚本，将内置高亮、MathJax 3.2.2 和图表脚本放在独立的 `WKContentWorld` 中。预览不自动打开应用程序、脚本或可执行文件。开启自动建文件时，目标父目录须在已保存文档所在目录内，检查时解析符号链接。
- 预览仍支持网络图片。导出的 HTML 会保留作者写入的 HTML，浏览器打开时也可能执行其中的脚本。处理来自他人的文档时，应分别检查原始内容和导出文件。
- [快速查看](../MacDownQuickLook/MPQuickLookRenderer.m) 只读入 4 MiB 以内的 UTF-8 普通文件，将原始 HTML 转义，图片显示替代文字。扩展不请求网络权限。解析嵌套上限为 32。此限制仅适用于访达预览。
- Xcode 在构建时将 [Preview.html](../MacDownQuickLook/Preview.html) 编入扩展。新版进程直接使用内置模板，应用被移动或改名后仍可渲染。扩展包里保留同一份 HTML 文件，供原路径覆盖安装后仍在运行的旧版进程读取。若旧版进程依赖的路径已经消失，需要等系统重新加载扩展。
- [MPRenderer.m](../MacDown/Code/Document/MPRenderer.m) 在后台按同一文本快照生成 HTML 和滚动定位点。代码围栏内的注释和行内图片不参与定位。两侧数量不一致时按滚动范围的比例同步。页面尺寸变化后重新测量，避免使用过期的文本位置。
- 命令行从所属应用启动，在启动完成、再次打开或激活时处理请求。终端面板直接检查安装目录，卸载前重新确认链接仍指向当前应用。帮助菜单打开独立临时副本，保留临时目录中已有的同名文件。

## 如何复测

先按[构建说明](../README.md)安装依赖。以下命令针对 Apple Silicon。Release 测试单独使用一个构建目录。分发时重新执行普通 Release 构建，避免包含 XCTest 的测试权限。

```sh
xcodebuild -workspace MacDown.xcworkspace -scheme MacDown \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath Build/DerivedData test -testLanguage en -testRegion US

xcodebuild -workspace MacDown.xcworkspace -scheme MacDown \
  -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath Build/ReleaseTests test -testLanguage zh-Hans -testRegion CN \
  ENABLE_TESTABILITY=YES GCC_SYMBOLS_PRIVATE_EXTERN=NO
```

| 操作 | 预期结果 |
| --- | --- |
| 在简体中文和英文环境依次打开帮助菜单的两项 | 标题和正文匹配当前语言。链接指向 HolgerZhang/macdown。使用默认设置时，指南显示两张图、两条公式和三个复选框。 |
| 打开[图表示例](../assets/demo.md)，保留默认的图表设置 | 五张图均有内容。改错其中一段语法，其他图和段落仍可见。 |
| 在只读目录打开带相对图片的文件，滚动包含代码注释和标题的长文档 | 同目录图片可见，目录中没有新增 HTML。连续向下滚动时预览位置不倒退。 |
| 手动预览模式下修改末行，直接导出 PDF | 文件包含修改后的末行。调整边距后，正文只应用一次页面边距。 |
| 在访达选中 Markdown 文件并按空格键 | 可见目录、表格和只读任务。用系统的 QLPreviewView 也可检查扩展输出。 |
| 保持旧版快速查看窗口打开，在原路径覆盖安装新版，再切换到另一篇长文 | 检查扩展进程号，确认旧进程仍在运行时能显示新文档的标题和末尾。关闭窗口后再预览第三篇文档。 |
| 在独立测试目录里用带内置模板的版本打开预览，再将 MacDown.app 替换成 MacDown+.app | 确认原路径已消失，切换到另一篇文档。原扩展进程仍能显示完整正文。 |
| 用 `macdown` 打开中文文件名、空格和 `? # %`，再输入管道文本 | 文件名保持完整。空输入不新建草稿，非空输入打开一篇可编辑文档。 |
| 在“关于”窗口、命令行与扩展信息中核对版本 | 应用名称为 MacDown+，三个构建号相同。贡献者姓名可点击。 |

## 安装程序

[安装程序](../Tools/Installer/main.swift)优先查找 `/Applications` 和 `~/Applications` 中的现有应用。首次安装使用可写的“应用程序”目录。发行版沿用 `com.uranusjr.macdown`、`x-macdown` 和 `~/Library/Application Support/MacDown`，既有设置、主题、样式和插件可继续使用。

- **替换**　等待目标应用退出，再核验新应用的签名、签名团队和版本。仅迁移指向原应用内命令的 `/opt/homebrew/bin/macdown` 或 `/usr/local/bin/macdown` 链接。操作失败时按相反顺序还原。两版并存时升级 MacDown+ 会保留 MacDown。
- **保留两者**　同时保留原应用和命令行链接。遇到同名应用时新副本按顺序命名，如 `MacDown+ 2.app`。
- **取消**　保持原状。安装程序使用当前用户权限。遇到不相关的同名文件、应用或符号链接会停止。

使用打包步骤生成的签名应用运行下列测试。测试只在临时目录中操作，旧版包由测试构造。请另用测试账户或虚拟机，在中英文界面分别试用三个选项，并检查运行中提示和真实旧版的命令行链接。

```sh
source Tools/utils.sh
version=$(get_short_version)
xcrun swiftc Tools/Installer/Install.swift Tools/Installer/Tests/main.swift \
  -o Build/installer-test
Build/installer-test "Build/$version/x86_64/MacDown+.app"
Build/installer-test "Build/$version/arm64/MacDown+.app"
```

## 打包与更新

主应用和安装程序共用 [AppIcon.icon](../MacDown/AppIcon.icon)。用 [Apple Icon Composer](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer) 编辑同组的 M 和短尖加号两个 SVG 图层。修改后检查浅色、深色和小尺寸预览。Xcode 和安装程序的打包脚本分别编译图标，生成外观资源和兼容旧系统的 ICNS。

在配置好 Developer ID Application 和项目 Sparkle 签名密钥的维护者电脑上执行 `python3 Tools/build_for_release.py`。如果有多个证书，用 `--identity` 指定完整名称。脚本分别编译Intel 版和 Apple 芯片版。后者需要[试点说明](#rust-与-swiftui-试点)中的 Rust 工具链。签名前会核对两份应用的版本、标识和更新公钥。两份应用分别从嵌套组件向外签名，创建 ZIP 并用 Sparkle 独立签名。脚本为每种架构编译安装程序，将对应的已签名应用嵌入其中，分别签名安装程序和只读 DMG。

| 包 | 可执行架构 | 本地应用路径 |
| --- | --- | --- |
| `Build/MacDownPlus-<version>-arm64.dmg` 和 `.zip` | Apple Silicon，arm64 | `Build/<version>/arm64/MacDown+.app` |
| `Build/MacDownPlus-<version>-x86_64.dmg` 和 `.zip` | Intel，x86_64 | `Build/<version>/x86_64/MacDown+.app` |

在同一提交和构建日期下检查产物。分发扩展应仅有 App Sandbox 和用户选中文件只读权限。还要将两个 ZIP 解压到不同目录，重复检查签名、架构、启动和打开文件。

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

脚本只在本机打包。发布前对两份最终应用完成实测，分别提交 Apple 公证、装订票据并验证。重新打包后重新执行 `Pods/Sparkle/bin/sign_update <最终 ZIP>`，使用最终签名和文件长度。对包含最终应用的两个 DMG 分别进行公证、装订和验证。在干净环境中挂载镜像并测试安装。发布四个附件后，以实际标签和文件名校对下载地址。每份更新清单按脚本输出顺序同时放入两个构建号相同的条目。第一个条目指向 arm64 ZIP 并设置 `<sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>`，第二个条目指向 x86_64 ZIP。预发行版本更新 [testing.xml](../Updates/testing.xml)，稳定版本同步更新 [stable.xml](../Updates/stable.xml) 和测试版清单。
