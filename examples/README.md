# Examples

Each is a package of its own, and starts with what it shows and what to ask it. Run one from the root of the repository:

```sh
blood pkg fetch     # once
blood run todos.main
```

They serve on port 3000. Where one needs more than Blood's standard library, it takes a package of Blood's own, such as `pg` or `html`. Only `async` takes another, Cardio.

## By axum's names

| axum | here |
| --- | --- |
| anyhow-error-response | [error-response](error-response/src/main.blood) |
| auto-reload | [auto-reload](auto-reload/src/main.blood) |
| chat | [chat](chat/src/main.blood) |
| compression | [compression](compression/src/main.blood) |
| consume-body-in-extractor-or-middleware | [consume-body](consume-body/src/main.blood) |
| cors | [cors](cors/src/main.blood) |
| customize-extractor-error | [customize-extractor-error](customize-extractor-error/src/main.blood) |
| customize-path-rejection | [customize-path-rejection](customize-path-rejection/src/main.blood) |
| dependency-injection | [dependency-injection](dependency-injection/src/main.blood) |
| diesel-async-postgres, diesel-postgres, sqlx-postgres, tokio-postgres | [postgres](postgres/src/main.blood) |
| error-handling | [error-handling](error-handling/src/main.blood) |
| form | [form](form/src/main.blood) |
| global-404-handler | [global-404-handler](global-404-handler/src/main.blood) |
| graceful-shutdown | [graceful-shutdown](graceful-shutdown/src/main.blood) |
| handle-head-request | [handle-head-request](handle-head-request/src/main.blood) |
| hello-world | [hello-world](hello-world/src/main.blood) |
| http-proxy | [http-proxy](http-proxy/src/main.blood) |
| jwt | [jwt-auth](jwt-auth/src/main.blood) |
| key-value-store | [key-value-store](key-value-store/src/main.blood) |
| low-level-native-tls, low-level-openssl, low-level-rustls, tls-graceful-shutdown, tls-rustls | [tls-server](tls-server/src/main.blood) |
| multipart-form | [multipart-form](multipart-form/src/main.blood) |
| oauth | [oauth](oauth/src/main.blood) |
| parse-body-based-on-content-type | [parse-body-based-on-content-type](parse-body-based-on-content-type/src/main.blood) |
| print-request-response | [print-request-response](print-request-response/src/main.blood) |
| prometheus-metrics | [prometheus-metrics](prometheus-metrics/src/main.blood) |
| readme | the [README](../README.md) of the repository |
| request-id | [request-id](request-id/src/main.blood) |
| reqwest-response | [client-response](client-response/src/main.blood) |
| reverse-proxy | [reverse-proxy](reverse-proxy/src/main.blood) |
| routes-and-handlers-close-together | [routes-close-together](routes-close-together/src/main.blood) |
| serve-with-hyper, simple-router-wasm | [no-server](no-server/src/main.blood) |
| sse | [sse](sse/src/main.blood) |
| static-file-server | [static-file-server](static-file-server/src/main.blood) |
| stream-to-file | [stream-to-file](stream-to-file/src/main.blood) |
| templates, templates-minijinja | [templates](templates/src/main.blood) |
| testing | [testing](testing/src/main_tests.blood) |
| testing-websockets | [testing-websockets](testing-websockets/src/main_tests.blood) |
| todos | [todos](todos/src/main.blood) |
| tokio-redis | [redis-store](redis-store/src/main.blood) |
| tracing-aka-logging | [tracing](tracing/src/main.blood) |
| unix-domain-socket | [unix-domain-socket](unix-domain-socket/src/main.blood) |
| validator | [validator](validator/src/main.blood) |
| versioning | [versioning](versioning/src/main.blood) |
| websockets | [websockets](websockets/src/main.blood) |

[processes](processes/src/main.blood) has no counterpart: it serves from several processes on one port. Nor has [inertia](inertia/src/main.blood): pages in [ilha](inertia/ui) or [React](inertia/ui-react) on a bxum backend. Its frontend is built with npm. In [async](async/src/main.ablood), handlers are `async fn`s that wait without holding a worker.

## Not here

- async-graphql: axum's own is a link to another repository, and Blood has no GraphQL server.
- mongodb: Blood has no driver for it.
- websockets-http2: bxum speaks HTTP/1.1 only.
