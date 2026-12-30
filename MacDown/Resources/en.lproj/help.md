# MacDown+ User Guide

[HolgerZhang/macdown](https://github.com/HolgerZhang/macdown) · [Releases](https://github.com/HolgerZhang/macdown/releases/latest) · [简体中文](https://github.com/HolgerZhang/macdown/blob/modernize/arm64/MacDown/Resources/zh-Hans.lproj/help.md)

Welcome to MacDown+, maintained by Holger Zhang. This guide is a Markdown document. Edit a heading or the list below and watch the preview change. Save a copy in your own folder to keep your edits.

- [x] Open a Markdown document
- [ ] Press Return at the end of this line to add a task
- [ ] Press Return on an empty item to finish the list

Enable list prefix completion in Editor settings. New tasks start unchecked even after a completed task. Edit `[x]`, `[X]` or `[ ]` in the source. Preview checkboxes are read-only. Press ⌘Z to undo the line break and prefix together.

## Editing and preview

Choose live preview or manual refresh in General settings. Press ⌘R to refresh manually. Move the editor to the right, drag the divider to adjust widths, or hide either pane. Synchronized scrolling follows headings and standalone images. Turn it off to scroll the preview independently.

Editor themes control the text and window appearance. Try Mou Night for a dark editor. Choose the CSS and code highlighting theme separately in Rendering settings. Reveal the corresponding folders in Finder to add editor themes (`.style`) or preview styles (`.css`).

## Markdown essentials

[John Gruber’s Markdown syntax guide](https://daringfireball.net/projects/markdown/syntax) covers the basics. Try the following examples in this document.

| Feature | Source | Tip |
|:--|:--|:--|
| Heading | `# Title` through `###### Title` | Underline a title with `===` or `---` for levels one and two |
| Bold | `**text**` or `__text__` | ⌘B |
| Italics | `*text*` or `_text_` | ⌘I |
| Link | `[Project](https://github.com/HolgerZhang/macdown "MacDown+")` | The title is optional |
| Email and URLs | `<name@example.com>` or `<https://example.com>` | Use angle brackets |
| Image | `![Description](images/photo.png)` | Relative paths start in the document folder |
| Divider | `***` or `---` | Leave a blank line above it |
| Table | `Left \| Right` | Use `:---`, `:---:` and `---:` to align left, center and right |

Leave a blank line between paragraphs. End a line with two spaces for a hard break, or enable literal newlines in Rendering settings. Wrap inline code in backticks. Use double backticks when the code itself contains a backtick. Indent a block by four spaces or one tab to show it as code.

### Lists, quotes and reference links

- Start a bullet with `-`, `+` or `*`.
    1. Use a number, a period and a space for an ordered item.
    2. Indent to nest a list.
- Reference links keep long URLs at the end of the file, as in [project source][source]. Images also accept `![Description][image-id]`.

> Start a quotation with `>`.
>
> > Add another `>` for a nested quotation.

## Optional syntax

Markdown settings include strikethrough `~~text~~`, underline `_text_`, highlight `==text==`, superscript `x^(2)`, emphasis within words, automatic links and footnotes[^example]. Enabling underline changes the meaning of single underscores. Smart punctuation converts straight quotes. The Quote extension takes precedence when enabled.

Enable the table of contents and type `[TOC]` in its own paragraph to create heading links. To display Jekyll front matter as a table, enable detection and put YAML between two lines of `---` at the start of the file.

### Code and diagrams

Enable fenced code blocks in Markdown settings. Enclose code in three backticks or tildes and add a language to the opening line. Code highlighting, Mermaid and Graphviz work offline. Turn a diagram option off in Rendering settings to see the source.

```swift
let editor = "MacDown+"
print(editor)
```

```mermaid
graph LR
  A[Write] --> B[Preview] --> C[Export]
```

```dot
digraph G { Notes -> HTML
             Notes -> PDF }
```

### Math

Enable math in Rendering settings to display TeX and MathML offline. Try the inline expression \\(a^2+b^2=c^2\\). You can also enable single dollar signs as inline delimiters. Here is a display equation.

\\[
  \sum_{k=1}^{n} k = \frac{n(n+1)}{2}
\\]

## Images, Quick Look and export

Save the document first, then drag images from its folder or a subfolder to keep relative paths. Drops from outside that folder or into unsaved documents embed image data. macOS can restrict access to manually linked files elsewhere. Remote images contact their servers.

Select a Markdown file in Finder and press Space to read text, tables and tasks in Quick Look. The preview is read-only and shows image descriptions. Printing and PDF export use Page Setup margins. HTML export offers style and highlighting options. The app disables document scripts in preview. Exported HTML preserves raw HTML, so inspect unfamiliar content before opening it in a browser.

## Versions and updates

About MacDown+ shows the version and build number. Check for Updates uses the [stable feed](https://github.com/HolgerZhang/macdown/blob/modernize/arm64/Updates/stable.xml) for this fork. Enabling pre-releases in General settings selects the [testing feed](https://github.com/HolgerZhang/macdown/blob/modernize/arm64/Updates/testing.xml). Choose Contribute to MacDown+ in the Help menu for the contribution guide.

[source]: https://github.com/HolgerZhang/macdown

[^example]: Footnote identifiers can be names or numbers. They are numbered in order of reference.
