on run argv
    set volumeName to item 1 of argv
    tell application "Finder"
        repeat 50 times
            if exists disk volumeName then exit repeat
            delay 0.2
        end repeat
        tell disk volumeName
            open
            delay 0.5
            set w to container window
            set current view of w to icon view
            set toolbar visible of w to false
            set statusbar visible of w to false
            set bounds of w to {180, 120, 860, 620}
            set opts to icon view options of w
            set arrangement of opts to not arranged
            set icon size of opts to 116
            set text size of opts to 14
            set background picture of opts to file ".background:install.tiff"
            set position of item "Tidy.app" to {165, 215}
            set position of item "Applications" to {515, 215}
            update without registering applications
            delay 1
            close w
            delay 1
        end tell
    end tell
end run
