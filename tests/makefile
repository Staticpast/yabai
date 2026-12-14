FLAGS = -DTESTS -DPROFILE=1 -mmacosx-version-min=27.0 -F/System/Library/PrivateFrameworks -framework Carbon -framework Cocoa -framework CoreServices -framework SkyLight

.PHONY: clean build run all screenshots

all: clean build run

clean:
	rm -rf ./bin

build:
	mkdir -p ./bin
	clang ./src/tests.m -o ./bin/tests $(FLAGS)

run:
	./bin/tests

screenshots:
	mkdir -p ./bin
	clang ./src/screenshots.m -o ./bin/screenshots $(FLAGS)
	./bin/screenshots ../assets/readme
