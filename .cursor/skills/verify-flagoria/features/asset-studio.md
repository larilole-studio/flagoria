Drive: drives/asset_studio.gd
Source: Scripts/shell/ingame_menu.gd
Source: Scripts/ui/asset_studio.gd

# Asset and animation studio

Open **Menu → Admin → Asset studio** during a match. The local browser filters
the hero, mob and bomb assets by name. Selecting an asset shows its shipped
sprite. Back returns to Admin.

The seed 11 input drive captures `hero-asset`, `mob-asset` and `projectile-asset`
after checking the preview and ends by checking that Back returns to Admin.
Time cost ~10 s per drive.
