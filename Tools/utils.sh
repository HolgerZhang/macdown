# First, check for git in $PATH
hash git 2>/dev/null || { echo >&2 "Git required, not installed.  Aborting build number update script."; exit 0; }

# Build version (closest-tag-or-branch "-" commits-since-tag "-" short-hash dirty-flag)
function get_build_version() {
    echo $(git describe --tags --always --dirty=+)
}

# Use the latest tag for short version (expected tag format "vn[.n[.n]]")
# or if there are no tags, we make up version 0.0.<commit count>
function get_short_version() {
    LATEST_TAG=$(git describe --tags --match 'v*' --abbrev=0 2>/dev/null) || LATEST_TAG="HEAD"
    if [ $LATEST_TAG = "HEAD" ]; then
        COMMIT_COUNT=$(git rev-list --count HEAD)
        LATEST_TAG="0.0.$COMMIT_COUNT"
        COMMIT_COUNT_SINCE_TAG=0
    else
        COMMIT_COUNT_SINCE_TAG=$(git rev-list --count ${LATEST_TAG}..)
        LATEST_TAG=${LATEST_TAG##v} # Remove the "v" from the front of the tag
    fi

    if [ $COMMIT_COUNT_SINCE_TAG = 0 ]; then
        SHORT_VERSION="$LATEST_TAG"
    else
        local tools_dir=$(dirname "${BASH_SOURCE[0]:-${(%):-%x}}")
        local next_version=$(cat "$tools_dir/version.txt")
        SHORT_VERSION="${next_version}d${COMMIT_COUNT_SINCE_TAG}"
    fi
    echo $SHORT_VERSION
}

# Count commits up to the branch point, then commits on this branch.
# A single-branch or shallow checkout may have no shared history with master.
function get_bundle_version() {
    local base count ahead
    base=$(git merge-base HEAD master 2>/dev/null ||
           git merge-base HEAD origin/master 2>/dev/null || echo HEAD)
    count=$(git rev-list --count "$base")
    ahead=$(git rev-list --count "$base"..HEAD)
    if [ "$ahead" = 0 ]; then
        echo "$count"
    else
        echo "$count.$ahead"
    fi
}
