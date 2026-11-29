---
name: bug-classification
description: "Classify changes and mark bug fixes before committing or opening a pull request."
---

# Classify and mark bug fixes

Before committing or opening a PR, decide whether the change restores intended
behavior, adds a feature or enhancement, or maintains code or docs without
changing behavior. Only the first counts as a fix.

Playtest feedback counts as a bug report if a released or test build behaves
worse than intended, including a build called unplayable, broken, or stuck, or a
player unable to do a core action. Every PR in the iteration that follows such
feedback counts as a fix, even with a feature-style title. Requests for new
capabilities are enhancements. Fixing failing CI or flakes also counts as a fix.

Start the commit subject with `fix:` or `fix(<scope>):`, or add trailers at the
end of the commit message for a sentence-style subject. Trailers can also
accompany a `fix:` subject. Use `Fixes-Bug: #N` when there is a tracking issue
and one `Bug-Source: playtest`, `Bug-Source: ci`, or `Bug-Source: report`.
A bare leading `Fix ` does not count.

Apply the existing `bug` label to the PR and its issue, if any. For backfills,
label the historical PR and issue and keep commit history unchanged. See
[Bug classification](../../../docs/bug-classification.md).
