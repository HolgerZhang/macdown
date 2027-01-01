# MacDown+ User Guide

[HolgerZhang/macdown](https://github.com/HolgerZhang/macdown) · [Releases](https://github.com/HolgerZhang/macdown/releases/latest) · [简体中文](https://github.com/HolgerZhang/macdown/blob/modernize/arm64/MacDown/Resources/zh-Hans.lproj/help.md)

Welcome to MacDown+, maintained by Holger Zhang. This guide opens in preview only. To try editing Markdown, choose View → Restore Editor Pane and change a heading or the list below. Save a copy in your own folder to keep your edits.

- [x] Open a Markdown document
- [ ] Press Return at the end of this line to add a task
- [ ] Press Return on an empty item to finish the list

Enable list prefix completion in Editor settings. New tasks start unchecked even after a completed task. Edit `[x]`, `[X]` or `[ ]` in the source. Preview shows read-only checkboxes by default. Press ⌘Z to undo the line break and prefix together.

## Editing and preview

Press ⌘, to open Settings and search by name. Enable manual rendering in Preview & Export and press ⌘R to refresh. Swap the panes or drag the divider to resize them. In General, choose a default layout or prefer tabs when opening documents.

### Appearance and themes

Choose System to update open documents when macOS changes appearance. Configure editor, preview and code themes for Light and Dark separately. The sample shows the selected combination. Existing personalized choices stay available under Custom. Use Theme files and Style files to locate the folders for `.style` and `.css` files.

### Navigation and shortcuts

| Action | How |
| --- | --- |
| Show the outline | Click the sidebar button on the left of the toolbar or press ⌃⌘S, then select a heading. Click again to hide the sidebar |
| Browse a folder | Choose File → Open Folder or select Files in the sidebar |
| Go to a source line | Press ⌘L to see the current line and total count. Enter a line number and press Return to jump, or Esc to cancel. Soft wraps do not count |
| Search the preview | Press ⇧⌘F. Return finds the next match, ⇧Return the previous one. Press Esc or click Done to close search and clear the highlight |
| Zoom this document | ⌥⌘= zooms in, ⌥⌘- zooms out and ⌥⌘0 restores actual size |

Use View to toggle line numbers and invisible characters. Synchronized scrolling in Preview & Export aligns the panes at headings and standalone images. Turn it off to scroll independently.

Press ⌥⌘[ or ⌥⌘] to move to the previous or next heading. With synchronized scrolling enabled, clicking a table of contents entry also moves the editor to that heading.

Use `[Trip](#trip-notes)` to link to a heading named “Trip Notes” or `[Trip](notes.md#trip-notes)` to open it in another Markdown file. Use lowercase letters and replace spaces with hyphens. Repeated headings get the suffixes `-1`, `-2` and so on.

Enable external reload in General to refresh unedited files changed by another app. Local edits and text being composed are kept. Use General to export your settings and import them on another Mac. Copy custom theme and CSS files separately.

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

Leave a blank line between paragraphs. End a line with two spaces for a hard break, or enable literal newlines in Markdown settings. Wrap inline code in backticks. Use double backticks when the code itself contains a backtick. Indent a block by four spaces or one tab to show it as code.

### Editing tables

Click the table button in the toolbar or choose Format → Insert or Edit Table. Set the dimensions at the top and choose alignment above each column. Use the row number or column menu to insert and delete rows and columns. Place the cursor in an existing table to edit it. Press ⌘Z to undo the whole change.

Copying from the editor puts both Markdown and plain text on the clipboard.

### Lists, quotes and reference links

- Start a bullet with `-`, `+` or `*`.
    1. Use a number, a period and a space for an ordered item.
    2. Indent to nest a list.
- Reference links keep long URLs at the end of the file, as in [project source][source]. Images also accept `![Description][image-id]`.

> Start a quotation with `>`.
>
> > Add another `>` for a nested quotation.

## Optional syntax

Enable Recognize YAML front matter in Markdown settings. Turn on Collapse YAML front matter to show the fields only when you expand the heading in the preview.

Markdown settings include strikethrough `~~text~~`, underline `_text_`, highlight `==text==`, superscript `x^(2)`, emphasis within words, automatic links and footnotes[^example]. Enabling underline changes the meaning of single underscores. Smart punctuation converts straight quotes. The Quote extension takes precedence when enabled.

Enable the table of contents and type `[TOC]` in its own paragraph to create heading links. To display Jekyll front matter as a table, enable detection and put YAML between two lines of `---` at the start of the file.

### Code and diagrams

Enclose code in three backticks or tildes and add a language to the opening line. Mermaid and Graphviz are enabled by default and work offline. In Preview & Export you can enable code highlighting or turn off diagrams to see their source.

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

TeX and MathML render offline by default. Try the inline expression \\(a^2+b^2=c^2\\). You can also enable single dollar signs as inline delimiters. Here is a display equation.

\\[
  \sum_{k=1}^{n} k = \frac{n(n+1)}{2}
\\]

## Images, Quick Look and export

Press ⌘V to paste a screenshot. Choose where to save PNG files under Settings → Editor → Save pasted images in.

- **Document folder** (default) keeps images next to your Markdown file.
- **`.assets` in document folder** creates a hidden subfolder on the first paste. Move it along with the document.
- **System cache** uses an absolute path on this Mac. Use it for temporary images, as macOS may clear the cache and break the links.

The first two options use relative links in saved documents and embed images in untitled documents. Undo removes the reference and leaves any saved PNG on disk.

Save the document first, then drag images from its folder or a subfolder to keep relative paths. Drops from outside that folder or into unsaved documents embed image data. macOS can restrict access to manually linked files elsewhere. Remote images contact their servers.

Select a Markdown file in Finder and press Space to read text, tables and tasks in Quick Look. The preview is read-only and shows image descriptions. Printing and PDF export use Page Setup margins. HTML export offers style and highlighting options. The app disables document scripts in preview. Exported HTML preserves raw HTML, so inspect unfamiliar content before opening it in a browser.

Long lines in code blocks wrap when printed. Preview & Export has separate switches for wrapping in the preview, numbering PDF pages and starting each level-one heading on a new page.

After exporting HTML or PDF, press ⌃⌘E or choose File → Export Again to update your last export. Each open document remembers its destination and HTML options. If the exported file moves or changes, the save panel opens again.

Install `macdown` in Terminal settings. Give the output path first and the input path second. If the destination already exists, the command exits with an error.

```sh
macdown --export "Reading notes.pdf" "Reading notes.md"
macdown --export "Reading notes.html" "Reading notes.md"
```

## Versions and updates

Settings → About shows the version, build number and project links. Open Settings → Updates to check manually or turn on automatic checks. The default is the [stable feed](https://github.com/HolgerZhang/macdown/blob/modernize/arm64/Updates/stable.xml) for this fork. Turning on Include pre-releases in updates selects the [testing feed](https://github.com/HolgerZhang/macdown/blob/modernize/arm64/Updates/testing.xml). Choose Contribute to MacDown+ in the Help menu for the contribution guide.

[source]: https://github.com/HolgerZhang/macdown

[^example]: Footnote identifiers can be names or numbers. They are numbered in order of reference.
