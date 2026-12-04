# Gameplay runtime isolation addendum — 2026-12-04

The first gameplay A session located the engine through its read-only binary
mount and invoked it outside the runtime gate. Preserve that trace as
aborted by the harness. It has no candidate score and consumes no replicate
slot. Replace it with a fresh A replicate 1 in the existing randomized
order. The remaining eleven slots keep their registered order.

The candidate namespace has no engine binary. Its Godot command sends
requests to a separate host broker. Before each top-level invocation, the
broker checks live host Godot processes and available memory. It waits for
an idle runtime and at least 4000 MiB available. When memory falls below
1500 MiB, allow three minutes before rechecking. The broker admits one
invocation at a time and starts it with scratch data, config, and cache
directories in a separate process namespace. Multiplayer scenarios can
start their own peers within that invocation. Trace file opens in the
candidate and brokered engine namespaces.

Before launching candidates, test that direct use of the original engine
path, its installed alias, and both sandbox engine mount paths fails.
Verify that the wrapper fails with the broker absent and that the broker
blocks admission if the runtime is occupied or memory is insufficient.
Run the path-access self-test again before each candidate. Cancel brokered
processes owned by the harness when their request or session ends.

Use the already validated controls, the frozen objective probes, the
independent blinded judge, and the registered 60-minute timebox. Timeouts
score zero. The condition texts, outcome measures, and combined prose
decision remain as registered.
