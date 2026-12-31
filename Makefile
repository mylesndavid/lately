APP := build/Lately.app
ID := io.github.mylesndavid.lately
ARCHS := --arch arm64 --arch x86_64
# Signing with a certificate lets macOS remember the permissions you gave from one build to the next.
SIGN_IDENTITY ?= $(or $(shell security find-identity -v -p codesigning | awk '/Developer ID Application|Apple Development/ {print $$2; exit}'),-)

# Apple only notarizes signatures with a timestamp, which a build without a certificate can't have.
TIMESTAMP = $(if $(filter -,$(SIGN_IDENTITY)),,--timestamp)
# Saved once with: xcrun notarytool store-credentials lately
NOTARY_PROFILE ?= lately

VERSION = $(shell plutil -extract CFBundleShortVersionString raw Resources/Info.plist)

.PHONY: app install test icon dmg image notarize release

app:
	swift build -c release $(ARCHS)
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp "$$(swift build -c release $(ARCHS) --show-bin-path)/Lately" $(APP)/Contents/MacOS/
	cp Resources/Info.plist $(APP)/Contents/
	cp Resources/AppIcon.icns $(APP)/Contents/Resources/
	codesign --force --options runtime $(TIMESTAMP) --sign "$(SIGN_IDENTITY)" $(APP)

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

dmg: app image

# Puts the app that is already in build/ on a disk image.
image:
	swift Scripts/make-dmg-background.swift build/dmg.tiff
	rm -f build/Lately.dmg
	uvx dmgbuild@2.0.0 -s Scripts/dmg.py Lately build/Lately.dmg
	codesign --force $(TIMESTAMP) --sign "$(SIGN_IDENTITY)" build/Lately.dmg

# Apple checks the app and then the disk image, and macOS opens both without a warning. The app gets its ticket
# before it goes on the disk image, so that it also opens the first time without internet.
notarize: app
	ditto -c -k --keepParent $(APP) build/Lately.zip
	xcrun notarytool submit build/Lately.zip --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple $(APP)
	$(MAKE) image
	xcrun notarytool submit build/Lately.dmg --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple build/Lately.dmg
	syspolicy_check distribution $(APP)
	spctl --assess --type open --context context:primary-signature --verbose build/Lately.dmg

# install.sh uses the zip.
release: notarize
	ditto -c -k --keepParent $(APP) build/Lately.zip
	gh release create v$(VERSION) build/Lately.dmg build/Lately.zip --title "Lately $(VERSION)" --generate-notes

icon:
	swift Scripts/make-icon.swift Resources/AppIcon.icns
