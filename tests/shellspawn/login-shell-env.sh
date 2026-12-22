#!/bin/bash
# Copyright (C) 2026 Lubos Dolezel
#
# Run on the host with a Darling prefix installed (it uses `darling shell`).
# Inside `darling shell`, SHELL is the account's login shell from the prefix's
# passwd, as login(1) sets it, and names an executable in the prefix. The
# host's SHELL is set to a path that exists nowhere, so a forwarded host value
# shows. Both the interactive login shell and a program given on the command
# line get it.
set -u

tmp=$(mktemp -d /tmp/login-shell-env.XXXXXX) || exit 1
trap 'rm -rf "$tmp"' EXIT
report='echo "shell=$SHELL"; grep "^$(id -un):" /etc/passwd | cut -d: -f7 | sed "s/^/account=/"; [ -x "$SHELL" ] && [ -f "$SHELL" ] && echo executable=yes'
printf '%s\n' "$report" > "$tmp/commands"

fail=0
check() {
	if [ "$2" = "$3" ]; then
		echo "ok: $1"
	else
		echo "FAIL: $1: expected '$3', got '$2'"
		fail=1
	fi
}

verify() {
	local shell account
	shell=$(sed -n -e 's/^shell=//p' "$tmp/out")
	account=$(sed -n -e 's/^account=//p' "$tmp/out")
	check "$1: SHELL is set" "$([ -n "$shell" ] && echo yes)" yes
	check "$1: SHELL is not the host's" "$([ "$shell" != /host/only/shell ] && echo yes)" yes
	check "$1: SHELL is an executable file" "$(sed -n -e 's/^executable=//p' "$tmp/out")" yes
	if [ -n "$account" ] && [ "$shell" != /bin/zsh ]; then
		check "$1: SHELL is the account's shell" "$shell" "$account"
	fi
}

SHELL=/host/only/shell timeout 90 darling shell < "$tmp/commands" > "$tmp/out" 2>&1
verify "login shell"

SHELL=/host/only/shell timeout 90 darling shell /bin/sh -c "$report" > "$tmp/out" 2>&1
verify "command"

exit $fail
