"""Pytest configuration — add hermes-agent source to sys.path."""

from __future__ import annotations

import os
import sys
from pathlib import Path


def _hermes_src() -> Path:
    env = os.environ.get("HERMES_SRC", "").strip()
    if env:
        return Path(env)
    default = Path.home() / ".hermes" / "hermes-agent"
    return default


HERMES_SRC = _hermes_src()
if HERMES_SRC.is_dir() and str(HERMES_SRC) not in sys.path:
    sys.path.insert(0, str(HERMES_SRC))
