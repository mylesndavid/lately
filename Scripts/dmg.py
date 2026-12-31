# How the disk image looks. Read by dmgbuild, see `make dmg`.
files = ["build/Lately.app"]
symlinks = {"Applications": "/Applications"}
icon = "Resources/AppIcon.icns"
background = "build/dmg.tiff"
window_rect = ((200, 200), (560, 360))
icon_size = 128
text_size = 13
icon_locations = {"Lately.app": (150, 170), "Applications": (410, 170)}
format = "ULFO"
filesystem = "HFS+"
