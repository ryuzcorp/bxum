#!/usr/bin/env bash
# Runs the examples, given the directory with the built programs, and asks each what its header says to
# ask. Those with a database run when DATABASE_URL and REDIS_URL are set.
set -euo pipefail
programs=$(realpath "$1")
cd "$(dirname "$0")/.."
url=http://localhost:3000
json='content-type: application/json'
dir=$(mktemp -d)
server=

fail() { echo "FAIL: $1" >&2; [[ ! -s $dir/log ]] || cat "$dir/log" >&2; exit 1; }
cleanup() { [[ -z $server ]] || kill -9 "$server" 2>/dev/null || true; rm -rf "$dir"; }
trap cleanup EXIT

# Runs an example in $dir or $where until `stop`, and waits for its port.
run() {
    name=$1
    (cd "${where:-$dir}" && exec "$programs/$name") >"$dir/log" 2>&1 &
    server=$!
    for _ in $(seq 100); do
        if (exec 3<>"/dev/tcp/127.0.0.1/${port:-3000}") 2>/dev/null; then return; fi
        kill -0 "$server" 2>/dev/null || fail "$name ended"
        sleep 0.05
    done
    fail "$name does not listen"
}
stop() {
    kill -TERM "$server"
    wait "$server" || fail "$name: SIGTERM: exit $?"
    server=
}
# What curl prints has to match a pattern.
ask() {
    local wanted=$1 got
    shift
    got=$(curl -s -m 20 "$@") || fail "$name: curl $*: exit $?"
    # shellcheck disable=SC2053
    [[ $got == $wanted ]] || fail "$name: curl $*: got: $got"
}
# What the example printed has to hold a text.
logged() { grep -qF -- "$1" "$dir/log" || fail "$name did not print: $1"; }

for name in no_server unix_domain_socket; do
    [[ $("$programs/$name") == *"200"*"Hello, World!"* ]] || fail "$name"
done

run hello_world; ask 'Hello, World!' $url; stop
run async
ask 'Hello, World!' $url; ask 'user 1 is bob' $url/users/1; ask '3000 says: HTTP/1.1 200 OK' $url/ask/3000
stop
run error_response
ask '*500*it failed!' -i $url; ask '21' $url/half/42; ask '*500*' -i $url/half/x
stop
run compression
ask '{"name":"foo"}' $url --compressed -H "$json" -d '{"name":"foo"}'
echo '{"name":"foo"}' | gzip >"$dir/gz"
ask '{"name":"foo"}' $url -H "$json" -H 'content-encoding: gzip' --data-binary "@$dir/gz"
stop
run consume_body; ask '' -X POST $url -d 'some text'; stop
logged 'the middleware saw 9 bytes: some text'; logged 'the handler saw 9 bytes'
run cors; ask '*fetch(*' $url; ask '*allow-origin: http://localhost:3000*"one"*' -i localhost:4000/json -H "origin: $url"; stop
run customize_extractor_error
ask '*422*with_rejection*' -i $url/with-rejection -H "$json" -d '{}'
ask '*400*custom_extractor*' -i $url/custom-extractor -H "$json" -d '{'
ask '*415*derived*' -i $url/derived -d 'text'
stop
run customize_path_rejection; ask '{"user_id":1,"team_id":2}' $url/users/1/teams/2; ask '*400*user_id*' -i $url/users/foo/teams/2; stop
run dependency_injection
id=$(curl -s $url/trait/users -H "$json" -d '{"name":"ann"}' | sed 's/.*"id":"\([^"]*\)".*/\1/')
ask '*"ann"*' "$url/trait/users/$id"; ask '*"ann"*' "$url/service/users/$id"
stop
run error_handling
for wanted in 200 200 500 200; do ask "*$wanted*" -i $url/users -H "$json" -d '{"name":"ann"}'; done
ask '*422*' -i $url/users -H "$json" -d '{}'
stop
logged 'failed to get time'
run form; ask "email='bar@axum'*" $url -d 'name=foo&email=bar@axum'; stop
run global_404_handler; ask '*404*nothing to see here' -i $url/nowhere; stop
run graceful_shutdown
curl -s -m 20 -o /dev/null -w '%{http_code}' $url/slow >"$dir/slow" & slow=$!
sleep 0.5
stop
wait $slow || true
[[ $(<"$dir/slow") == 200 ]] || fail "graceful_shutdown: the running request was lost"
run handle_head_request; ask '*header from GET*body from GET' -i $url/get-head; ask '*header from HEAD*' -I $url/get-head; stop
run key_value_store
ask '' $url/foo -d 'hello'; ask 'hello' $url/foo; ask 'foo' $url/keys
ask '' -X DELETE $url/admin/key/foo -H 'authorization: Bearer secret-token'; ask '' $url/keys
stop
run multipart_form; ask '*README.md*bytes*LICENSE*' $url -F file=@README.md -F file=@LICENSE; stop
run parse_body_based_on_content_type; ask 'foo is bar' $url -H "$json" -d '{"foo":"bar"}'; ask 'foo is bar' $url -d 'foo=bar'; stop
run print_request_response; ask 'Hello, World!' $url -d '{"foo":"bar"}'; stop
logged 'request body = {"foo":"bar"}'; logged 'response body = Hello'
run request_id; ask '*x-request-id: ????????-*' -i $url; ask '*x-request-id: my-own*' -i $url -H 'x-request-id: my-own'; stop
run routes_close_together; ask 'Hi from *POST /foo*' -X POST $url/foo; stop
run validator; ask 'Hello, LT!' "$url?name=LT"; ask '*400*' -i "$url?name="; stop
run versioning; ask '*V1' $url/v1/foo; ask '*404*' -i $url/v4/foo; stop
run templates; ask '*<li>routing</li>*' $url; ask '*Hello, &lt;b&gt;you&lt;/b&gt;!*' "$url/greet/%3Cb%3Eyou%3C%2Fb%3E"; stop
run chat; ask '*WebSocket*' $url; stop
run todos; ask '*201*"id":1*' -i -X POST $url/todos -H "$json" -d '{"text":"x"}'; ask '*"text":"x"*' "$url/todos?limit=10"; stop
run tracing; ask '*Hello*' $url; stop
logged 'method=GET'

run sse
events=$(curl -sN -m 1.5 $url/sse || true)
[[ $events == *'data: hi!'*'data: hi!'* ]] || fail "sse: $events"
stop
where=$PWD run static_file_server
ask 'console.log*' $url/plain/assets/script.js; ask '*404*Hi from index.html*' -i $url/spa/assets/missing.js
ask 'console.log*' $url/root/script.js; ask 'Not found' $url/handler/missing.js; ask 'Hi from index.html*' $url/file
stop
run stream_to_file
head -c 5000000 /dev/urandom >"$dir/big"
ask '5000000 bytes' $url/file/one --data-binary "@$dir/big"; ask '*303*' -i $url -F "file=@$dir/big;filename=two"
cat "$dir/uploads/one" "$dir/uploads/two" | cmp - <(cat "$dir/big" "$dir/big") || fail "stream_to_file: not what was sent"
ask '*400*' -i $url/file/..%2Fthree --data-binary x
stop
run prometheus_metrics; ask '' $url/fast; ask '*http_requests_total{method="GET",path="/fast",status="200"} 1*' localhost:3001/metrics; stop
export JWT_SECRET=0123456789abcdef0123456789abcdef
run jwt_auth
token=$(curl -s $url/authorize -H "$json" -d '{"client_id":"foo","client_secret":"bar"}' | sed 's/.*"access_token":"\([^"]*\)".*/\1/')
ask '*b@b.com*' $url/protected -H "authorization: Bearer $token"; ask '*Invalid token*' $url/protected
stop
run websockets
"$programs/websockets" clients >"$dir/clients" || fail "websockets: clients"
[[ $(grep -c 'closed with 1000: Goodbye' "$dir/clients") -eq 2 ]] || fail "websockets: $(<"$dir/clients")"
stop

# The parts of a response arrive one by one, not all at its end.
run client_response
for path in "" /stream; do
    curl -sN $url$path | while read -r line; do echo "$line $((SECONDS))"; done >"$dir/lines"
    [[ $(wc -l <"$dir/lines") -eq 5 && $(cut -d' ' -f2 "$dir/lines" | uniq | wc -l) -ge 4 ]] || fail "client_response: $(<"$dir/lines")"
done
stop
run reverse_proxy; ask '*200*Hello, world!' -i $url; ask '*404*' -i $url/nowhere; ask '*200*content-length: 13*' -I $url; stop
run http_proxy; ask 'Hello, World!' $url; ask '*403*' -i -X CONNECT --request-target a.example:22 $url; stop

# With what Vite would have built.
mkdir -p "$dir/ui/dist/client/.vite" "$dir/ui/dist/client/assets"
echo '{"src/main.tsx":{"file":"assets/main-1.js","src":"src/main.tsx","isEntry":true}}' >"$dir/ui/dist/client/.vite/manifest.json"
echo '// the app' >"$dir/ui/dist/client/assets/main-1.js"
UI=ui run inertia
ask '*src="/assets/main-1.js"*"component":"Events/Index"*"deferredProps"*<div id="app">*' $url; ask '// the app' $url/assets/main-1.js
ask '*409*x-inertia-location: /events/1*' -i $url/events/1 -H 'x-inertia: true'
ask '*303*location: /events/new*' -i $url/events -H 'x-inertia: true' -H "referer: $url/events/new" -c "$dir/cookies" -H "$json" -d '{"title":"","place":"Faro"}'
ask '*"errors":{"title":"Give it a title."}*' $url/events/new -b "$dir/cookies"
stop

openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj /CN=localhost \
    -addext subjectAltName=DNS:localhost -addext basicConstraints=critical,CA:FALSE -keyout "$dir/key.pem" -out "$dir/cert.pem" 2>/dev/null
port=7878 run tls_server
ask '*200*Hello, World!*' -i --cacert "$dir/cert.pem" https://localhost:3000
ask '*308*location: https://localhost:3000/some/page?*' -i http://localhost:7878/some/page
stop
CLIENT_ID=a CLIENT_SECRET=b run oauth; ask '*303*discord.com/*client_id=a&*' -i $url/auth/discord; stop

# A socket that was opened before the program: what the others would be refused.
python3 - "$programs/auto_reload" <<'PY' &
import os, socket, sys
s = socket.create_server(("127.0.0.1", 3000))
os.dup2(s.fileno(), 3, inheritable=True)
os.execve(sys.argv[1], sys.argv[1:], os.environ | {"LISTEN_FDS": "1", "LISTEN_PID": str(os.getpid())})
PY
server=$! name=auto_reload
for _ in $(seq 50); do curl -s -m 1 -o /dev/null $url && break; sleep 0.1; done
ask '<h1>Hello, World!</h1>' $url
stop
run auto_reload; ask '<h1>Hello, World!</h1>' $url; stop

if [[ -n ${DATABASE_URL:-} ]]; then
    run postgres
    ask '*"ann'\''; DROP TABLE users"*' $url/users -H "$json" -d '{"name":"ann'\''; DROP TABLE users","hair_color":null}'
    ask '*DROP TABLE users*' $url/users; ask 'PostgreSQL *' $url/version
    stop
fi
if [[ -n ${REDIS_URL:-} ]]; then
    run redis_store; ask '*204*' -i -X PUT $url/foo -d 'bar'; ask 'bar' $url/foo; ask '*404*' -i $url/none; stop
fi
echo "ok: examples"
