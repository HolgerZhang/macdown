# MacDown+ 使用指南

[HolgerZhang/macdown](https://github.com/HolgerZhang/macdown) · [正式版](https://github.com/HolgerZhang/macdown/releases/latest) · [English](https://github.com/HolgerZhang/macdown/blob/modernize/arm64/MacDown/Resources/en.lproj/help.md)

欢迎使用由 Holger Zhang 维护的 MacDown+。这份指南本身就是一篇 Markdown 文档。试着修改编辑区中的标题或下面的列表，观察预览的变化。需要保留练习内容时，请另存为自己的文件。

- [x] 打开一篇 Markdown 文档
- [ ] 在这一行末尾按回车键，添加新任务
- [ ] 在空任务上再按一次回车键，结束列表

在编辑设置中开启列表前缀补全后，已完成的任务也会续写为未完成的任务。用 `[x]`、`[X]` 或 `[ ]` 编辑状态。预览中的复选框只读。按 ⌘Z 可以一次撤销换行和新标记。

## 编辑与预览

在通用设置中选择自动预览或手动刷新。手动模式下按 ⌘R 更新预览。可以把编辑器放在右侧，拖动分隔条调整宽度，或隐藏任一面板。打开同步滚动时，预览会跟随编辑器中的标题和独立图片。关闭它后可以单独滚动预览。

编辑器主题控制字体、文字和窗口外观。试试深色主题 Mou Night。在渲染设置中单独选择预览的 CSS 和代码高亮主题。使用“在访达中显示”找到样式文件夹。编辑器主题使用 `.style`，预览样式使用 `.css`。

## 常用 Markdown 语法

[John Gruber 的 Markdown 语法说明](https://daringfireball.net/projects/markdown/syntax)介绍了基础规则。下表列出了可以直接在本文尝试的写法。

| 用途 | 写法 | 提示 |
|:--|:--|:--|
| 标题 | `# 标题` 到 `###### 标题` | 一、二级标题也可在下一行加 `===` 或 `---` |
| 粗体 | `**文字**` 或 `__文字__` | ⌘B |
| 斜体 | `*文字*` 或 `_文字_` | ⌘I |
| 链接 | `[项目](https://github.com/HolgerZhang/macdown "MacDown+")` | 标题可省略 |
| 邮件和网址 | `<name@example.com>` 或 `<https://example.com>` | 尖括号内可使用邮箱或网址 |
| 图片 | `![说明](images/photo.png)` | 相对路径从文档所在目录开始 |
| 分隔线 | `***` 或 `---` | 上方留空行 |
| 表格 | `左 \| 右` | 分隔行的 `:---`、`:---:` 和 `---:` 分别表示左、中、右对齐 |

空行开始新段落。行尾加两个空格再换行可以强制断行。渲染设置还可以把每次换行都显示成断行。用一对反引号标记行内代码，内容含反引号时可改用两对。缩进四个空格或一个 Tab 可以创建代码块。

### 列表、引用与引用式链接

- 用 `-`、`+` 或 `*` 开始无序列表。
    1. 用数字、句点和空格开始有序列表。
    2. 缩进一层即可嵌套。
- 引用式链接把较长的地址集中放在文末，例如[项目源码][source]。图片同样支持 `![说明][image-id]`。

> 用 `>` 开始引用。
>
> > 再加一层 `>` 可以嵌套引用。

## 扩展语法

Markdown 设置中可以分别启用删除线 `~~文字~~`、下划线 `_文字_`、高亮 `==文字==`、上标 `x^(2)`、单词内强调、自动链接和脚注[^example]。启用下划线后，单下划线的含义会改变。智能标点会转换直引号，启用引号标记时后者优先。

启用目录功能后，在独立段落中输入 `[TOC]`。目录中的链接可跳转到标题。启用 Jekyll 页首元数据后，用两行 `---` 包围文件开头的 YAML，预览会显示为表格。

### 代码与图表

在 Markdown 设置中开启围栏代码块。用三个反引号或三个波浪号包围代码，首行注明语言。渲染设置中的代码高亮、Mermaid 和 Graphviz 都可以离线使用。关闭图表功能时会显示源码。

```swift
let editor = "MacDown+"
print(editor)
```

```mermaid
graph LR
  A[编写] --> B[预览] --> C[导出]
```

```dot
digraph G { "笔记" -> "HTML"
             "笔记" -> "PDF" }
```

### 数学公式

在渲染设置中开启数学支持即可离线查看 TeX 和 MathML。行内示例为 \\(a^2+b^2=c^2\\)。还可以启用单美元符号作为行内分隔符。下面是一条独立公式。

\\[
  \sum_{k=1}^{n} k = \frac{n(n+1)}{2}
\\]

## 图片、快速查看与导出

保存文档后从同目录或子目录拖入图片，可以保留相对路径。跨目录拖入图片或向未保存的文档拖入图片时，图片数据会嵌入 Markdown。手写的外部图片链接可能受系统读取权限影响，网络图片会访问对应服务器。

在访达中选中 Markdown 文件并按空格键，可以通过快速查看阅读正文、表格和任务列表。快速查看只读，图片显示替代文字。打印和 PDF 导出使用页面设置中的边距。导出 HTML 时可以选择包含样式或语法高亮。预览会关闭文档脚本，导出的 HTML 会保留原始 HTML，请先检查不熟悉的内容再用浏览器打开。

## 版本和更新

在“关于 MacDown+”中查看版本和构建号。检查更新会读取本项目的[稳定版清单](https://github.com/HolgerZhang/macdown/blob/modernize/arm64/Updates/stable.xml)。在通用设置中勾选包含预发行版本后会改读[测试版清单](https://github.com/HolgerZhang/macdown/blob/modernize/arm64/Updates/testing.xml)。从“帮助”菜单选择“参与 MacDown+ 项目”可以查看贡献指南。

[source]: https://github.com/HolgerZhang/macdown

[^example]: 脚注可以用名称或数字标记，按正文引用顺序编号。
