#!/bin/sh
# Xcode Cloud: runs after each xcodebuild action.
# After an archive for TestFlight, write the "What to Test" notes from the
# commits since the previous tag, so testers see what changed in this build.
set -eu

if [ "${CI_XCODEBUILD_ACTION:-}" != "archive" ] || [ -z "${CI_APP_STORE_SIGNED_APP_PATH:-}" ]; then
    exit 0
fi

notes_dir="$CI_PRIMARY_REPOSITORY_PATH/ios/TestFlight"
mkdir -p "$notes_dir"

cd "$CI_PRIMARY_REPOSITORY_PATH"
# Xcode Cloud clones shallow; fetch tags and enough history for the log.
git fetch --quiet --tags --deepen=200 origin 2>/dev/null || true

last_tag="$(git describe --tags --abbrev=0 HEAD 2>/dev/null || true)"
if [ -n "$last_tag" ]; then
    changes="$(git log --no-merges --pretty='- %s' "$last_tag..HEAD" 2>/dev/null | head -n 20 || true)"
else
    changes="$(git log --no-merges --pretty='- %s' -n 15 2>/dev/null || true)"
fi
[ -n "$changes" ] || changes="- $(git log -1 --pretty='%s')"

commit="$(git rev-parse --short HEAD)"

{
    echo "Build ${CI_BUILD_NUMBER:-?} from ${CI_BRANCH:-main} ($commit)"
    echo
    echo "$changes"
} > "$notes_dir/WhatToTest.en-US.txt"

{
    echo "Build ${CI_BUILD_NUMBER:-?} aus ${CI_BRANCH:-main} ($commit)"
    echo
    echo "$changes"
} > "$notes_dir/WhatToTest.de-DE.txt"

echo "TestFlight notes written to $notes_dir"
