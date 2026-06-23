"""Tests for auxiliary route selector wiring (unit level)."""

from __future__ import annotations

from hermes_cli.route_resolution import RouteContext, resolve_effective_route


def test_auxiliary_context_enrichment():
    from hermes_cli.route_resolution import enrich_primary

    ctx = RouteContext(
        call_kind="auxiliary",
        task_id="compression",
        platform="internal",
        primary={"model": "", "provider": "auto"},
    )
    primary = enrich_primary(ctx)
    assert primary["platform"] == "internal"
    assert primary["task_id"] == "compression"
    assert primary["call_kind"] == "auxiliary"


def test_plugin_llm_call_kind(monkeypatch):
    from hermes_cli.route_resolution import invoke_route_selector

    captured = {}

    def selector(user_message, primary):
        captured["primary"] = primary
        return None

    invoke_route_selector(
        selector,
        RouteContext(
            call_kind="plugin_llm",
            task_id="plugin_llm",
            user_message="",
            primary={"model": "gpt-4", "provider": "openrouter"},
        ),
    )
    assert captured["primary"]["call_kind"] == "plugin_llm"
    assert captured["primary"]["task_id"] == "plugin_llm"


def test_auxiliary_resolve_with_skip_fallback(monkeypatch):
    def selector(user_message, primary):
        assert primary["task_id"] == "compression"
        return {
            "model": "openrouter:google/gemini-2.5-flash",
            "provider": "openrouter",
            "skip_fallback": True,
        }

    monkeypatch.setattr("hermes_cli.plugins.get_plugin_route_selector", lambda: selector)
    resolved = resolve_effective_route(
        RouteContext(
            call_kind="auxiliary",
            task_id="compression",
            primary={"model": "", "provider": "auto"},
            runtime={"provider": "auto"},
        )
    )
    assert resolved is not None
    assert resolved.skip_fallback is True
    assert resolved.model == "openrouter:google/gemini-2.5-flash"
