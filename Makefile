APP := build/macOS Clipboard.app
ID := io.github.mylesndavid.macos-clipboard
ARCHS := --arch arm64 --arch x86_64
# Set to a Developer ID to keep the Accessibility permission between builds.
SIGN_IDENTITY ?= -

.PHONY: app install test icon

app:
	swift build -c release $(ARCHS)
	rm -rf "$(APP)"
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources"
	cp "$$(swift build -c release $(ARCHS) --show-bin-path)/MacOSClipboard" "$(APP)/Contents/MacOS/"
	cp Resources/Info.plist "$(APP)/Contents/"
	cp Resources/AppIcon.icns "$(APP)/Contents/Resources/"
	codesign --force --options runtime --sign "$(SIGN_IDENTITY)" "$(APP)"

install: app
	-pkill -x MacOSClipboard && sleep 1
	rm -rf "/Applications/macOS Clipboard.app"
	cp -R "$(APP)" /Applications/
# macOS ties the permission to the exact unsigned build. The old entry would look on and do nothing.
ifeq ($(SIGN_IDENTITY),-)
	@tccutil reset Accessibility $(ID) 2>/dev/null || true
endif
	open "/Applications/macOS Clipboard.app"

test:
	swift test

icon:
	swift Scripts/make-icon.swift Resources/AppIcon.icns
