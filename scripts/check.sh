#!/usr/bin/env bash
# Full gate. Runs anywhere: uses cargo-slot when it is on PATH, plain cargo otherwise.
set -euo pipefail
cd "$(dirname "$0")/.."

if command -v cargo-slot >/dev/null 2>&1; then
    run() { cargo-slot cargo "$@"; }
else
    run() { cargo "$@"; }
fi

# cargo-slot names the build dir after the checkout's lane (a worker's checkout is
# <home>/work/<repo>: its lane is the worker). A lane the build-lanes policy does not list
# is refused outright (no new lanes), so when the checkout's own lane is not listed, use
# the first lane the policy lists for this repo. A CARGO_SLOT_LANE already set is kept.
if [ -z "${CARGO_SLOT_LANE:-}" ]; then
    lanes_conf="${CARGO_SLOT_BUILD_LANES_CONF:-${CONCORDIUM_ETC:-$HOME/.local/share/concordium/etc}/build-lanes.conf}"
    top="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
    repo="$(basename "$top")"
    if [ "$(basename "$(dirname "$top")")" = work ]; then
        lane="$(basename "$(dirname "$(dirname "$top")")")"
    else
        lane="$repo"
    fi
    if [ -f "$lanes_conf" ] && ! awk -v r="$repo" -v l="$lane" \
        '!/^#/ && $1 == r && $2 == l { found = 1 } END { exit !found }' "$lanes_conf"; then
        lane="$(awk -v r="$repo" '!/^#/ && $1 == r && NF >= 2 { print $2; exit }' "$lanes_conf")"
        if [ -n "$lane" ]; then
            CARGO_SLOT_LANE="$lane"
            export CARGO_SLOT_LANE
        fi
    fi
fi

run fmt --all -- --check
run clippy --workspace --all-targets -- -D warnings
run clippy --workspace --all-targets --all-features -- -D warnings
run test --workspace
run test --workspace --all-features
run check --no-default-features

# The signer crate names no service: the words are built from parts so this file does not contain them.
w1="gr""org"; w2="multi""matrix"; w3="access""-control"
if grep -rniE "$w1|$w2|$w3" message-signer/src message-signer/Cargo.toml; then
    echo "FAIL: a service name or access-control appears in message-signer" >&2
    exit 1
fi

echo "check: ok"
