# Flagoria vision

> A living document. It captures where Flagoria comes from and where it is heading, and it is meant to be revised as the game evolves.

## Why it exists

Flagoria is an experiment for an era where anyone can make their own game. Builds are play-tested with live feedback ("I like this, I don't like that"), and the game is iterated from that. Every change should be easy to try quickly.

## Origins

Flagoria started about two years ago as the first iteration of a live-coded game.

## The core fascination: procedural maps

What drives Flagoria is procedural map generation: worlds that are generated, not hand-painted, so every match plays on fresh ground.

## The original concept

The first idea was capture the flag on floating islands, inspired by Age of Empires. That turned out hard to build in full, so the game became islands with player-versus-player combat between two players.

## Core game

Capture the flag on floating islands. Build a village: walls, city walls, and buildings that are generated procedurally, update procedurally, and blend with each other (procedural city walls are a favourite idea). Mix in tower defense: a base holds flags, can expand and conquer other bases to collect their flags, and loses at zero flags.

## Endless possibilities

Like real life: Flagoria should be an open playground for everything in the world, not just the terrain — items, players, clothing, buildings, and how they all fit together.

## Buildings from building blocks

Buildings are generated from modular pieces, combined with techniques such as wave function collapse plus constraints, so every building always makes sense structurally and visually.

## Multiplayer is a hard requirement

Multiplayer is essential and non-negotiable. Every change has to keep two-player PvP working, and features that break or sideline multiplayer are out of scope.

There is no public release planned for now, but the multiplayer experience should still be great. The target is an always-running server that friends connect to and play on: the server runs in a Docker container (`docker compose up` on a home machine), and friends join over a VPN.

### Dedicated servers

Multiplayer clients join a dedicated server from **Multiplayer**. Start the server with `godot --headless --path . -- --server` or [Docker Compose](docs/docker-dedicated-server.md). The server uses ENet on UDP port `9786` by default and can use WebSocket for a tunneled connection. See [Dedicated server](docs/dedicated-server.md) for setup and verification.

The headless `test_dedicated_session_smoke` checks movement and reconnection with two clients. The [two-player play-test checklist](README.md#two-player-play-test-checklist) covers movement and combat in two game windows.

## Inspectable without playing

Every system should be runnable and reviewable headless, without booting the full game: render a map to ASCII or PNG, print map stats as JSON, snapshot UI scenes, and run individual systems in isolation. That way bots and CI can review visuals and catch regressions as easily as a person play-testing a build.

## Roadmap

**First step:** an in-game admin menu to set every map generation parameter before a new match (no hardcoding, no recompile).

**Next:** save the current map and keep playing it later.

**Current focus:** a procedural map that is genuinely strong and fun to explore — island shapes, terrain, shorelines, vegetation, props, and how they are placed.

**Long term:** make everything procedural, weapons included. Options: building-block formulas that combine parts into mix-and-match weapons (for example a sword = handle + edge + runes, three options each, with formulas over each block's elements scoring the weapon's stats), or dice-roll rules with a maximum size and rolled stats. Either way, every game is unique.

## Iterating on this document

This vision is a living doc. Update it when the direction changes, and keep it short.
