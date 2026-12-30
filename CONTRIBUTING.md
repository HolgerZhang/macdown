# Contributing to MacDown+

[简体中文](CONTRIBUTING.zh-CN.md) · English · [Build and test](README.en.md) · [Review notes](docs/modernization.en.md)

[Holger Zhang](https://github.com/HolgerZhang) maintains this fork of [MacDown](https://github.com/MacDownApp/macdown). You can contribute a small reproduction, a regression test, a fix, a translation or an improved example.

## Preparing a change

1. Check [existing pull requests](https://github.com/HolgerZhang/macdown/pulls) for related work. Branch from `modernize/arm64` with the full project history.
2. Follow the [build instructions](README.en.md) and open `MacDown.xcworkspace`. Describe the expected result and reproduce the issue with a minimal document. Remove private paths and content.
3. Keep code, XIB and project file changes easy to review. When adapting another contribution, link its source, preserve credit and explain which behavior you retained or changed. Update the localized contributor lists in `MacDown/Localization/*.lproj/Credits.rtf` for new contributors.
4. Include the app version, build number, macOS version, processor, relevant preferences and test results. Mention cases you could not exercise. For an editor fix, check undo and the effect on the document. For preview changes, check manual refresh, export and read-only folders.
5. Submit the pull request to `HolgerZhang/macdown` with base `modernize/arm64`. Rebase onto the current target before submission. The maintainer may request a rebase or combine commits during review. Attribution is retained.

## Documentation and translations

Keep project documentation in Chinese and English with matching examples. The two Help menu documents are in [English](MacDown/Resources/en.lproj) and [Simplified Chinese](MacDown/Resources/zh-Hans.lproj). Open both guides from the menu in each language and verify the links and rendered examples. The [diagram examples](assets/demo.md) and [style generator guide](Tools/GitHub-style-generator/README.md) contain both languages in the same file. Keep upstream licenses in their original form.

## Objective-C style

These conventions apply to project sources. Leave third-party code in its original style.

- Use four spaces per indentation level and aim for 80 columns. A long URL in a comment may extend beyond the limit. Prefer stable short links when available, such as Stack Overflow question URLs without the title slug.
- Use Allman braces on separate lines. Omit braces for a single statement when all branches in the same conditional can do so. Keep braces consistent across branches.
- Use implicit Boolean checks for object presence and nonempty strings, such as `if (str.length)`. Compare explicitly with zero when the value is a coordinate or index.
- Put logical operators at the start of continued lines. Indent the continuation further when it could be confused with the body. Braces can clarify the distinction.

```objc
while (isEditing
       || isPrinting)
{
    [self refresh];
    [self updateTitle];
}

if (hasSelection
        || cursor.location == 0)
    [self selectLine];
```

Remove trailing spaces and end files with a newline. Xcode’s automatic trimming option helps with this.

## Commits

Use a concise first line, preferably 50 characters and at most 72. Explain the motivation in the body as needed. Small, focused commits make XIB and project conflicts easier to resolve. See [the commit message guidelines](https://tbaggery.com/2008/04/19/a-note-about-git-commit-messages.html).
