# Layout of the .dmg window, for dmgbuild (https://github.com/dmgbuild/dmgbuild).
# Tools/make-dmg.sh passes app=, background= and icon= with -D.
import os

app = defines["app"]
application = os.path.basename(app)

volume_name = "Calbar"
format = "UDZO"
filesystem = "HFS+"

files = [app]
symlinks = {"Applications": "/Applications"}
# The disk's icon in Finder and on the desktop: the app icon with an eject badge.
icon = defines["icon"]

background = defines["background"]
# The window is 28 points taller than the background, for its title bar.
window_rect = ((200, 160), (660, 368))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
include_icon_view_settings = True

icon_size = 128
text_size = 13
arrange_by = None
grid_spacing = 100
label_pos = "bottom"
icon_locations = {
    application: (170, 200),
    "Applications": (490, 200),
}
