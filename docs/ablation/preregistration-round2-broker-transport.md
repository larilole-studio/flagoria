# Gameplay broker transport addendum — 2026-12-04

The inner command sandbox denied the broker's Unix socket request during
the virtual-display preflight. Keep its network restrictions in place.
The broker reads requests and returns output through a private per-run
mailbox shared with the launcher. It handles one request at a time, checks
the same process and memory gates, and cancels a request when the client
heartbeat stops. The engine still runs in its own process namespace and
its binary is unavailable to the candidate.

The preflight must pass inside the inner command sandbox end to end,
including a brokered virtual-display invocation. This transport correction
was made during preflight. The corrected batch had no launched candidates.
The recorded replacements, timing, grading, and retention rules remain
as registered.
