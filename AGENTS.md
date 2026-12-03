# AGENTS.md

Use neutral project language. Keep personal names, email addresses, local
paths, machine names, assistant credits, and other personal details out of
repository content, issue and pull request text, comments, and commit prose.
Preserve platform attribution trailers in commit messages.

Use the trusted repo-local identity for raw author and committer. Stop if it
is missing. Use that identity in every checkout. Install both hooks with
`python3 tools/commit_identity_hook.py install` and
`python3 tools/staged_import_hook.py install`. Never bypass hooks. Use the
configured account for Git and GitHub commands with token overrides unset.

Work in the assigned worktree. Start each Godot run with fresh scratch
`XDG_DATA_HOME`, `XDG_CONFIG_HOME`, and `XDG_CACHE_HOME` directories. Stop
only processes this run started using their recorded PIDs. Never use
`pkill` or `killall`. Store committed verification evidence only on the
orphan `pr-evidence` branch.

The maintainer approves merges, releases, tags, deployments, secret and
permission changes, and destructive Git actions. Passing checks or receiving
advice grants no authority for these actions. Keep open PR history intact.
Open issues and pull requests and comment within the assigned scope.
