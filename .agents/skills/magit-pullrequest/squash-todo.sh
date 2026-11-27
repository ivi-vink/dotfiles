#!/bin/sh
# GIT_SEQUENCE_EDITOR: squash every pick into the first one, then run
# $SQUASH_EXEC to write the combined message.
set -eu
awk -v cmd="$SQUASH_EXEC" '/^pick / && seen++ { sub(/^pick/, "fixup") } { print } END { print "exec " cmd }' "$1" > "$1.tmp"
mv -f "$1.tmp" "$1"
