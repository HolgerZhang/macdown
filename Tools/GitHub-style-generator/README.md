# GitHub 样式生成器 / GitHub style generator

## 简体中文

此工具用 Dart Sass 编译 `primer-markdown`，将选择器从 `.markdown-body` 改成 `body`，输出 `MacDown/Resources/Styles/GitHub-2020.css`。在仓库根目录执行下方命令。修改依赖时，请同时检查 `package.json`、`package-lock.json` 和最终的打印样式。`make clean` 会删除生成的 CSS。

## English

This tool compiles `primer-markdown` with Dart Sass, replaces the `.markdown-body` selector with `body` and writes `MacDown/Resources/Styles/GitHub-2020.css`. Run the commands below at the repository root. When updating dependencies, review `package.json`, `package-lock.json` and the resulting print styles together. The `make clean` target removes the generated CSS.

```sh
npm ci --prefix Tools/GitHub-style-generator
make -C Tools/GitHub-style-generator
```
