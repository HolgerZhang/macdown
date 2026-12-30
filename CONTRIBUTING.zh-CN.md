# 参与 MacDown+ 项目

简体中文 · [English](CONTRIBUTING.md) · [构建与测试](README.md) · [改动审查](docs/modernization.zh-CN.md)

[Holger Zhang](https://github.com/HolgerZhang) 维护这个源自 [MacDown](https://github.com/MacDownApp/macdown) 的分支。你可以提供复现示例、补充回归测试、修复代码、校对翻译或改进文档示例。

## 准备改动

1. 先看[现有拉取请求](https://github.com/HolgerZhang/macdown/pulls)，了解是否已有相关改动。从 `modernize/arm64` 创建分支，保留项目的完整历史。
2. 按[构建说明](README.md)准备环境并打开 `MacDown.xcworkspace`。说明预期结果，用最小文档复现问题。删除私人路径和敏感内容。
3. 让代码、XIB 和工程配置的变化便于逐项审阅。采用他人的改动时，附上来源、保留署名，并说明沿用或调整了哪些行为。遇到新贡献者，同步更新 `MacDown/Localization/*.lproj/Credits.rtf` 中的贡献者列表。
4. 写明应用版本、构建号、macOS 版本、处理器、相关设置、测试结果和未覆盖场景。编辑器修复请检查撤销及正文变化。预览改动请检查手动刷新、导出和只读目录。
5. 向 `HolgerZhang/macdown` 提交 PR，目标分支选 `modernize/arm64`。提交前将分支变基到最新目标。维护者可能在审阅中请求变基或合并提交，贡献者署名会保留。

## 文档与翻译

项目文档同时维护中文和英文，示例应保持一致。帮助菜单的两份文档分别放在[英文目录](MacDown/Resources/en.lproj)和[简体中文目录](MacDown/Resources/zh-Hans.lproj)。请在两种语言下从菜单打开两份指南，检查链接和渲染结果。[图表示例](assets/demo.md)和[样式生成工具说明](Tools/GitHub-style-generator/README.md)在同一文件中提供两种语言。上游许可证保留原文。

## Objective-C 风格

以下约定适用于项目代码。第三方代码沿用上游风格。

- 每级缩进四个空格，尽量控制在 80 列内。注释里的长网址可超出这一限制。有稳定短地址时优先采用，例如省去标题的 Stack Overflow 问题链接。
- 采用 Allman 风格，花括号独占一行。条件分支均只有一条语句时可以省略花括号，同一条件结构中的所有分支应保持一致。
- 判断对象是否存在、字符串是否非空时可用隐式布尔值，如 `if (str.length)`。判断坐标或索引是否等于零时显式比较。
- 跨行条件的逻辑运算符放在续行开头。续行和语句体容易混淆时，额外缩进续行。有花括号时可按可读性调整。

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

清除行尾多余空格，在文件末尾保留换行。可以在 Xcode 中开启自动清理行尾空格。

## 提交信息

首行尽量控制在 50 个字符以内，最长 72 个字符。需要时在正文补充动机。每次提交集中处理一个问题，便于解决 XIB 和工程文件冲突。可参考[提交信息指南](https://tbaggery.com/2008/04/19/a-note-about-git-commit-messages.html)。
