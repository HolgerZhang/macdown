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

# 维护分支从上游第 1111 次提交分出。Sparkle 只比较数字构建号。
function get_bundle_version() {
    local base count ahead
    base=$(git merge-base HEAD 3e2a2bf101c2 2>/dev/null || echo HEAD)
    count=$(git rev-list --count "$base") || return 1
    ahead=$(git rev-list --count "$base"..HEAD) || return 1
    if [ "$ahead" = 0 ]; then
        echo "$count"
    else
        echo "$count.$ahead"
    fi
}
