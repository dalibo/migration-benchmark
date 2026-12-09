import pytest

from migbench.cli import main


def test_version(capsys: pytest.CaptureFixture[str]) -> None:
    with pytest.raises(SystemExit) as exc:
        main(["--version"])
    assert exc.value.code == 0
    assert capsys.readouterr().out.startswith("migbench ")


def test_help_by_default(capsys: pytest.CaptureFixture[str]) -> None:
    assert main([]) == 0
    assert "usage: migbench" in capsys.readouterr().out
