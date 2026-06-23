# Changelog

All notable changes to this project are documented here.

Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [2026.06.23] - 2026-06-23

### Added

- Foundation plugin (`unified-routing`) that patches hermes-agent with unified model routing hooks per [hermes-agent #41190](https://github.com/NousResearch/hermes-agent/issues/41190).
- `hermes_cli/route_resolution.py` in the core patch:
  - `RouteContext`, `RouteResult`, `ResolvedRoute`
  - `resolve_effective_route()` — single resolver for all LLM call sites
  - Legacy two-argument selector adapter (`fn(user_message, primary)`) for model-balancer compatibility
  - Modern one-argument adapter (`fn(context: RouteContext)`)
  - Enriched `primary` dict with `call_kind`, `task_id`, `platform`, `is_delegate`
  - Cross-provider credential re-resolution via `resolve_runtime_provider()`
  - Model-balancer selection failure propagation (ADR 0002)
- Route selector wiring at:
  - CLI and gateway main turns (`_resolve_turn_agent_config`)
  - Auxiliary `call_llm()` / `async_call_llm()`
  - Delegate children (`_resolve_delegation_credentials`)
  - Oneshot (`hermes -z`) and TUI agent creation
  - Gateway background and API server main turns (via existing turn resolution)
- `skip_fallback` semantics: plugin-selected routes skip proactive auxiliary auto-detection when credentials are unavailable.
- `install.sh` with apply, verify, repair, and middleware compatibility checks.
- `patches/hermes-unified-routing.patch` — supersedes model-balancer's narrower `hermes-route-selector.patch`.
- Documentation: `docs/INTEGRATION.md`, `docs/upstream-pr.md`.
- Test suite (`tests/`, 12 tests) and upstream test stub `tests/hermes_cli/test_route_resolution.py` in the patch.

### Changed

- `apply_plugin_route_selector` in `hermes_cli/plugins.py` delegates to `resolve_effective_route()` instead of inline selector logic.
- `register_route_selector` docstring documents both legacy and modern selector signatures.

### Integration

- model-balancer `install.sh` skips its own core patch when `resolve_effective_route` is detected.
- model-balancer `INTEGRATION-POINTS.md` updated with unified-routing touchpoints.
