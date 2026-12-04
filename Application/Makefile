.PHONY: all clean build_clean

all: Honor.tipa

Honor.tipa: build/Build/Products/Debug-iphoneos/Honor.app
	@echo Ad-Hoc signing Honor
	xattr -rc build/Build/Products/Debug-iphoneos/Honor.app
	ldid -SDopamine/Dopamine.entitlements build/Build/Products/Debug-iphoneos/Honor.app/Honor
	ldid -s build/Build/Products/Debug-iphoneos/Honor.app
	rm -rf Payload Honor.ipa Honor.tipa
	mkdir Payload
	cp -r build/Build/Products/Debug-iphoneos/Honor.app Payload/Honor.app
	zip -Ar Honor.ipa Payload
	rm -rf Payload
	cp Honor.ipa Honor.tipa

ifeq ($(NIGHTLY), 1)
build/Build/Products/Debug-iphoneos/Honor.app: FORCE
	xcodebuild -scheme Honor -derivedDataPath build -destination 'generic/platform=iOS' CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO GCC_PREPROCESSOR_DEFINITIONS='NIGHTLY=1 COMMIT_HASH=\"$(COMMIT_HASH)\"'
else
build/Build/Products/Debug-iphoneos/Honor.app: FORCE
	xcodebuild -scheme Honor -derivedDataPath build -destination 'generic/platform=iOS' CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO
endif

clean:
	rm -rf build Payload Honor.ipa Honor.tipa

build_clean:
	rm -rf Payload build

FORCE: ;
