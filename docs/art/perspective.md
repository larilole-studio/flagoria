# Front-facing 3/4 building perspective

Use this projection for every new or replacement building and structure sprite.

Use the castle (`art/structures/castle_a_*.png`), tower (`art/structures/tower_*.png`), stone walls, palisade, mine and sawmill as in-game references. See the [structure atlas spec](structures-final/FINAL_SPEC.md) for palette, materials and footprints.

## 1. Projection

Front-facing 3/4 top-down, orthogonal to the 16 px grid:

- **Base:** the south edge of the building is a flat horizontal line, parallel to the bottom of the grid.
- **Sides:** left and right outer edges are strictly vertical. Left and right walls are the same width.
- **Faces visible:** the south-facing front wall (door, windows, gate, ladder) **and** the roof or top surface above it.
- **Symmetry:** the silhouette is left-right balanced, apart from lighting and small props. Doors and banners sit on the front plane.
- **Ground:** terrain and islands under the building stay flat top-down, with no cliff underside and no floor drawn in perspective.

## 2. Forbidden

- Horizontal rotation or a turned corner: a corner of the building pointing at the camera.
- A receding side wall: the east or west face visible beside the front, narrowing toward the back.
- Oblique or isometric projection: diamond footprints, diagonal base lines, 2:1 slopes used as structure edges.
- A roof ridge that runs away from the camera toward a back corner, or a roof apex pushed to the back.
- Pure top-down (floorplan, no front wall) for anything that stands up.
- Pure side view (front wall only, no roof or top).
- Mixed projection inside one sprite, for example a front-facing base under a corner-view roof.
- Runtime rotation of a building sprite to show another facing. Facing changes use a facing marker, not a rotated sprite.

Exceptions: flat decks that sit on the ground or water (bridges, docks) may show mostly top, with axis-aligned edges and a short edge band. Organic props such as boulders may have rounded outlines, but their openings, frames and bases still face south.

## 3. Roof-to-front ratio

- Single 16 px tile pieces (walls, palisade, low props): about **7 px top cap and 6 px south front**, plus the 1 px outline.
- Multi-tile buildings: roof or top on the north part, front wall on the south part, in roughly equal parts. The front wall must be tall enough to read at phone size.
- Roofs seen from the front: horizontal front eave; the front slope faces the camera; side slopes, if shown, are equal and mirrored; the ridge is horizontal or ends in a centred point.

## 4. Light, outline, palette

- **Light:** from the top-left. Highlight on tops and left faces, base tone on the south front, dark tone on right edges and undersides. Lighting may be asymmetric; geometry may not.
- **Outline:** 1 px `#2a2238` on the outer silhouette. The hero keeps its own `#141b1b` outline.
- **Palette:** v1.1 only (32 colours). Opaque pixels only; no baked translucent shadows. Ground shadows come from the shared ground-cast system.

## 5. Grid, footprint, overhang, pivot

- Draw at 1x on the **16 px grid**. Present at integer scales only (x1, x4, x8), nearest-neighbour.
- Keep the building mass inside its footprint. Declare footprint, collision and overhang separately.
- North overhang (roof, canopy) at most 8 px for third-tier buildings; one tile only for tall narrow towers. South aprons stay inside the declared plot.
- **Y-sort pivot** on the south edge of the ground footprint. Overhangs do not move it.
- Sprites are authored upright and stay upright for every placement rotation.

## 6. Size hierarchy (summary)

The **castle is the largest building**. Order: castle > barracks or defense tower > guard post / mine / sawmill / watermill / houses > walls, palisade and bridges. The hero (about 15 px), pines and rocks are scale rulers. A perspective fix must not make a building taller or wider than its tier allows.

## 7. Pass/fail self-check

Answer each before sending a mockup. Any "no" is a fail.

1. Is the south base a flat horizontal line?
2. Are the left and right outer edges vertical, with no slanted or stepped-inward side?
3. Are both the south front wall and the roof or top visible?
4. Is no side wall visible, and no corner turned toward the camera?
5. Is the roof drawn from the front (horizontal eave, ridge not running to a back corner)?
6. Is the silhouette left-right balanced, apart from lighting?
7. Does it match the castle, walls and the structure atlas when placed side by side at the same scale?
8. Is the terrain under it flat, with no cliff underside?
9. Light from the top-left, 1 px `#2a2238` outline, palette v1.1 only, no translucent baked shadow?
10. 16 px grid, integer nearest-neighbour scales, footprint, collision, overhang and south-edge pivot declared?
11. Size within its tier, with the castle still the largest, checked next to the castle, the hero and a pine?
12. Shown at x1 and x4 on a real island, with idle and working frames if animated, and the building mass unchanged across the loop?
