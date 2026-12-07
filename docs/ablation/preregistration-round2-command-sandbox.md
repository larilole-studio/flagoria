# Gameplay command sandbox addendum — 2026-12-04

The first brokered launch exposed an infrastructure error before the model
could run a shell command. The inner command sandbox tried to create its
temporary mounts against the backing path of a shared temporary filesystem.
That path was deliberately masked. Stop the batch and preserve the A and
interrupted C traces as harness aborts. Replace those two slots with fresh
clones in the recorded order. The original gate-bypass trace also remains
excluded. None of these sessions receives a candidate score.

Give the candidate namespace a private temporary filesystem. Share only
the broker socket, the display socket directory, and the display authority
file needed for a brokered request. Repeat the original fail-closed tests
and require a successful inner command sandbox preflight that creates a
temporary directory and reads the candidate checkout before each launch.
Test the display route from the inner sandbox. Stop for an infrastructure
review if a completed session records no command execution.

The runtime gate, timebox, conditions, grade, and prose decision follow
the existing protocols.
