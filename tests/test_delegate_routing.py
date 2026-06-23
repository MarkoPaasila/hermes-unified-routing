"""Tests for delegate route selector wiring (unit level)."""

from __future__ import annotations

from hermes_cli.route_resolution import RouteContext, invoke_route_selector


def test_delegate_context_fields():
    captured = {}

    def selector(user_message, primary):
        captured["primary"] = primary
        return {"model": "openrouter:google/gemini-2.5-flash", "provider": "openrouter"}

    invoke_route_selector(
        selector,
        RouteContext(
            call_kind="delegate",
            task_id="delegate",
            is_delegate=True,
            platform="cli",
            primary={
                "model": "gpt-4",
                "provider": "openrouter",
            },
        ),
    )
    assert captured["primary"]["is_delegate"] is True
    assert captured["primary"]["call_kind"] == "delegate"
    assert captured["primary"]["task_id"] == "delegate"


def test_delegate_resolve_effective_route(monkeypatch):
    from hermes_cli.route_resolution import resolve_effective_route

    monkeypatch.setattr(
        "hermes_cli.plugins.get_plugin_route_selector",
        lambda: lambda msg, primary: {
            "model": "openrouter:google/gemini-2.5-flash",
            "provider": "openrouter",
        },
    )
    resolved = resolve_effective_route(
        RouteContext(
            call_kind="delegate",
            task_id="delegate",
            is_delegate=True,
            primary={"model": "gpt-4", "provider": "nous"},
            runtime={"provider": "nous", "api_key": "k"},
        )
    )
    assert resolved is not None
    assert resolved.model == "openrouter:google/gemini-2.5-flash"
