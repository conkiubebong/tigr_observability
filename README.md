# tigr_observability

Metrics, bounded structured logging and per-task tracing for a TANN cluster
coordinator (`tigr_scheduler`), built on top of `tigr_log` (text logging)
and `tigr_otel` (OTLP spans) rather than reimplementing either.

- **Tracing** (`tigr_observability.tracing.TaskTrace`): wraps a real
  `tigr_scheduler.Scheduler` task lifecycle (submit/admit -> dispatch/lease
  -> on_ack/run -> on_result or cancel) in a `tigr_otel` span tree, with
  correlation ids (task_id, node_id, lease_id, fence, attempt) as span
  attributes.
- **Metrics** (`tigr_observability.metrics.MetricsRegistry`,
  `LatencyWindow`): counters/gauges plus p50/p95/p99 latency from a bounded
  ring buffer of recorded durations. Every metric carries a status
  (`OK` / `NOT_PROBED` / `UNSUPPORTED`), the same Claim-based honesty
  pattern as `contracts/v1/capability.md`: a metric that was never sampled
  reads `NOT_PROBED`, not a silent zero.
- **Scheduler wiring** (`tigr_observability.scheduler_events`): takes real
  `tigr_scheduler` objects (`AdmissionQueue`, `Placement`, `WireError`,
  `RetryDecision`, `NodeReport`) and updates the registry from their actual
  fields -- queue depth, admission accept/reject, cache hit/miss, thermal
  and capacity quota rejections, retry/quarantine counts, thermal rank and
  available memory.
- **Bounded logging** (`tigr_observability.logging.BoundedLog`): a ring
  buffer of structured `LogRecord`s (timestamp, level, component, task_id,
  code, detail) with NO prompt/body field. A separate `record_verbose`
  method, gated by an explicit constructor flag (`verbose_enabled`, default
  `False`) and a length cap, is the only way to attach free text at all.

## Dependencies (read-only)

- `tigr_log` v0.2.0: `Logger`, `get_logger` (text emission backend for
  `BoundedLog`).
- `tigr_otel` v0.2.1: `Tracer`, `Span`, `STATUS_OK`, `STATUS_ERROR` (span
  creation/attributes/status/end; OTLP export exists but is not used by this
  module -- see the gaps section below).
- `tigr_wire` (`tigr_wire.errors.WireError`) and `tigr_scheduler` (real
  scheduler state), both consumed read-only through their public APIs.

## Tests

```
daomai run --path . --path tests --path E:\github\tigr_wire --path E:\github\tigr_scheduler --path E:\github\tigr_modelcache --path E:\github\tigr_modelcache\module --path E:\github\tigr_log --path E:\github\tigr_otel tests/test_metrics.tg
daomai run --path . --path tests --path E:\github\tigr_wire --path E:\github\tigr_scheduler --path E:\github\tigr_modelcache --path E:\github\tigr_modelcache\module --path E:\github\tigr_log --path E:\github\tigr_otel tests/test_tracing.tg
daomai run --path . --path tests --path E:\github\tigr_wire --path E:\github\tigr_scheduler --path E:\github\tigr_modelcache --path E:\github\tigr_modelcache\module --path E:\github\tigr_log --path E:\github\tigr_otel tests/test_scheduler_events.tg
daomai run --path . --path tests --path E:\github\tigr_wire --path E:\github\tigr_scheduler --path E:\github\tigr_modelcache --path E:\github\tigr_modelcache\module --path E:\github\tigr_log --path E:\github\tigr_otel tests/test_logging_bounded.tg
daomai run --path . --path tests --path E:\github\tigr_wire --path E:\github\tigr_scheduler --path E:\github\tigr_modelcache --path E:\github\tigr_modelcache\module --path E:\github\tigr_log --path E:\github\tigr_otel tests/test_unsupported.tg
```

## Known gap

`tigr_otel`'s `Span.end()`/`set_status()` mutate the `Span` object returned
by `start_span`, but `Tracer`'s own parallel arrays (`_t1s`, `_stats`,
`_smsgs`), which `encode_traces_otlp` reads, are never updated from that
Span afterward. So exporting a `Tracer`'s spans to OTLP bytes today would
show every span as still-running (`end_time_ns == 0`, `status == UNSET`)
even after the real `Span` was ended. This module does not patch
`tigr_otel` (read-only dependency); `TaskTrace`'s tests assert against the
real `Span` objects directly, which is where the correct state actually
lives. OTLP export of ended/errored spans needs a fix in `tigr_otel` itself.

## Known leak (DaoMai 0.2.41)

In native builds every `otel.Span` leaks. DaoMai 0.2.41 never frees an object
that has 9 or more fields when one of them is class-typed, and `tigr_otel`'s
`Span` has 11 fields. `tests/test_tracing.tg` ends with `live=124` under
`--mem-stats`; the same test built against a copy of `tigr_otel` with an
8-field `Span` ends with `live=0`. The placeholder `lease_span`/`run_span`
objects that `--strict` requires add to the count until this is fixed. No
release is published while this stands.

## License

Licensed under either of the MIT License ([tigr_observability/LICENSE-MIT](tigr_observability/LICENSE-MIT)) or the Apache License, Version 2.0 ([tigr_observability/LICENSE-APACHE](tigr_observability/LICENSE-APACHE)), at your option (MIT OR Apache-2.0).
