LIBARY_FLAGS = -L/home/edvin/.local/lib/ -lstc
INCLUDE_FLAGS = -I/home/edvin/.local/include/
CFLAGS = -std=c23 $(INCLUDE_FLAGS)
DEBUG_FLAGS = -Wall -Werror -O0 -fsanitize=address -g -pedantic
RELEASE_FLAGS = -s

build:
	clang $(CFLAGS) $(DEBUG_FLAGS) addsubs.c -o addsubs $(LIBARY_FLAGS)
	
release: 
	clang $(CFLAGS) $(RELEASE_FLAGS) addsubs.c -o addsubs $(LIBARY_FLAGS)
	strip addsubs
	upx --ultra-brute addsubs

expand:
	gcc -E addsubs.c > addsubs_expanded.c

test_no_args: build
	./addsubs

test_bad_args: build
	./addsubs . . . .

test_lang: build
	./addsubs . mkv srt jpn
