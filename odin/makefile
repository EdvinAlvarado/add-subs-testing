
NAME=addsubs
BUILD=odin build -out:$(NAME)

build:
	$(BUILD) -o:size .

release: build
	strip $(NAME)
	upx --brute $(NAME)

debug:
	$(BUILD) -debug -sanitize:memory -vet .
