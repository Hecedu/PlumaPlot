import unittest

from changelog import with_section


class WithSection(unittest.TestCase):
    def test_new_file(self):
        self.assertEqual(
            with_section("", "1.2.0", "2027-01-01", "\n- Graphs in 3D\n\n"),
            "# Changelog\n\n## 1.2.0 (2027-01-01)\n\n- Graphs in 3D\n",
        )

    def test_newest_comes_first(self):
        old = with_section("", "1.1.0", "2026-12-01", "- Old")
        self.assertEqual(
            with_section(old, "1.2.0", "2027-01-01", "- New"),
            "# Changelog\n\n## 1.2.0 (2027-01-01)\n\n- New\n\n## 1.1.0 (2026-12-01)\n\n- Old\n",
        )

    def test_retried_release_replaces_its_section(self):
        text = ""
        for version in ["1.0.0", "1.1.0", "1.2.0"]:
            text = with_section(text, version, "2026-12-01", f"- From {version}")
        text = with_section(text, "1.1.0", "2027-01-01", "### New\n\n- Again")
        self.assertEqual(text.count("## 1.1.0"), 1)
        self.assertNotIn("- From 1.1.0", text)
        self.assertIn("## 1.1.0 (2027-01-01)\n\n### New\n\n- Again\n\n## 1.0.0 (2026-12-01)\n\n- From 1.0.0\n", text)
        self.assertIn("## 1.2.0 (2026-12-01)\n\n- From 1.2.0\n\n## 1.1.0", text)

    def test_same_release_twice_changes_nothing(self):
        once = with_section("", "1.2.0", "2027-01-01", "- New")
        self.assertEqual(with_section(once, "1.2.0", "2027-01-01", "- New"), once)

    def test_similar_versions_are_others(self):
        text = with_section("", "11.2.0", "2026-12-01", "- Eleven")
        text = with_section(text, "1.2.01", "2026-12-01", "- Zero one")
        text = with_section(text, "1.2.0", "2027-01-01", "- New")
        for line in ["- Eleven", "- Zero one", "- New"]:
            self.assertIn(line, text)

    def test_backslashes_stay(self):
        self.assertIn(r"- \1 and \n", with_section("", "1.2.0", "2027-01-01", r"- \1 and \n"))

    def test_empty_notes_are_refused(self):
        with self.assertRaises(ValueError):
            with_section("", "1.2.0", "2027-01-01", " \n")


if __name__ == "__main__":
    unittest.main()
