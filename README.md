# bxum

A web framework for [Blood](https://blood-lang.org/), and a rewrite of [axum](https://github.com/tokio-rs/axum) in it: routing, extractors, responses, middleware, WebSockets, server-sent events, and the HTTP/1.1 server underneath. It uses Blood's standard library and nothing else; only the optional `bxum.async` takes one more package.

[Documentation](https://bxum.bloodpkgs.org/), with a page for every type and example.

Needs Blood 0.0.25. Blood is an early pre-alpha and its cryptography is unaudited: keep bxum behind a reverse proxy, which also does TLS.

```blood
namespace hello

@derive(std.Json)
struct User { name: str }

fn app(mut r: bxum.Router) {
    r.get0("/", { => "Hello, World!" })
    r.get("/users/{id}", { (id: bxum.Path<u64>) -> str => "user ${id.value}" })
    r.post("/users", { (user: bxum.Json<User>) -> (bxum.StatusCode, str) => (bxum.StatusCode.Created, user.value.name.clone()) })
}

pub fn main() needs { bxum.server.Peers } fails { bxum.server.ServeError } {
    provide { std.sys.Host, std.tasks.PoolTasks } { bxum.server.serve(3000, { mut r => app(mut r) })? }
}
```

In a fresh clone, `blood pkg fetch` gets the packages that some examples use. Then run an example with `blood run hello_world.main`. There are over forty of them, among them nearly all of axum's: see [examples](examples/README.md). Start with `todos` (a JSON API), `chat` (WebSockets and server-sent events) or `postgres`.

Run the tests with `blood test`. `tests/examples.sh` runs the examples and asks them what their headers say to ask, `tests/outside.sh` builds projects outside this workspace that take the packages from Git, and `tests/bench.sh` puts the server under load.

## Packages

Split much as axum's crates are. An app needs `bxum` and `bxum.server`; the others are there when you want them.

| Package | Holds | axum's |
| --- | --- | --- |
| [`bxum`](pkg/bxum) | requests, responses, the router and its middleware, extractors, server-sent events | `axum`, `axum-core` |
| [`bxum.server`](pkg/server) | the HTTP/1.1 server, on one process or several | `tower-serve` |
| [`bxum.peers`](pkg/peers) | the client's address, which takes C | `ConnectInfo`'s source |
| [`bxum.ws`](pkg/ws) | WebSockets, for a server and a client | `axum`'s `ws` feature |
| [`bxum.extra`](pkg/extra) | cookies, typed headers, typed paths, `Either`, JSON lines | `axum-extra` |
| [`bxum.layers`](pkg/layers) | CORS, tracing, compression, authorization, rate limits, static files | `tower-http` |
| [`bxum.async`](pkg/async) | routes that wait without a worker, as `async fn`s, on [Cardio](https://github.com/juanpalopez/cardio) | `tokio` underneath |
| [`bxum.inertia`](pkg/inertia) | pages of ilha, React, Vue or Svelte components, without an API | |
| [`bxum.auth`](pkg/auth) | passwordless auth (passkeys, Email OTP, OAuth/OIDC) with a Better Auth–style adapter | |

A package's name is also how its names start: `bxum.Router`, `bxum.extra.CookieJar`. Blood finds a method only in the package of its type, so what `bxum.ws`, `bxum.extra` and `bxum.layers` add to a router is a function that takes the router first:

```blood
fn app(mut r: bxum.Router) needs { std.sys.Fs } {
    bxum.layers.cors(mut r, bxum.layers.Cors.permissive()) { mut r =>
        r.get0("/", { => "Hello, World!" })
        bxum.layers.serve_dir(mut r, "/static", "www")
    }
}
```

Two of axum's crates have no counterpart. Blood has no re-exports, so a separate `axum-core` would put a longer name on every request and response; it is the folder `core` of `bxum` instead. And a derive is declared with its trait, so there is no `axum-macros`.

To use them, name each package in `package.blood`, all at the same version, with the access it asks for in its own `package.blood`:

```blood
Dep { name: "bxum", source: .Git { url: "https://github.com/ryuzcorp/bxum.git", tag: "v0.7.0", path: "pkg/bxum" }, caps: [.Fs, .Net, .Scheduler] }
Dep { name: "bxum.server", source: .Git { url: "https://github.com/ryuzcorp/bxum.git", tag: "v0.7.0", path: "pkg/server" }, caps: [.Clock, .Env, .Fs, .Net, .Process, .Scheduler, .Stdio] }
```

## How an app works

An app is a function that names its routes. It runs once when the server starts, to learn them, and once for each request, when only the wanted handler runs. Code between the routes therefore runs every time: keep it to routes.

Handlers are plain blocking functions. They capture the app's state and use its services, so there is no `State` extractor. The digit in `get0`, `get`, `get2` up to `get4` is the number of extractors.

## From axum

| axum | bxum |
| --- | --- |
| `Router::new().route("/", get(h))` | `r.get("/", h)` |
| `.nest("/api", routes)` | `r.nest("/api") { mut r => .. }` |
| `.merge(other)` | call the other app function with the same `r` |
| `.with_state(s)`, `State<S>` | capture `s` in the handler |
| `.layer(from_fn(f))`, `.route_layer(..)` | `r.layer(f, routes)`, `r.route_layer(f, routes)` |
| `from_fn_with_state` | `r.layer_with(s, f, routes)` |
| `map_request`, `map_response`, `from_extractor` | `r.map_request`, `r.map_response`, `r.require<A>` |
| `.fallback`, `.method_not_allowed_fallback` | the same names |
| `DefaultBodyLimit` | `r.body_limit(bytes) { mut r => .. }` |
| `Path`, `Query`, `Form`, `Json`, `Multipart`, `Extension`, `ConnectInfo` | the same names; the value is in `.value` |
| `#[derive(Deserialize)]` for `Path`, `Query`, `Form` | `@derive(bxum.Params)` |
| `#[derive(FromRequest)]`, `#[debug_handler]`, `#[derive(TypedPath)]` | `@derive(bxum.FromRequest)`, `@derive(bxum.Handler)`, `@derive(bxum.extra.TypedPath)` |
| `Body::into_data_stream`, `BodyDataStream` | `r.receive(methods, path, handler)` with a `bxum.BodyStream` |
| `Multipart` for big uploads | `r.receive_multipart(methods, path, handler)` with a `bxum.MultipartStream` |
| `WebSocketUpgrade` | `bxum.ws.websocket_events(mut r, path, options, on_open, on_message, on_close)`, or `bxum.ws.websocket(mut r, path, options, body)` |
| `Sse` | `r.sse(path, body)` |
| `CookieJar`, `SignedCookieJar`, `PrivateCookieJar` | the same names |
| `Body::from_stream` | `r.stream(methods, path, head, body)`, or `r.respond(methods, path, handler)` where the head is not known before |
| `CONNECT` in a `tower::service_fn` | `r.tunnel(head, body)` with `Wire.relay` |
| `Response::extensions` | `Response.extensions` |
| tower-http's `ServeDir`, `CorsLayer`, `TraceLayer`, `CompressionLayer` | `bxum.layers.serve_dir`, `bxum.layers.cors`, `bxum.layers.trace_http`, `bxum.layers.compression` |
| tower's `TimeoutLayer`, `ConcurrencyLimitLayer` with `LoadShedLayer` | `bxum.layers.timeout`, `bxum.layers.concurrency_limit` |
| `axum::serve(..).with_graceful_shutdown(..)` | `bxum.server.serve`; `bxum.server.serve_until` with a `bxum.server.Stop` |
| `listenfd` | `bxum.server.listen_inherited` |

## A frontend

`bxum.inertia` speaks [Inertia](https://inertiajs.com) 3: routes, data and checks stay in Blood, a page is a component of your frontend, and there is no API and no client-side router between them. A handler names the component and gives it its props:

```blood
fn app(mut r: bxum.Router, config: bxum.inertia.Config) needs { bxum.inertia.Rendering, std.sys.Fs } {
    bxum.layers.serve_dir(mut r, "/assets", "ui/dist/client/assets")
    bxum.inertia.layer(mut r, config) { mut r =>
        r.get("/events/{id}", { (inertia: bxum.inertia.Inertia) -> bxum.inertia.Page =>
            let page = inertia.render("Events/Show")
            page.prop("title", "Launch party")
            page.defer("guests", { => count_guests() })
            page
        })
        r.post("/events", { (form: bxum.Json<NewEvent>) -> bxum.inertia.Redirect =>
            if form.value.title.is_empty() {
                let errors = bxum.inertia.Errors.new()
                errors.add("title", "Give it a title.")
                return bxum.inertia.back().with_errors(errors)
            }
            bxum.inertia.redirect("/").with_flash("message", "Created.")
        })
    }
}
```

```tsx
// ui/src/pages/Events/Show.tsx
import { Deferred, Link } from "@ilha/inertia";

const Show = ({ title, guests }: { title: string; guests?: number }) => (
  <>
    <h1>{title}</h1>
    <Deferred data="guests" fallback="Counting...">{() => <p>{guests} guests</p>}</Deferred>
    <Link href="/">All events</Link>
  </>
);

export default Show;
```

Start from [`examples/inertia`](examples/inertia/src/main.blood): copy its `src/main.blood` and `ui`, which is in [ilha](https://ilha.build), small and quick to load. `ui-react` is the same in React with Inertia's own `@inertiajs/react`; `@inertiajs/vue3` and `@inertiajs/svelte` need nothing else from the server either.

- `Config.new(Assets.vite("ui/dist/client", "src/main.tsx")?)` takes the scripts from Vite's build, `Assets.vite_dev(origin, entry)` from its running server. After a new deployment, open pages load anew at their next visit.
- `Config.with_ssr()` has a Node.js process render first visits. When it is down, pages go out without.
- `bxum.inertia.share` gives every page a prop, such as who is logged in. `Page.lazy`, `optional`, `defer` and `scroll` run what they are given only when the browser needs it; `Page.prop_with` also merges and caches.
- Errors and flash messages reach the next page in a cookie, up to 4 kB, so there is no session to set up. The visitor can read and change it, so put no secrets in it.
- The client's requests are JSON, so check for CSRF as for any app with cookies: `SameSite` cookies, or a look at `Origin`.

Live props and Precognition are not covered.

## The server

Each CPU has a worker that waits on its share of the connections and runs their handlers itself, so a quick request never changes threads. Idle connections and slow clients cost a few kilobytes and no thread. When a handler blocks, another worker takes over the connections that wait behind it within a few milliseconds, and the server runs that route on workers of their own from then on, until it is quick again. The pool grows up to 250 workers for that. `bxum.server.ServeConfig` has the limits and timeouts.

A stream, a tunnel or a streamed upload keeps a worker for as long as it is open. That is the price of blocking handlers: by default 249 less one for each CPU may be open at once, and more get a 503.

### WebSockets

`bxum.ws.websocket_events` calls a function when a client connects, for each message, and once when the connection is over. In between the connection holds no worker, only some 5 kB, so as many may be open as `ServeConfig.max_connections` allows (10,000 unless set). What the app wants to remember about a connection derives `bind.Pack`. Other tasks send on it with a `bxum.ws.Sender`; silent clients are pinged, and dropped when they do not answer. See `examples/chat`.

`bxum.ws.websocket` runs one function for as long as the connection lasts, which reads more simply but keeps a worker, like a stream. It suits a few connections.

SIGINT and SIGTERM stop the server: running requests get 30 seconds to finish.

### Routes that wait

`bxum.async.serve` is another server for the same routes, for an app that spends its time waiting for other servers. A route may leave its answer to an `async fn`, which holds a few kilobytes while it waits, connection included, and no worker, so thousands may wait at once:

```blood
async fn user(id: u64) -> bxum.Response needs { std.sys.Clock } {
    await cardio.sleep(std.time.seconds(1))
    bxum.IntoResponse.into_response("user $id")
}

pub async enum Handler { user }

fn app(mut r: bxum.Router, mut later: bxum.async.Later<Handler>) {
    r.get0("/", { => "Hello, World!" })
    r.get("/users/{id}", { (id: bxum.Path<u64>) -> bxum.Response => later.start(user_handler(user(id.value))) })
}
```

Blood has no `async`. [Cardio](https://github.com/juanpalopez/cardio)'s translator `cardio-await` turns such an `.ablood` file into plain Blood beside it, which is what gets built. An app names `cardio` in its `package.blood` too, as [`examples/async`](examples/async/package.blood) does.

It has the limits, timeouts and graceful stop of `ServeConfig`. It answers 501 for files, streams, tunnels and WebSockets, does not tell the client's address, and a handler that blocks holds up the other connections of its CPU: use `await` for what waits, or `bxum.server`.

### Crashes

Blood has no unwinding, so a trap in a handler (an index out of bounds, an overflow) ends its process. `bxum.server.serve_processes(count, addr, config, app)` serves from several processes that share the port and replaces one that dies: a crash then costs the connections of that process only. Each process has its own memory, so state that requests share belongs in a database. With `bxum.server.serve`, run the program under a supervisor.

## What is different

- HTTP/1.1 only, no HTTP/2 or TLS. The example `tls-server` puts Blood's own TLS in front.
- Extractors get a request body that was read as a whole, up to the route's limit (2 MiB unless set). A `r.receive` route reads it piece by piece instead. `Multipart` holds the whole form as well; `r.receive_multipart` goes through the parts of a form of any size.
- No tower: middleware is a function, and there is no `Service` to plug in.
- `ConnectInfo` needs C's `getpeername`. An app that wants it depends on `bxum.peers` with `allow_ffi: true`, declares `ffi: Ffi {}` in its own package file, and provides `std.os.Libc` and `bxum.peers.Libc`. The rate limiter needs it too, to tell peers apart.
- `SignedCookieJar` and `PrivateCookieJar` are made with `from_headers(headers, key)`, because an extractor cannot see the app's key.

## License

MIT, see [LICENSE](LICENSE). bxum is a rewrite of axum, which is under the MIT license too; its notice is in [LICENSE-axum](LICENSE-axum).
