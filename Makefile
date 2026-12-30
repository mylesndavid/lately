APP := build/Lately.app
ID := io.github.mylesndavid.lately
ARCHS := --arch arm64 --arch x86_64
# Signing with a certificate lets macOS remember the permissions you gave from one build to the next.
SIGN_IDENTITY ?= $(or $(shell security find-identity -v -p codesigning | awk '/Developer ID Application|Apple Development/ {print $$2; exit}'),-)

.PHONY: app install test icon

app:
	swift build -c release $(ARCHS)
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp "$$(swift build -c release $(ARCHS) --show-bin-path)/Lately" $(APP)/Contents/MacOS/
	cp Resources/Info.plist $(APP)/Contents/
	cp Resources/AppIcon.icns $(APP)/Contents/Resources/
	codesign --force --options runtime --sign "$(SIGN_IDENTITY)" $(APP)

install: app
	-pkill -x Lately && sleep 1
	rm -rf /Applications/Lately.app
	cp -R $(APP) /Applications/
# Without a certificate a permission belongs to one exact build. The old entry would look on and do nothing.
ifeq ($(SIGN_IDENTITY),-)
	@tccutil reset Accessibility $(ID) 2>/dev/null || true
endif
	open /Applications/Lately.app

test:
	swift test

icon:
	swift Scripts/make-icon.swift Resources/AppIcon.icns
