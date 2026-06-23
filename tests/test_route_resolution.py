"""Tests for hermes_cli.route_resolution."""

from __future__ import annotations

import pytest

from hermes_cli.route_resolution import (
    RouteContext,
    enrich_primary,
    invoke_route_selector,
    resolve_effective_route,
)


class _LegacySelector:
    def __init__(self, result):
        self.result = result
        self.calls = []

    def __call__(self, user_message: str, primary: dict):
        self.calls.append((user_message, primary))
        return self.result


class _ModernSelector:
    def __init__(self, result):
        self.result = result
        self.calls = []

    def __call__(self, context: RouteContext):
        self.calls.append(context)
        return self.result


class NoEligibleModelsAvailable(Exception):
    __module__ = "balancer.core.errors"


def test_enrich_primary_injects_call_metadata():
    ctx = RouteContext(
        call_kind="auxiliary",
        task_id="compression",
        platform="internal",
        is_delegate=False,
        primary={"model": "gpt-4", "provider": "openrouter"},
    )
    primary = enrich_primary(ctx)
    assert primary["call_kind"] == "auxiliary"
    assert primary["task_id"] == "compression"
    assert primary["platform"] == "internal"
    assert primary["is_delegate"] is False


def test_invoke_route_selector_legacy_two_arg():
    sel = _LegacySelector({"model": "openrouter:anthropic/claude-sonnet-4"})
    ctx = RouteContext(
        call_kind="main_turn",
        task_id="default",
        user_message="hello",
        primary={"model": "gpt-4", "provider": "openrouter"},
    )
    result = invoke_route_selector(sel, ctx)
    assert result is not None
    assert result.model == "openrouter:anthropic/claude-sonnet-4"
    assert sel.calls[0][0] == "hello"
    assert sel.calls[0][1]["call_kind"] == "main_turn"


def test_invoke_route_selector_modern_context():
    sel = _ModernSelector({"model": "openrouter:google/gemini-2.5-flash"})
    ctx = RouteContext(call_kind="auxiliary", task_id="compression", user_message="")
    result = invoke_route_selector(sel, ctx)
    assert result is not None
    assert sel.calls[0].task_id == "compression"


def test_invoke_route_selector_re_raises_balancer_errors():
    class _BadSelector:
        def __call__(self, user_message, primary):
            raise NoEligibleModelsAvailable("pool empty")

    with pytest.raises(NoEligibleModelsAvailable):
        invoke_route_selector(
            _BadSelector(),
            RouteContext(call_kind="main_turn", task_id="default"),
        )


def test_resolve_effective_route_no_selector(monkeypatch):
    monkeypatch.setattr(
        "hermes_cli.plugins.get_plugin_route_selector",
        lambda: None,
    )
    assert (
        resolve_effective_route(
            RouteContext(call_kind="main_turn", task_id="default", runtime={})
        )
        is None
    )


def test_resolve_effective_route_with_override(monkeypatch):
    sel = _LegacySelector(
        {"model": "openrouter:google/gemini-2.5-flash", "provider": "openrouter"}
    )
    monkeypatch.setattr("hermes_cli.plugins.get_plugin_route_selector", lambda: sel)

    resolved = resolve_effective_route(
        RouteContext(
            call_kind="main_turn",
            task_id="default",
            user_message="hi",
            primary={"model": "gpt-4", "provider": "openrouter"},
            runtime={
                "provider": "openrouter",
                "api_key": "old",
                "base_url": "https://openrouter.ai/api/v1",
                "api_mode": "chat_completions",
            },
        )
    )
    assert resolved is not None
    assert resolved.model == "openrouter:google/gemini-2.5-flash"
    assert resolved.runtime["provider"] == "openrouter"
    assert resolved.skip_fallback is True


def test_apply_plugin_route_selector_fallthrough(monkeypatch):
    from hermes_cli.plugins import apply_plugin_route_selector

    monkeypatch.setattr("hermes_cli.plugins.get_plugin_route_selector", lambda: None)
    runtime = {
        "provider": "openrouter",
        "api_key": "k",
        "base_url": "https://openrouter.ai/api/v1",
        "api_mode": "chat_completions",
    }
    assert (
        apply_plugin_route_selector("hi", model="gpt-4", runtime=dict(runtime)) is None
    )
