Drive: drives/asset_studio.gd
Source: Scripts/shell/ingame_menu.gd
Source: Scripts/ui/asset_studio.gd
Source: Scripts/ui/studio_hero_preview.gd
Source: Scripts/ui/studio_timeline.gd
Source: Scripts/ui/studio_mob_preview.gd
Source: Scripts/ui/studio_projectile_stage.gd
Source: Scripts/ui/studio_projectile_controls.gd

# Asset and animation studio

Open **Menu → Admin → Asset studio** during a match. The local browser filters
the hero, mob and bomb assets by name. Selecting an asset shows its shipped
sprite. Back returns to Admin.

The seed 11 input drive captures `hero-asset`, `mob-asset` and `projectile-asset`
after checking the preview and ends by checking that Back returns to Admin.
Time cost ~10 s per drive.

Choose a direction for the hero sword and use Play, Loop, Step or the playhead.
The outline follows the shipped sword hit shape during the active swing. The
drive captures `sword-hit-window` and `sword-finished` after stepping to both states.

Select an animated mob to preview attack, idle, walk or hurt. The draft frame
rate and attack timings update playback immediately. Contact mobs show the
contact and recovery interval. Spitters show wind-up, release and recovery.
The drive captures `spitter-preview-wind-up`, `spitter-preview-recovery` and
`spitter-preview-edited` after changing the local draft.

Choose Bomb throw, Spitter shot or Tower bolt to preview motion at a target
distance. The stage shows the shipped flight art, bomb fuse, and impact
effects. The cue list gives release, arrival or range limit, and effect end.
The drive changes bomb target distance and captures flight, fuse and blast,
then captures the spitter and tower impact effects.
