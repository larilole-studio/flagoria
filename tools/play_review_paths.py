#!/usr/bin/env python3
"""Does a change touch gameplay? Decides the `needs-play-review` label.

Gameplay means player, combat and aim, mobs, scenes, HUD and menus, touch
input, netcode, map generation parameters, tiles and biomes, scores,
inventory, saved worlds, choppable types, and the input map in project.godot.
Audio scripts are not gameplay. A
project.godot change counts only when its [input] section differs; with no
before/after copies given, any project.godot change counts.

It only reads its inputs and never runs project code, so the label workflow
can run it from the base branch on any pull request.

  git diff --name-only origin/main...HEAD | python3 tools/play_review_paths.py \
      --base-project <(git show origin/main:project.godot) --head-project project.godot
Self-test: python3 tools/play_review_paths.py --self-test
"""
from __future__ import annotations

import argparse
import fnmatch
import os
import sys

# fnmatch's "*" also matches "/", so "Player/*" covers the whole folder.
NOT_GAMEPLAY = [
    "debug/*",  # editor-only layouts, not reachable in play
]

GAMEPLAY = [
    "Player/*", "Mobs/*", "*.tscn",
    "flagoria_main.gd",  # host, join, spawn and sync
    "TouchScreenButton.gd", "addons/virtual_joystick/*",  # touch input
    "Scripts/player/player.gd", "Scripts/player/player_input.gd", "Scripts/player/player_combat.gd",
    "Scripts/player/player_camera.gd", "Scripts/player/player_hud.gd", "Scripts/player/player_wall_draw.gd",
    "Scripts/player/player_health.gd",
    "Scripts/mechanics/mobs/mob.gd", "Scripts/mechanics/mobs/mob_spawner.gd", "Scripts/mechanics/mobs/mob_catalog.gd",
    "Scripts/mechanics/npcs/soldier.gd",
    "Scripts/world/TileMap.gd",  # chunk loading, collision, ground sync
    "Scripts/world/world_chunks.gd", "Scripts/world/world_map_params.gd", "Scripts/world/world_cell_queries.gd",
    "Scripts/world/*.gd",  # terrain shape and spawn search for the world map
    "Scripts/mechanics/*.gd",  # cuts, bridges, walls, structures, choppable types (all subfolders)
    "Scripts/world/map_gen.gd",  # session map parameters applied to the world map
    "Scripts/world/MapGenParams.gd",  # map generation defaults and value ranges
    "Scripts/saves/map_save.gd",  # saved worlds: which parameters a world loads with
    "Scripts/ui/hearts_hud.gd", "Scripts/player/map_zoom.gd", "Scripts/ui/radial_menu.gd", "Scripts/ui/soldier_order_radial.gd", "Scripts/ui/soldier_move_mode.gd", "Scripts/player/soldier_command.gd",
    "Scripts/ui/tool_wheel.gd", "Scripts/ui/hud_tool_row.gd",
    "Scripts/shell/MainMenu.gd", "Scripts/shell/menu_join_flow.gd", "Scripts/shell/menu_worlds.gd",
    "Scripts/shell/menu_volume.gd", "Scripts/shell/menu_gameplay_settings.gd",
    "Scripts/ui/MapAdminPanel.gd", "Scripts/ui/world_save_preview.gd",
    "Scripts/player/attack_aim.gd", "Scripts/player/aim_cone_style.gd",  # aimed attacks and the cone's reach
    "Scripts/mechanics/conquest/points.gd", "Scripts/mechanics/conquest/discovery_points.gd",  # score awards
    "Scripts/mechanics/trees/inventory.gd",  # gathered wood
    "Scripts/shell/game_settings.gd",  # mob spawn rate
    "Scripts/world/tile_catalog.gd", "Scripts/world/BiomeCatalog.gd",  # tiles and biome tables of the world map
    "Scripts/saves/world_save.gd",  # what a saved world keeps
    "Scripts/saves/player_save.gd",  # player position, health, wood, score, charted ground
    "Scripts/world/explored_map.gd", "Scripts/ui/map_chart.gd",  # explored terrain and its chart
    "Scripts/ui/parchment_map.gd", "Scripts/ui/map_wood_button.gd",  # parchment full map and its wood controls
    "Scripts/ui/resource_hud.gd", "Scripts/ui/score_hud.gd",
    "Scripts/ui/scoreboard_panel.gd",
    "Scripts/shell/ingame_menu.gd", "Scripts/ui/hud_layout.gd", "Scripts/ui/hud_layout_edit.gd",
    "Scripts/net/tuning_sync.gd",
    "Scripts/shell/quit_prompt.gd", "Scripts/ui/number_pad.gd", "Scripts/ui/hud_layout_edit.tscn",
    "data/interactables/*.tres",  # choppable types: hits, yields, regrowth, art and sounds
    "structures/*.txt",  # placed footprints, terrain and collision
]

def input_section(text: str) -> str:
    lines, inside = [], False
    for line in text.splitlines():
        if line.startswith("["):
            inside = line.strip() == "[input]"
        if inside:
            lines.append(line)
    return "\n".join(lines)


def gameplay_paths(paths: list[str], base_project: str | None, head_project: str | None) -> list[str]:
    hits = []
    for path in paths:
        if any(fnmatch.fnmatchcase(path, g) for g in NOT_GAMEPLAY):
            continue
        if path == "project.godot":
            if base_project is None or head_project is None or \
                    input_section(base_project) != input_section(head_project):
                hits.append(path)
        elif any(fnmatch.fnmatchcase(path, g) for g in GAMEPLAY):
            hits.append(path)
    return hits


def self_test() -> int:
    inp = "[input]\n\nattack={}\n"
    cases = [
        (["Scripts/player/sword.tscn"], None, None, True),
        (["Scripts/mechanics/mobs/mob.gd", "README.md"], None, None, True),
        (["Scripts/ui/map_admin_panel.tscn"], None, None, True),
        (["Scripts/ui/radial_menu.gd"], None, None, True),
        (["Scripts/ui/tool_wheel.gd"], None, None, True),
        (["Scripts/mechanics/npcs/soldier.gd"], None, None, True),
        (["Scripts/ui/soldier_order_radial.gd"], None, None, True),
        (["Scripts/ui/soldier_move_mode.gd"], None, None, True),
        (["Scripts/player/soldier_command.gd"], None, None, True),
        (["Scripts/world/map_gen.gd"], None, None, True),
        (["Scripts/world/map_gen.gd.uid", "docs/audio.md", "tools/verify.sh"], None, None, False),
        (["Scripts/world/MapGenParams.gd"], None, None, True),
        (["Scripts/saves/map_save.gd"], None, None, True),
        (["Scripts/world/MapGenParams.gd.uid", "Scripts/saves/map_save.gd.uid"], None, None, False),
        (["Scripts/world/spawn_finder.gd"], None, None, True),
        (["Scripts/world/terrain_shape.gd.uid"], None, None, False),
        (["Scripts/mechanics/trees/tree_cuts.gd"], None, None, True),
        (["Scripts/mechanics/bridges/bridge_builder.gd"], None, None, True),
        (["Scripts/mechanics/interact/interaction.gd"], None, None, True),
        (["Scripts/mechanics/trees/chop_action.gd"], None, None, True),
        (["Scripts/mechanics/walls/wall_solver.gd.uid"], None, None, False),
        (["Scripts/player/player.gd.uid", "tests/run_tests.gd"], None, None, False),
        (["tests/ui/test_map_zoom.gd", "tests/helpers/test_helpers.gd"], None, None, False),
        (["tools/stress_netcode.py", "tools/stress_scenario_lint.py"], None, None, False),
        (["tools/stress_scenario_lint_allow.txt"], None, None, False),
        (["tests/wall_sync_probe.gd", "tests/net/test_wall_sync.gd"], None, None, False),
        (["tests/wall_break_probe.gd", "tests/net/test_wall_break_sync.gd"], None, None, False),
        (["tests/docker_publish_probe.gd"], None, None, False),
        (["Scripts/player/attack_aim.gd"], None, None, True),
        (["Scripts/player/aim_cone_style.gd"], None, None, True),
        (["Scripts/mechanics/conquest/points.gd"], None, None, True),
        (["Scripts/saves/world_save.gd"], None, None, True),
        (["Scripts/saves/player_save.gd"], None, None, True),
        (["Scripts/shell/ingame_menu.gd"], None, None, True),
        (["Scripts/ui/hud_layout.gd", "Scripts/ui/hud_layout_edit.gd", "Scripts/ui/hud_layout_edit.tscn"], None, None, True),
        (["data/interactables/tree.tres"], None, None, True),
        (["structures/castle.txt"], None, None, True),
        (["Scripts/player/attack_aim.gd.uid", "data/interactables/tree.tres.uid"], None, None, False),
        (["Scripts/audio/combat_sfx.gd", "Scripts/audio/music_player.gd", "tools/render_biomes.gd"], None, None, False),
        (["project.godot"], None, None, True),
        (["project.godot"], "[application]\nname=1\n" + inp, "[application]\nname=2\n" + inp, False),
        (["project.godot"], inp + "[physics]\n", inp + "jump={}\n[physics]\n", True),
    ]
    fail = 0
    for paths, base, head, want in cases:
        got = bool(gameplay_paths(paths, base, head))
        if got != want:
            print("FAIL %s: got %s, want %s" % (paths, got, want), file=sys.stderr)
            fail += 1
    print("play_review_paths self-test: %d/%d ok" % (len(cases) - fail, len(cases)))
    return 1 if fail else 0


def read_opt(path: str | None) -> str | None:
    if not path or not os.path.exists(path):
        return None
    with open(path, encoding="utf-8", errors="replace") as fh:
        return fh.read()


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--files", help="changed paths, one per line (default: stdin)")
    ap.add_argument("--base-project", help="project.godot before the change")
    ap.add_argument("--head-project", help="project.godot after the change")
    ap.add_argument("--labeled", action="store_true", help="has needs-play-review: gameplay=true")
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()
    if args.self_test:
        return self_test()
    text = read_opt(args.files) if args.files else sys.stdin.read()
    paths = [p.strip() for p in (text or "").splitlines() if p.strip()]
    hits = gameplay_paths(paths, read_opt(args.base_project), read_opt(args.head_project))
    for path in hits:
        print("gameplay: " + path)
    gameplay = bool(hits) or args.labeled
    out = os.environ.get("GITHUB_OUTPUT")
    if out:
        with open(out, "a") as fh:
            fh.write("gameplay=%s\n" % str(gameplay).lower())
    return 0


if __name__ == "__main__":
    sys.exit(main())
