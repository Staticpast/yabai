FRAMEWORK_PATH = -F/System/Library/PrivateFrameworks
FRAMEWORK      = -framework Carbon -framework Cocoa -framework CoreServices -framework SkyLight
CLI_FLAGS      =
COMMON_FLAGS   = -std=c11 -Wall -Wextra -fvisibility=hidden -mmacosx-version-min=27.0 -fno-objc-arc -arch arm64 -sectcreate __TEXT __info_plist $(INFO_PLIST)
BUILD_FLAGS    = $(COMMON_FLAGS) -g -O0
BUILD_PATH     = ./bin
DOC_PATH       = ./doc
ASSET_PATH     = ./assets
YABAI_SRC      = ./src/manifest.m
INFO_PLIST     = $(ASSET_PATH)/Info.plist
BINS           = $(BUILD_PATH)/yabai

.PHONY: all asan tsan install man clean-build clean

all: clean-build $(BINS)

asan: BUILD_FLAGS=$(COMMON_FLAGS) -g -O0 -fsanitize=address,undefined
asan: clean-build $(BINS)

tsan: BUILD_FLAGS=$(COMMON_FLAGS) -g -O0 -fsanitize=thread,undefined
tsan: clean-build $(BINS)

install: BUILD_FLAGS=$(COMMON_FLAGS) -DNDEBUG -O3
install: clean-build $(BINS)

man:
	asciidoctor -b manpage $(DOC_PATH)/yabai.asciidoc -o $(DOC_PATH)/yabai.1

clean-build:
	rm -rf $(BUILD_PATH)

clean: clean-build

$(BUILD_PATH)/yabai: $(YABAI_SRC)
	mkdir -p $(BUILD_PATH)
	xcrun clang $^ $(BUILD_FLAGS) $(CLI_FLAGS) $(FRAMEWORK_PATH) $(FRAMEWORK) -o $@
