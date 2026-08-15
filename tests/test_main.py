import runpy
import sys
from unittest.mock import patch

import pytest


def test_importing_main_does_not_start_server():
    sys.modules.pop("main", None)

    with patch("uvicorn.run") as run:
        import main  # noqa: F401

    run.assert_not_called()


def test_running_main_as_script_starts_uvicorn_on_expected_socket():
    with patch("uvicorn.run") as run:
        runpy.run_module("main", run_name="__main__")

    run.assert_called_once_with("app:app", host="0.0.0.0", port=8000)


@pytest.fixture(autouse=True)
def _restore_main_module():
    yield
    sys.modules.pop("main", None)
