# Integration contract

Unified routing implements [hermes-agent #41190](https://github.com/NousResearch/hermes-agent/issues/41190).

## Plugin API

Register on `PluginContext`:

```python
ctx.register_route_selector(my_selector)
```

### Selector signatures

**Legacy (two arguments)** — used by model-balancer today:

```python
def my_selector(user_message: str, primary: dict) -> dict | None:
    ...
```

**Modern (RouteContext)**:

```python
from hermes_cli.route_resolution import RouteContext

def my_selector(context: RouteContext) -> dict | None:
    ...
```

### Enriched `primary` fields

The resolver injects these before calling a legacy selector:

| Field | Example |
|-------|---------|
| `call_kind` | `main_turn`, `auxiliary`, `delegate`, `plugin_llm` |
| `task_id` | `default`, `compression`, `delegate`, `plugin_llm` |
| `platform` | `cli`, `telegram`, `tui`, `api`, `internal` |
| `is_delegate` | `True` for delegate children |
| `session_id` | When available |

### Return value

```python
{
    "model": "provider/model-id",      # required when overriding
    "provider": "openrouter",          # optional
    "base_url": "...",                 # optional
    "api_key": "...",                  # optional
    "api_mode": "chat_completions",    # optional
    "extra_params": {...},             # merged into request_overrides on main turns
    "skip_fallback": True,             # default True
}
```

Return `None` to preserve Hermes defaults.

## Call-site coverage

| Call site | `call_kind` | `task_id` |
|-----------|-------------|-----------|
| CLI/gateway main turn | `main_turn` | `default` |
| `call_llm(task=...)` | `auxiliary` | task name |
| `call_llm()` (plugin LLM) | `plugin_llm` | `plugin_llm` |
| Delegate child | `delegate` | `delegate` |
| Oneshot / TUI | `main_turn` | `default` |

Gateway background and API server main turns use `_resolve_turn_agent_config` (same as messaging gateway).

## Fallback contract

- **Plugin returns a route** (`skip_fallback=True` default): Hermes does not proactively walk `fallback_providers` or auxiliary auto-detection for that call. If the selected model fails at API time, normal error handling applies; plugins may observe via `post_api_request` / `api_request_error`.
- **Plugin returns `None`**: Existing Hermes behavior unchanged, including error-time `try_activate_fallback()`.
- **Explicit `provider`/`model`/`base_url` args to `call_llm()`**: Route selector is skipped (caller intent wins).

## Credential re-resolution

When the selector changes `provider` or `base_url`, Hermes calls `resolve_runtime_provider(requested=..., target_model=...)` before building the client.

## Selection failure propagation (model-balancer ADR 0002)

`NoEligibleModelsAvailable`, `NoFreeModelsAvailable`, and `SelectionError` from `balancer.core.errors` are re-raised (not swallowed).

## model-balancer dependency

Install unified-routing before model-balancer. Model-balancer's `install.sh` detects `resolve_effective_route` and skips its narrower `hermes-route-selector.patch`.

## Patch files touched

```
hermes_cli/route_resolution.py   (new)
hermes_cli/plugins.py
hermes_cli/cli_agent_setup_mixin.py
gateway/run.py
cli.py
agent/auxiliary_client.py
tools/delegate_tool.py
hermes_cli/oneshot.py
tui_gateway/server.py
```

## Upstream PR

The patch contents are intended to land in NousResearch/hermes-agent core. See `docs/upstream-pr.md` in this repo.
