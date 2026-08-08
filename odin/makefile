
NAME=addsubs
BUILD=odin build -out:$(NAME)
VET=-strict-style

build:
	$(BUILD) -o:size $(VET) .

release: build
	strip $(NAME)
	upx --brute $(NAME)

debug:
	$(BUILD) -debug -sanitize:memory $(VET) .
