#!/bin/sh
# Builds webkit-libobjc in the current directory.
# Usage: build.sh <SDK> <directory with the ld64 "ld" symlink> [clang target]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sdk=$1; ldDir=$2; target=${3:-x86_64-apple-macos10.15}
cc="clang -target $target -isysroot $sdk -B $ldDir -D__DARWIN_ONLY_UNIX_CONFORMANCE=1"
# a WebKit look-alike that defines the libobjc symbols, so the program binds them to WebKit's ordinal
$cc -dynamiclib -install_name /System/Library/Frameworks/WebKit.framework/Versions/A/WebKit -o WebKit "$here/webkit-libobjc-stub.c"
$cc -o webkit-libobjc "$here/webkit-libobjc.c" WebKit
