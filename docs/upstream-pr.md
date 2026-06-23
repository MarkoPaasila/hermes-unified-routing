# Upstream PR checklist

Target: [NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent) — closes [#41190](https://github.com/NousResearch/hermes-agent/issues/41190)

## Changes to submit as native core (not plugin patch)

1. Add `hermes_cli/route_resolution.py`
2. Extend `PluginContext.register_route_selector` docstring
3. Refactor `apply_plugin_route_selector` to delegate to `resolve_effective_route`
4. Wire call sites listed in `docs/INTEGRATION.md`
5. Add `tests/hermes_cli/test_route_resolution.py`
6. Document in `website/docs/user-guide/features/plugins.md`

## Test plan for upstream reviewers

- [ ] Plugin route selector overrides CLI main turn model
- [ ] Fall-through (`None`) preserves session model
- [ ] Cross-provider override re-resolves credentials
- [ ] `call_llm(task="compression")` invokes selector with `call_kind=auxiliary`
- [ ] Delegate `_resolve_delegation_credentials` invokes selector
- [ ] `skip_fallback=True` skips auxiliary auto chain when plugin route has no client
- [ ] Balancer selection errors propagate
- [ ] Legacy two-argument selector still works

## Non-goals (initial PR)

- Replacing `smart_model_routing`
- Multi-selector chaining
- Wiring `llm_request` middleware as primary routing mechanism
