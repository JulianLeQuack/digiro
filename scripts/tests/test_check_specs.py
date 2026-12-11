"""Regression tests for scripts/check_specs.py. Standard library only; run by `make spec-check`."""
import io
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import check_specs  # noqa: E402

REQ_ID = "REQ-" + "900"  # split so the spec check does not read it as a test reference

SPEC = """# Feature: Beispiel

### {req}: Beispiel
Status: approved
1. WENN X, DANN SOLL das System Y.
2. FALLS Z, DANN SOLL das System W.
{inside}

## Offene Fragen
{outside}

## Prüfliste vor der Freigabe
- [ ] Keine `[KLÄREN: …]` mehr offen
"""


def run_check(inside="", outside="<Alle `[KLÄREN: …]`-Punkte, bis sie beantwortet sind.>"):
    with tempfile.TemporaryDirectory() as tmp:
        spec = Path(tmp) / "beispiel" / "spec.md"
        spec.parent.mkdir()
        spec.write_text(SPEC.format(req=REQ_ID, inside=inside, outside=outside), encoding="utf-8")
        errors, warnings = [], []
        check_specs.parse_requirements(Path(tmp), errors, warnings)
        return errors, warnings


class Bug1ClarifyInInlineCode(unittest.TestCase):
    def test_bug1_template_mentions_in_inline_code_do_not_warn(self):
        """BUG-1: `[KLÄREN` in Inline-Code ist eine Erwähnung, kein offener Punkt."""
        errors, warnings = run_check()
        self.assertEqual(errors, [])
        self.assertEqual(warnings, [])

    def test_bug1_inline_code_inside_requirement_is_no_error(self):
        """BUG-1: Erwähnung in Inline-Code innerhalb eines Requirements ist kein Fehler."""
        errors, _ = run_check(inside="Hinweis: offene Punkte als `[KLÄREN: …]` markieren.")
        self.assertEqual(errors, [])

    def test_bug1_open_marker_outside_requirements_still_warns(self):
        """BUG-1 (unverändert): offenes [KLÄREN: …] außerhalb der Requirements warnt weiter."""
        _, warnings = run_check(outside="- [KLÄREN: Gilt ein Tageslimit?]")
        self.assertEqual(len(warnings), 1)
        self.assertIn("offene [KLÄREN] außerhalb der Requirements", warnings[0])

    def test_bug1_open_marker_in_requirement_still_errors(self):
        """BUG-1 (unverändert): offenes [KLÄREN: …] in einem freigegebenen Requirement ist ein Fehler."""
        errors, _ = run_check(inside="3. [KLÄREN: Limit?] siehe `Vorlage`")
        self.assertEqual(len(errors), 1)
        self.assertIn(f"{REQ_ID} ist approved, enthält aber noch [KLÄREN]", errors[0])

    def test_bug1_repository_specs_pass(self):
        """BUG-1: Die Specs im Repository erzeugen keine KLÄREN-Warnung durch die Vorlage."""
        root = Path(__file__).resolve().parents[2]
        with redirect_stdout(io.StringIO()):
            errors, warnings = [], []
            check_specs.parse_requirements(root / "specs" / "features", errors, warnings)
        self.assertFalse([w for w in warnings if "KLÄREN" in w])


if __name__ == "__main__":
    unittest.main()
