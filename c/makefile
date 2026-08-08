CFLAGs = -std=c23
DEBUG_FLAGS = -Wall -Werror -O0 -fsanitize=address -g -pedantic
RELEASE_FLAGS = -s

build:
	clang $(CFLAG) $(DEBUG_FLAGS) addsubs.c -o addsubs
	
release: build
	clang $(CFLAGS) $(RELEASE_FLAGS) addsubs.c -o addsubs
	strip addsubs
	upx --brute addsubs

expand:
	gcc -E addsubs.c > addsubs_expanded.c

test_no_args: build
	./addsubs

test_bag_args: build
	/addsubs . . . .

test_lang: build
	./addsubs . . . jpn
