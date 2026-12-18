Drive: drives/studio_shadows.gd
Source: dev_tools/asset_studio.gd
Source: dev_tools/studio_shadows.gd

# Studio shadow anchors

On a desktop checkout with Python and Pillow, open **Menu → Admin → Asset studio → Shadows**. Choose a caster and drag the marked ground row on either preview. Both views use the generator's projection at the selected row. The night view dims the shadow using the configured night multiplier. Save to update the anchor spec and the source sprite's sibling shadow or the shared tile shadow atlas.

The drive compares the same castle framing before and after dragging, saves and runs the generator drift check, then restores the original anchor and PNG through Studio.
