SHELL := /bin/bash
.PHONY: all build test test-ui package install icon

all: build

build:
	@bash scripts/build.sh app

test:
	@bash scripts/build.sh tests
	@bash scripts/test.sh

test-ui:
	@bash scripts/build.sh tests
	@bash scripts/test.sh --ui

package: build test
	@bash scripts/package.sh

install: build
	@bash scripts/install.sh

icon:
	@mkdir -p build/LidChest.iconset
	@xcrun clang -O2 -fobjc-arc -framework AppKit scripts/Icon.m -o build/Icon
	@build/Icon build/LidChest.iconset
	@iconutil -c icns build/LidChest.iconset -o Resources/LidChest.icns
	@cp build/LidChest.iconset/icon_256x256.png docs/Icon.png
