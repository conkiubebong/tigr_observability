# Module map

Distribution `tigr_observability`. Original code (MIT OR Apache-2.0, see tigr_observability/LICENSE-MIT and tigr_observability/LICENSE-APACHE); no upstream port. Built on
two existing modules read as real, exact dependencies rather than guessed:
`tigr_log` v0.2.0 (text logging) and `tigr_otel` v0.2.1 (OTLP spans). It adds
what neither covers: metrics (counters/gauges), p50/p95/p99 percentile
calculation, and wiring real `tigr_scheduler` events into both.

| Import | Source | Imports outside the package |
| --- | --- | --- |
| `tigr_observability` (core) | `__init__`, `metrics`, `tracing`, `logging`, `scheduler_events` | `tigr_log` (`Logger`, `get_logger`), `otel` (`Tracer`, `Span`, `STATUS_OK`, `STATUS_ERROR`), `tigr_wire.errors` (`WireError`), `tigr_scheduler.admission/placement/retry/node/quota` |

| Capability | Public API |
| --- | --- |
| Metrics | `MetricsRegistry` (`counter_inc`, `gauge_set`, `mark_not_probed`, `mark_unsupported`, `value_of`, `status_of`), `STATUS_OK`/`STATUS_NOT_PROBED`/`STATUS_UNSUPPORTED` |
| Latency / percentiles | `LatencyWindow` (`record`, `percentile`, bounded ring buffer) |
| Task tracing | `TaskTrace` (`on_lease`, `on_run`, `on_result`, `on_cancel`, `on_admit_rejected`), built on a real `otel.Tracer`/`otel.Span` |
| Bounded logging | `BoundedLog` (`record`, `record_verbose`), `LogRecord` (closed scalar fields, no prompt/body field) |
| Scheduler wiring | `record_admission`, `record_placement`, `record_admit_result`, `record_retry`, `record_node_thermal`, `record_node_memory` -- each takes a real `tigr_scheduler` object |

Read-only dependencies (not modified): `tigr_log`, `tigr_otel`, `tigr_wire`,
`tigr_scheduler`.
