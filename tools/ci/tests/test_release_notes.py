"""Tests for tools/ci/release_notes.py. Run: python3 -m unittest discover -s tools/ci/tests"""

import os
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import release_notes as rn  # noqa: E402

BODY = """## What and why

Waterfalls were flat ribbons with a scrolling picture.

## For testers

<!-- what a tester sees -->
- What changed: Waterfalls now look like falling water.
- What to test: Fly to Cliff falls and watch the water up close.
- What to test: Check the frozen fall on Snowy ridge.

## Done

- `assets/art/waterfall.gd` rebuilds the ribbons on import.
"""


def body(changed, to_test=()):
    lines = [f"- What changed: {changed}"] + [f"- What to test: {t}" for t in to_test]
    return "## For testers\n\n" + "\n".join(lines) + "\n\n## Done\n"


class ParseTests(unittest.TestCase):
    def test_pr_number_is_the_last_ref(self):
        self.assertEqual(rn.pr_number("Make the waterfalls fall (#531) (#541)"), 541)
        self.assertIsNone(rn.pr_number("Direct commit"))

    def test_testers_section(self):
        changed, to_test, nothing = rn.parse_testers_section(BODY)
        self.assertEqual(changed, ["Waterfalls now look like falling water."])
        self.assertEqual(to_test, ["Fly to Cliff falls and watch the water up close.",
                                   "Check the frozen fall on Snowy ridge."])
        self.assertFalse(nothing)

    def test_nothing_for_testers(self):
        self.assertEqual(rn.parse_testers_section("## For testers\n\nNothing, CI only.\n"), ([], [], True))
        self.assertEqual(rn.parse_testers_section("## For testers\n\n- None\n\n## Done\n"), ([], [], True))

    def test_empty_template_lines_are_ignored(self):
        self.assertEqual(rn.parse_testers_section("## For testers\n\n- What changed:\n- What to test: nothing\n"),
                         ([], [], False))

    def test_missing_section_and_body(self):
        self.assertEqual(rn.parse_testers_section("## Done\n- x"), ([], [], False))
        self.assertEqual(rn.parse_testers_section(None), ([], [], False))


class RenderTests(unittest.TestCase):
    def changes(self, bodies):
        commits = [(str(i), f"Coder title {i} (#{n})") for i, n in enumerate(bodies)]
        return rn.build_changes(commits, bodies.get)

    def test_only_testers_lines_newest_first(self):
        text = rn.render(self.changes({
            1: body("You can turn the camera on phones", ["Turn the camera in Explore"]),
            2: None,  # no section: left out
            3: "## For testers\n\nNothing.\n",
            4: BODY,
        }))
        self.assertEqual(text, "\n".join([
            "What's new", "",
            "- Waterfalls now look like falling water.",
            "- You can turn the camera on phones.",
            "", rn.ALSO_FIXES, "",
            "What to test", "",
            "- Check the frozen fall on Snowy ridge.",
            "- Fly to Cliff falls and watch the water up close.",
            "- Turn the camera in Explore.",
        ]) + "\n")
        self.assertNotIn("Coder title", text)

    def test_no_closing_line_when_every_change_is_listed(self):
        text = rn.render(self.changes({1: body("A", ["B"]), 2: "## For testers\n\nNothing.\n"}))
        self.assertNotIn(rn.ALSO_FIXES, text)

    def test_nothing_to_list(self):
        text = rn.render(self.changes({1: None, 2: "## For testers\n\nNothing.\n"}))
        self.assertIn(f"- {rn.NOTHING_NEW}", text)
        self.assertIn(f"- {rn.PLAY_AS_USUAL}", text)
        self.assertNotIn(rn.ALSO_FIXES, text)

    def test_markdown_headings(self):
        text = rn.render(self.changes({1: BODY}), markdown=True)
        self.assertTrue(text.startswith("## What's new\n"))
        self.assertIn("## What to test", text)
        self.assertNotIn("#1", text)

    def test_kept_short(self):
        bodies = {n: body(f"Change {n}", [f"Test {n}"]) for n in range(1, 20)}
        text = rn.render(self.changes(bodies))
        self.assertEqual(text.count("- Change "), rn.MAX_NEW)
        self.assertEqual(text.count("- Test "), rn.MAX_TEST)
        self.assertIn("- Change 19.", text)
        self.assertNotIn("- Change 1.", text)
        self.assertIn(rn.ALSO_FIXES, text)

    def test_limit(self):
        bodies = {n: body("x" * 900, ["y" * 900]) for n in range(1, 6)}
        text = rn.render(self.changes(bodies), limit=2500)
        self.assertLessEqual(len(text), 2500)
        self.assertIn("What to test", text)

    def test_names_keep_their_case(self):
        text = rn.render(self.changes({1: body("iMessage game in any chat")}))
        self.assertIn("- iMessage game in any chat.", text)


class GitTests(unittest.TestCase):
    def test_reads_first_parent_history(self):
        with tempfile.TemporaryDirectory() as d:
            def g(*a):
                return subprocess.run(["git", "-C", d, *a], check=True, capture_output=True, text=True).stdout
            g("init", "-q", "-b", "main")
            g("config", "user.email", "t@example.com")
            g("config", "user.name", "t")
            for i, msg in enumerate(["Start", "Bigger buttons (#5)", "Docs (#6)"]):
                open(os.path.join(d, f"f{i}"), "w").write(msg)
                g("add", ".")
                g("commit", "-q", "-m", msg)
            cwd = os.getcwd()
            os.chdir(d)
            try:
                self.assertEqual([s for _, s in rn.list_commits("HEAD~2", "HEAD")], ["Bigger buttons (#5)", "Docs (#6)"])
                env = {**os.environ, "GH_TOKEN": ""}
                out = subprocess.run([sys.executable, rn.__file__, "HEAD~2", "HEAD"], capture_output=True, text=True, env=env)
                self.assertEqual(out.returncode, 0)
                self.assertIn(rn.NOTHING_NEW, out.stdout)
                bad = subprocess.run([sys.executable, rn.__file__, "no-such-ref", "HEAD"], capture_output=True, text=True, env=env)
                self.assertEqual(bad.returncode, 0)
                self.assertIn(rn.PLAY_AS_USUAL, bad.stdout)
            finally:
                os.chdir(cwd)


if __name__ == "__main__":
    unittest.main()
