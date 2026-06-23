# Hermes Unified Routing

Foundation plugin that patches [hermes-agent](https://github.com/NousResearch/hermes-agent) with unified `register_route_selector` hooks covering all LLM model-selection call sites per [issue #41190](https://github.com/NousResearch/hermes-agent/issues/41190).

## What it does

- Adds `hermes_cli/route_resolution.py` with `RouteContext`, `RouteResult`, and `resolve_effective_route()`
- Wires the route selector into:
  - CLI and gateway main turns (`_resolve_turn_agent_config`)
  - Auxiliary `call_llm()` / `async_call_llm()`
  - Delegate children (`_resolve_delegation_credentials`)
  - Oneshot (`hermes -z`) and TUI agent creation
- Gateway background tasks and API server main turns inherit routing via `_resolve_turn_agent_config`

Routing plugins (e.g. [model-balancer](https://github.com/MarkoPaasila/model-balancer)) register `ctx.register_route_selector(fn)` and receive enriched `primary` dicts with `call_kind`, `task_id`, `platform`, and `is_delegate`.

## Install

Requires a **git clone** of hermes-agent (pip/uv wheel installs cannot be patched).

```bash
# Copy plugin
rsync -a --exclude '.venv' --exclude '__pycache__' --exclude 'tests' \
  /path/to/hermes-unified-routing/ ~/.hermes/plugins/unified-routing/

# Apply core patch
~/.hermes/plugins/unified-routing/install.sh

# Enable and restart
hermes plugins enable unified-routing
hermes restart
```

With model-balancer, install **unified-routing first**, then model-balancer. Model-balancer's `install.sh` skips its own patch when unified routing is detected.

## Development

```bash
export HERMES_SRC=~/.hermes/hermes-agent
cd /path/to/hermes-unified-routing
python -m pytest tests/ -q
```

After editing hermes-agent directly, regenerate the patch:

```bash
cd "$HERMES_SRC"
git add -N hermes_cli/route_resolution.py
git diff HEAD -- cli.py gateway/run.py hermes_cli/cli_agent_setup_mixin.py \
  hermes_cli/plugins.py hermes_cli/route_resolution.py agent/auxiliary_client.py \
  tools/delegate_tool.py hermes_cli/oneshot.py tui_gateway/server.py \
  > /path/to/hermes-unified-routing/patches/hermes-unified-routing.patch
```

## Route selector contract

```python
# Legacy (model-balancer today)
def selector(user_message: str, primary: dict) -> dict | None: ...

# Modern
def selector(context: RouteContext) -> dict | None: ...

# Return None to defer to Hermes defaults
# Return {"model": "...", "provider": "...", "extra_params": {...}, "skip_fallback": True}
```

See [docs/INTEGRATION.md](docs/INTEGRATION.md) for full contract and fallback semantics.
