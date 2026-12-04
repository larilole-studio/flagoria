# Required CI check names

When renaming a required job, update its display name in the workflow, the
matching entry in [the required-check list](../.github/required-checks.txt),
and the required check in GitHub branch protection. Run
`python3 tools/required_checks.py` to check the repository entries.
