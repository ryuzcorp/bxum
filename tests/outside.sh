#!/usr/bin/env bash
# Builds and visits two projects outside the workspace that take the packages from Git at HEAD, as
# users do: Blood checks namespaces, capabilities and privacy of a fetched package only there.
# What is not committed is not tested.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
rev=$(git -C "$repo" rev-parse HEAD)
work=$(mktemp -d)
server=
url=http://127.0.0.1:3000
export BLOOD_PKG_ALLOW_LOCAL=1

fail() { echo "FAIL: $1" >&2; exit 1; }
stop() { [[ -z $server ]] || { kill "$server" 2>/dev/null; wait "$server" || true; }; server=; }
trap 'stop; rm -rf "$work"' EXIT

toolchain=$(sed -n 's/.*toolchain: *"\(.*\)".*/\1/p' "$repo/workspace.blood")

# project NAME [FIELD]: a package file with the Dep lines from stdin, in $work/NAME.
project() {
    mkdir -p "$work/$1/src"
    { echo "Package {"; echo "    name: \"$1\""; echo '    src: "src"'; echo "    toolchain: \"$toolchain\""
      echo "    deps: ["; cat; echo "    ]"; echo "    ${2:-}"; echo "}"; } >"$work/$1/package.blood"
}
# run NAME ENTRY: builds the project and starts it.
run() {
    cd "$work/$1"
    blood pkg lock && blood check && blood build "$2" --release -o "$work/$1/app" || fail "$1 does not build"
    ./app 2>/dev/null &
    server=$!
    for _ in $(seq 50); do curl -s -m 1 -o /dev/null "$url/" && return; sleep 0.1; done
    fail "$1 did not start"
}
expect() { [[ $2 == *"$3"* ]] || fail "$1: expected '$3', got '$2'"; }

# The first example of the README with the dependencies it names.
grep '^Dep {' "$repo/README.md" | sed "s#https://[^\"]*#file://$repo#; s/tag: \"[^\"]*\"/rev: \"$rev\"/" | project readme
awk '/^```blood/ { on = 1; next } /^```/ { if (on) exit } on' "$repo/README.md" >"$work/readme/src/main.blood"
run readme "$(sed -n 's/^namespace //p' "$work/readme/src/main.blood").main"
expect "README: /" "$(curl -s "$url/")" "Hello, World!"
expect "README: /users/7" "$(curl -s "$url/users/7")" "user 7"
stop

# Every package, with the capabilities it asks for.
for dir in "$repo"/pkg/*/; do
    name=$(sed -n 's/^    name: "\(.*\)"/\1/p' "$dir/package.blood")
    caps=$(sed -n 's/^    \(caps: \[.*\]\)$/\1/p' "$dir/package.blood")
    ffi=
    if grep -q '^    ffi:' "$dir/package.blood"; then ffi=", allow_ffi: true"; fi
    echo "Dep { name: \"$name\", source: .Git { url: \"file://$repo\", rev: \"$rev\", path: \"pkg/$(basename "$dir")\" }, $caps$ffi }"
    # What a package takes from others, the project has to name as well.
    grep '^ *Dep { .*source: ' "$dir/package.blood" || true
done >"$work/deps"
project outside "ffi: Ffi {}" <"$work/deps"
cp "$repo/tests/outside/main.blood" "$work/outside/src/"
mkdir "$work/outside/www" && echo "a file" >"$work/outside/www/a.txt"
run outside outside.main
expect "CORS" "$(curl -s -i -H 'Origin: http://a' "$url/")" "access-control-allow-origin: *"
expect "peer" "$(curl -s "$url/ip")" "from 127.0.0.1:"
expect "typed path" "$(curl -s "$url/users/7")" "user 7"
expect "bad path" "$(curl -s "$url/users/x")" "Cannot parse \`id\`"
expect "file" "$(curl -s "$url/static/a.txt")" "a file"
expect "Inertia" "$(curl -s "$url/page")" '"component":"Home"'
upgrade() {
    curl -s -i -m 1 -H 'Connection: Upgrade' -H 'Upgrade: websocket' -H 'Sec-WebSocket-Version: 13' \
        -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' --output - "$url/$1" | tr -d '\0' || true
}
expect "WebSocket" "$(upgrade ws)" "101 Switching Protocols"
expect "event WebSocket" "$(upgrade events)" "hello"
stop

# The routes that wait.
project async "ffi: Ffi {}" <"$work/deps"
cp "$repo/examples/async/src/main.blood" "$work/async/src/"
run async async.main
expect "async" "$(curl -s "$url/users/1")" "user 1 is bob"
stop
echo "ok: projects outside the workspace build and run with the packages at ${rev:0:7}"
