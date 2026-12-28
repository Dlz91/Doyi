APP := Doyi.app
CONTENTS := $(APP)/Contents
SOURCES := $(sort $(shell find Sources/Doyi -name '*.swift'))
TESTS := $(sort $(wildcard Tests/*.swift))
RESOURCES := Sources/Doyi/Resources
STRINGS := $(wildcard $(RESOURCES)/*.lproj/*.strings Tools/*.lproj/*.strings)
FLAGS := -swift-version 6 -module-cache-path .build/ModuleCache
ARCHS := arm64 x86_64
HOST := $(shell uname -m)
FORMAT_PATHS := Sources Tests Tools/Icon.swift Package.swift

.PHONY: build run check check-system format lint package
build: $(CONTENTS)/_CodeSignature/CodeResources

.build/Doyi-%: $(SOURCES) Makefile
	mkdir -p .build
	xcrun swiftc $(FLAGS) -target $*-apple-macos14.0 -Osize -whole-module-optimization $(SOURCES) -o $@

$(CONTENTS)/MacOS/Doyi: $(addprefix .build/Doyi-,$(ARCHS))
	mkdir -p $(CONTENTS)/MacOS
	lipo -create $^ -output $@

ICONS := $(CONTENTS)/Resources/Doyi.icns $(CONTENTS)/Resources/DoyiDark.icns
$(ICONS): $(CONTENTS)/Resources/Doyi%.icns: Tools/Icon.swift Tools/Apricot%.png
	mkdir -p $(CONTENTS)/Resources .build/Doyi$*.iconset
	xcrun swift -module-cache-path .build/ModuleCache Tools/Icon.swift $*
	iconutil -c icns .build/Doyi$*.iconset -o $@

$(CONTENTS)/_CodeSignature/CodeResources: $(CONTENTS)/MacOS/Doyi $(ICONS) Tools/Info.plist $(STRINGS)
	plutil -lint Tools/Info.plist $(STRINGS)
	cp Tools/Info.plist $(CONTENTS)/Info.plist
	cp -R Tools/*.lproj $(RESOURCES)/*.lproj $(CONTENTS)/Resources/
	codesign --force --sign - $(APP)
	codesign --verify --strict $(APP)

run: build
	open $(APP)

.build/Checks: $(SOURCES) $(TESTS) $(STRINGS) Makefile
	mkdir -p .build
	cp -R $(RESOURCES)/*.lproj .build/
	xcrun swiftc $(FLAGS) -target $(HOST)-apple-macos14.0 -D DOYI_CHECKS $(SOURCES) $(TESTS) -o $@

check: .build/Checks
	.build/Checks

check-system: .build/Checks
	.build/Checks --system-read

format:
	xcrun swift-format format --in-place --recursive $(FORMAT_PATHS)

lint:
	xcrun swift-format lint --strict --recursive $(FORMAT_PATHS)

package: build
	bash Tools/package.sh
