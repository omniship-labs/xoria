"""Tests for tools/ci/release_notes.py. Run: python3 -m unittest discover -s tools/ci/tests"""

import os
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import release_notes as rn  # noqa: E402

BODY = """## What and why

Waterfalls were flat.

## For testers

<!-- what a tester sees -->
- What changed: Waterfalls now look like falling water.
- What to test: Fly to Cliff falls and watch the water up close.
- What to test: Check the frozen fall on Snowy ridge.

## Done

- Things.
"""


class ParseTests(unittest.TestCase):
    def test_pr_number_is_the_last_ref(self):
        self.assertEqual(rn.pr_number("Make the waterfalls fall (#531) (#541)"), 541)
        self.assertEqual(rn.pr_number("Fix things (#12)"), 12)
        self.assertIsNone(rn.pr_number("Direct commit"))

    def test_clean_title(self):
        self.assertEqual(rn.clean_title("Make the waterfalls fall (#531) (#541)"), "Make the waterfalls fall")
        self.assertEqual(rn.clean_title("fix(ui): keep labels readable (#3)"), "Keep labels readable")
        self.assertEqual(rn.clean_title("iMessage game on the joined world (#308) (#479)"),
                         "iMessage game on the joined world")
        self.assertEqual(rn.clean_title("XoriaKit: play a friend (#480)"), "XoriaKit: play a friend")

    def test_testers_section(self):
        changed, to_test, nothing = rn.parse_testers_section(BODY)
        self.assertEqual(changed, ["Waterfalls now look like falling water."])
        self.assertEqual(to_test, ["Fly to Cliff falls and watch the water up close.",
                                   "Check the frozen fall on Snowy ridge."])
        self.assertFalse(nothing)

    def test_nothing_for_testers(self):
        self.assertEqual(rn.parse_testers_section("## For testers\n\nNothing, CI only.\n"), ([], [], True))
        self.assertEqual(rn.parse_testers_section("## For testers\n\n- None\n\n## Done\n"), ([], [], True))

    def test_template_placeholders_are_ignored(self):
        body = "## For testers\n\n- What changed:\n- What to test: nothing\n"
        self.assertEqual(rn.parse_testers_section(body), ([], [], False))

    def test_missing_section_and_body(self):
        self.assertEqual(rn.parse_testers_section("## Done\n- x"), ([], [], False))
        self.assertEqual(rn.parse_testers_section(None), ([], [], False))


class HintTests(unittest.TestCase):
    def test_land_hint_only_for_real_lands(self):
        hints = rn.area_hints(["assets/art/cliff_falls/x.glb", "assets/art/water/foam.png"])
        self.assertEqual(hints[0], "Fly to Cliff falls and look around it, up close and from high up.")
        self.assertNotIn("Water", " ".join(hints))

    def test_hints_dedupe_and_skip_internal(self):
        hints = rn.area_hints(["game/audio/a.gd", "assets/audio/b.ogg", "docs/x.md", "tests/test_a.gd"])
        self.assertEqual(hints, [rn.AREAS[0][1]])

    def test_internal_change(self):
        self.assertTrue(rn.Change("CI", 1, files=[".github/workflows/build.yml", "tools/ci/x.py"]).internal)
        self.assertFalse(rn.Change("UI", 2, files=["game/ui/menu.gd"]).internal)
        self.assertFalse(rn.Change("Doc", 3, files=["docs/a.md"], changed=["Shown."]).internal)


class RenderTests(unittest.TestCase):
    def changes(self):
        return rn.build_changes(
            [("a", "Make the waterfalls fall (#531) (#541)"),
             ("b", "Build the web once per PR (#529)"),
             ("c", "Give every land its own people (#521)"),
             ("d", "Remove the old ring (#500)")],
            {"a": ["assets/art/cliff_falls/fall.gd"], "b": [".github/workflows/build.yml"],
             "c": ["game/villagers/brain.gd"], "d": ["game/world/sky.gd"]}.get,
            {541: BODY, 500: "## For testers\n\nNothing.\n"}.get)

    def test_plain_text(self):
        text = rn.render(self.changes())
        self.assertTrue(text.startswith("What's new\n\n- Waterfalls now look like falling water.\n"))
        self.assertIn("- Give every land its own people.", text)
        self.assertNotIn("Remove the old ring", text)
        self.assertNotIn("web once per PR", text)
        self.assertIn("What to test\n\n- Fly to Cliff falls and watch the water up close.", text)
        self.assertIn(rn.AREAS[5][1], text)  # villagers hint for the PR without its own lines
        self.assertTrue(text.rstrip().endswith("Also 1 change to builds, tests or documentation."))
        self.assertNotIn("#541", text)

    def test_markdown_links_pull_requests(self):
        text = rn.render(self.changes(), repo="o/r", markdown=True)
        self.assertIn("## What's new", text)
        self.assertIn("([#541](https://github.com/o/r/pull/541))", text)

    def test_nothing_visible(self):
        changes = [rn.Change("CI", 1, files=[".github/x.yml"])]
        text = rn.render(changes)
        self.assertIn("No changes you can see since the last build.", text)
        self.assertIn("Play a game and check nothing has broken.", text)

    def test_limit_keeps_newest(self):
        changes = [rn.Change(f"Change number {i} " + "x" * 80, i, files=["game/ui/a.gd"]) for i in range(80)]
        text = rn.render(changes, limit=1000)
        self.assertLessEqual(len(text), 1000)
        self.assertIn("Change number 79", text)
        self.assertNotIn("Change number 0 ", text)
        self.assertRegex(text, r"And \d+ earlier changes\.")
        self.assertIn("What to test", text)


class GitTests(unittest.TestCase):
    def test_reads_first_parent_history(self):
        with tempfile.TemporaryDirectory() as d:
            def g(*a):
                return subprocess.run(["git", "-C", d, *a], check=True, capture_output=True, text=True).stdout
            g("init", "-q", "-b", "main")
            g("config", "user.email", "t@example.com")
            g("config", "user.name", "t")
            for name, msg in [("README.md", "Start"), ("game/ui/a.gd", "Bigger buttons (#5)"),
                              ("docs/b.md", "Docs (#6)")]:
                os.makedirs(os.path.dirname(os.path.join(d, name)) or d, exist_ok=True)
                open(os.path.join(d, name), "w").write(msg)
                g("add", ".")
                g("commit", "-q", "-m", msg)
            cwd = os.getcwd()
            os.chdir(d)
            try:
                commits = rn.list_commits("HEAD~2", "HEAD")
                self.assertEqual([s for _, s in commits], ["Bigger buttons (#5)", "Docs (#6)"])
                self.assertEqual(rn.commit_files(commits[0][0]), ["game/ui/a.gd"])
                out = subprocess.run([sys.executable, rn.__file__, "HEAD~2", "HEAD"],
                                     capture_output=True, text=True, env={**os.environ, "GH_TOKEN": ""})
                self.assertEqual(out.returncode, 0)
                self.assertIn("- Bigger buttons.", out.stdout)
                self.assertIn("Also 1 change", out.stdout)
                bad = subprocess.run([sys.executable, rn.__file__, "no-such-ref", "HEAD"],
                                     capture_output=True, text=True, env={**os.environ, "GH_TOKEN": ""})
                self.assertEqual(bad.returncode, 0)
                self.assertIn("No changes you can see", bad.stdout)
            finally:
                os.chdir(cwd)


if __name__ == "__main__":
    unittest.main()
