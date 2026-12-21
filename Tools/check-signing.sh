#!/bin/sh
# Build phase: stop builds that would be signed ad-hoc.
#
# macOS ties Jitouch's Accessibility permission to the code signature. An
# ad-hoc signature changes with every build, so each rebuild silently loses
# the permission: the list in System Settings still shows Jitouch as allowed,
# but the event tap gets nothing. See "Code signing for development" in
# README.md and docs/adr/0001-code-signing-identities.md.
#
# CI builds (CI=true) are exempt; locally, set ALLOW_ADHOC_SIGNING = YES in
# Config/Local.xcconfig to build ad-hoc anyway.

if [ "$CODE_SIGN_IDENTITY" != "-" ] && [ -n "$CODE_SIGN_IDENTITY" ]; then
    if [ "$CODE_SIGN_IDENTITY" = "Apple Development" ] && [ -z "$DEVELOPMENT_TEAM" ]; then
        echo "error: Config/Local.xcconfig signs with \"Apple Development\" but sets no DEVELOPMENT_TEAM. See \"Code signing for development\" in README.md."
        exit 1
    fi
    exit 0
fi
if [ "$CI" = "true" ] || [ "$ALLOW_ADHOC_SIGNING" = "YES" ]; then
    echo "warning: Signing ad-hoc; macOS forgets the Accessibility permission after every build."
    exit 0
fi
echo "error: No signing identity: this build would be signed ad-hoc, and macOS would forget its Accessibility permission after every rebuild. Copy Config/Local.xcconfig.example to Config/Local.xcconfig and set your certificate and team (see \"Code signing for development\" in README.md), or set ALLOW_ADHOC_SIGNING = YES there."
exit 1
