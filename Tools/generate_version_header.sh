#!/bin/bash
set -eu

source "$(dirname "$0")/utils.sh"

SHORT_VERSION=$(get_short_version)
BUNDLE_VERSION=$(get_bundle_version)

header="#ifndef VERSION_H
#define VERSION_H

static const char * const kMPApplicationShortVersion = \"$SHORT_VERSION\";
static const char * const kMPApplicationBundleVersion = \"$BUNDLE_VERSION\";

#endif"

if ! printf '%s\n' "$header" | cmp -s - version.h; then
    printf '%s\n' "$header" > version.h
fi
