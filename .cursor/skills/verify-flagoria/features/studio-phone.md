Drive: drives/studio_phone.gd
Source: Scripts/shell/ingame_menu.gd
Source: Scripts/ui/asset_studio.gd
Source: Scripts/ui/studio_phone_layout.gd
Source: Scripts/ui/studio_timeline.gd

# Portrait asset studio

Open **Menu → Admin → Asset studio** at 1080×1920. The browser sits
above the preview. Play, Step, Loop, the playhead and the clock sit at
the bottom. In landscape the browser and preview sit side by side.

The player-path drive selects a mob and the hero sword, starts looped
playback, and drags the playhead with screen-touch events. It checks
that the touch pauses playback, the preview follows the playhead, and
the drag reaches the endpoint even after leaving the slider.
`portrait-sword-mid-swing` shows the sword hit outline and
`portrait-sword-end` shows the completed swing. Back returns to Admin.
