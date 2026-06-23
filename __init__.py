"""Hermes Unified Routing — foundation plugin for route selector hooks."""

from __future__ import annotations

import logging
from pathlib import Path

logger = logging.getLogger(__name__)

PLUGIN_VERSION = "2026.06.23"
PLUGIN_ROOT = Path(__file__).resolve().parent


def _patch_is_applied() -> bool:
    try:
        from hermes_cli.route_resolution import resolve_effective_route

        return callable(resolve_effective_route)
    except ImportError:
        return False


def register(ctx) -> None:
    """Register the unified-routing foundation plugin."""
    if not _patch_is_applied():
        logger.warning(
            "Hermes Unified Routing: core patch not applied. "
            "Run install.sh from %s against your hermes-agent checkout, "
            "then restart Hermes.",
            PLUGIN_ROOT,
        )
        return
    logger.info(
        "Hermes Unified Routing v%s loaded — route selector hooks active",
        PLUGIN_VERSION,
    )
