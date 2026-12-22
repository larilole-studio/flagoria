#!/usr/bin/env python3
"""Exercise the screenshot gate with PR and issue payloads, offline."""

import unittest
from unittest.mock import Mock

from screenshot_gate import missing_screenshot


class ScreenshotGateTest(unittest.TestCase):
    def setUp(self):
        self.issue = Mock(return_value={"labels": [{"name": "needs-screenshot"}]})

    def missing(self, body, *labels):
        pull_request = {"body": body, "labels": [{"name": label} for label in labels]}
        return missing_screenshot(pull_request, self.issue)

    def test_embedded_images(self):
        for body in (
            '![Screenshot](https://example.org/view.JPG?size=full "Full size")',
            '<IMG width="640" SRC="https://github.com/user-attachments/assets/attachment-id" />',
            "<img src='https://example.org/view.png' alt='Screenshot'>",
            '![Screenshot](<https://github.com/assets/123/attachment-id>)',
        ):
            with self.subTest(body=body):
                self.assertFalse(self.missing(body, "needs-screenshot"))
        self.issue.assert_not_called()

    def test_labeled_pr_requires_embedded_image(self):
        for body in (
            None,
            '[Screenshot](https://example.org/view.png)',
            '![Screenshot](https://example.org/index.html)',
            '![Screenshot](https://example.org/view.png',
            '<img data-src="https://example.org/view.png">',
            '<!-- ![Screenshot](https://example.org/view.png) -->',
            '`![Screenshot](https://example.org/view.png)`',
            '```md\n![Screenshot](https://example.org/view.png)\n```',
        ):
            with self.subTest(body=body):
                self.assertTrue(self.missing(body, "needs-screenshot"))

    def test_linked_issue_requires_evidence(self):
        for keyword in ("Closes", "Fixes", "Resolves", "Part of"):
            with self.subTest(keyword=keyword):
                self.issue.reset_mock()
                self.assertTrue(self.missing(f"{keyword} #42"))
                self.issue.assert_called_once_with(42)
        self.assertFalse(self.missing("Fixes #42\n\n![Screenshot](https://example.org/view.png)"))

    def test_examined_issues_are_unique_and_non_issues_are_ignored(self):
        self.issue.side_effect = [None, {"labels": []}, {"labels": [{"name": "needs-screenshot"}], "pull_request": {}}]
        self.assertFalse(self.missing("Closes #1, Fixes #2, Resolves #2, Part of #3"))
        self.assertEqual([call.args for call in self.issue.call_args_list], [(1,), (2,), (3,)])

    def test_exempt(self):
        self.assertFalse(self.missing("See #42. `Fixes #42` <!-- Closes #42 -->", "bug"))
        self.issue.assert_not_called()


if __name__ == "__main__":
    unittest.main()
