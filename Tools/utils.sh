# Git 描述仅用于定位源码，不参与更新比较。
function get_build_version() {
    git describe --tags --always --dirty=+
}

# 固定上游 v0.8.0d71 的提交，fork 缺少标签或新增标签都不影响开发编号。
function get_short_version() {
    local serial
    serial=$(git rev-list --count ff7e56438b03..HEAD 2>/dev/null ||
             git rev-list --count HEAD) || return 1
    printf '%s-0d%s\n' "$(date +%y.%m.%d)" "$serial"
}

# 应用、Quick Look 与命令行使用同一个整数构建号，供 Sparkle 比较。
function get_bundle_version() {
    git rev-list --count HEAD
}
