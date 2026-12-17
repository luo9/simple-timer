APP := ./build/Release/Timer.app
SIGN_OFF := CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO

.PHONY: default clean build open package test uitest lint format

default: clean build open

clean:
	xcodebuild -quiet clean

build:
	xcodebuild -quiet build $(SIGN_OFF)

open: build
	open $(APP)

# ad-hoc sign + zip → dist/Timer.app.zip
package: build
	codesign --force --deep --sign - $(APP)
	mkdir -p dist && rm -f dist/Timer.app.zip
	ditto -c -k --keepParent $(APP) dist/Timer.app.zip

test:
	xcodebuild -quiet test -scheme Timer -destination 'platform=macOS,arch=arm64' $(SIGN_OFF)

uitest:
	xcodebuild -quiet test -scheme TimerUITests -destination 'platform=macOS,arch=arm64'

lint:
	swiftlint

format:
	swiftlint --fix
