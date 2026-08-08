package main

import "core:flags"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:sort"
import "core:strings"
import "core:thread"
import "core:time"

LANGS := [?][2]string {
	{"jpn", "Japanese"},
	{"eng", "English"},
	{"spa", "Spanish"},
	{"fre", "French"},
	{"chi", "Chinese"},
	{"kor", "Korean"},
	{"deu", "German"},
	{"por", "Portuguese"},
	{"ita", "Italian"},
	{"rus", "Russian"},
	{"zhs", "Chinese Simplified"},
	{"zht", "Chinese Traditional"},
	{"und", "Undetermined"},
	{"ara", "Arabic"},
	{"hin", "Hindi"},
	{"ben", "Bengali"},
	{"pan", "Punjabi"},
	{"jav", "Javanese"},
	{"tam", "Tamil"},
	{"tel", "Telugu"},
	{"vie", "Vietnamese"},
	{"urd", "Urdu"},
	{"tur", "Turkish"},
	{"tha", "Thai"},
	{"pol", "Polish"},
	{"ukr", "Ukrainian"},
}


Args :: struct {
	dir:         string `args:"name=d" usage:"Directory with the video and sub files."`,
	videoformat: string `args:"name=v" usage:"video file extension"`,
	subformat:   string `args:"name=s" usage:"sub file extension"`,
	lang:        string `args:"name=l" usage:"ISO 639-2 language abbreviation"`,
	sync:        bool `args:"name=sync" usage:"sync subtitles with ffs before merging"`,
}

Thread_Data :: struct {
	output_dir: string,
	video:      string,
	sub:        string,
	language:   string,
	track_name: string,
	sync:       bool,
}

get_language :: proc(lang: string) -> (string, bool) {
	for pair in LANGS {
		if pair[0] == lang {
			return pair[1], true
		}
	}
	return "", false
}

run_mkvmerge :: proc(
	output_dir, videofile_src, language, track_name, subfile_src: string,
) -> bool {
	output_path, join_err := filepath.join({output_dir, videofile_src})
	if join_err != nil {
		fmt.eprintfln("failed to build output path: %v", join_err)
		return false
	}

	command := [9]string {
		"mkvmerge",
		"-o",
		output_path,
		videofile_src,
		"--language",
		fmt.tprintf("0:%s", language),
		"--track-name",
		fmt.tprintf("0:%s", track_name),
		subfile_src,
	}
	return run_cmd(os.Process_Desc{command = command[:]})
}

run_ffs :: proc(video, sub_in, sub_out: string) -> bool {
	command := [6]string{"ffs", video, "-i", sub_in, "-o", sub_out}
	return run_cmd(os.Process_Desc{command = command[:]})
}

run_cmd :: proc(desc: os.Process_Desc) -> bool {
	p, err := os.process_start(desc)
	if err != nil {
		fmt.eprintfln("failed to start process: %v", err)
		return false
	}

	state, wait_err := os.process_wait(p)
	if wait_err != nil {
		fmt.eprintfln("process wait error: %v", wait_err)
		return false
	}
	if !state.exited || state.exit_code != 0 {
		fmt.eprintfln("process exited with code %d", state.exit_code)
		return false
	}
	return true
}

thread_proc :: proc(t: ^thread.Thread) {
	data := cast(^Thread_Data)t.data
	defer free(data)

	if data.sync {
		if !run_ffs(data.video, data.sub, data.sub) {
			return
		}
	}

	fmt.printfln("Multiplexing %s", data.video)
	run_mkvmerge(data.output_dir, data.video, data.language, data.track_name, data.sub)
}

main :: proc() {
	args: Args
	parse_err := flags.parse(&args, os.args[1:], style = .Unix)
	if parse_err != nil {
		fmt.eprintln("Usage: addsubs -d <dir> -v <videoformat> -s <subformat> -l <lang> --sync")
		fmt.eprintfln("Error: %v", parse_err)
		os.exit(1)
	}

	if args.dir == "" do args.dir = "."
	if args.videoformat == "" do args.videoformat = "mkv"
	if args.subformat == "" do args.subformat = "srt"
	if args.lang == "" do args.lang = "jpn"

	track_name, found := get_language(args.lang)
	if !found {
		fmt.eprintfln("%s language not supported.", args.lang)
		os.exit(1)
	}

	dir_handle, open_err := os.open(args.dir)
	if open_err != nil {
		fmt.eprintfln("IO error: %v", open_err)
		os.exit(1)
	}
	defer os.close(dir_handle)

	entries, read_err := os.read_dir(dir_handle, -1, context.allocator)
	if read_err != nil {
		fmt.eprintfln("IO error: %v", read_err)
		os.exit(1)
	}

	videofiles := make([dynamic]string)
	subfiles := make([dynamic]string)
	defer delete(videofiles)
	defer delete(subfiles)

	for entry in entries {
		name := entry.name
		if strings.contains(name, args.videoformat) {
			append(&videofiles, name)
		} else if strings.contains(name, args.subformat) {
			append(&subfiles, name)
		}
	}

	sort.quick_sort(videofiles[:])
	sort.quick_sort(subfiles[:])

	if len(videofiles) != len(subfiles) {
		fmt.eprintln("Not the same amount of video and sub files.")
		os.exit(1)
	}

	fmt.println("Joining sub files to these video files.")
	for i := 0; i < len(subfiles); i += 1 {
		fmt.printfln("%s\t%s", subfiles[i], videofiles[i])
	}

	fmt.print("Are these pairs correct? (Y/n): ")
	buf: [8]byte
	n, _ := os.read(os.stdin, buf[:])
	answer := string(buf[:n])
	if strings.contains(answer, "n") {
		fmt.println("User cancelled.")
		os.exit(0)
	}

	output_dir, out_join_err := filepath.join({args.dir, "output"})
	if out_join_err != nil {
		fmt.eprintfln("IO error: %v", out_join_err)
		os.exit(1)
	}
	if mkdir_err := os.make_directory(output_dir); mkdir_err != nil {
		fmt.eprintfln("IO error: %v", mkdir_err)
		os.exit(1)
	}

	threads := make([dynamic]^thread.Thread)
	defer delete(threads)

	for i := 0; i < len(videofiles); i += 1 {
		data := new(Thread_Data)
		data.output_dir = output_dir
		data.video = videofiles[i]
		data.sub = subfiles[i]
		data.language = args.lang
		data.track_name = track_name
		data.sync = args.sync

		t := thread.create(thread_proc)
		t.data = data
		append(&threads, t)
		thread.start(t)
	}

	for t in threads {
		thread.join(t)
		thread.destroy(t)
	}
}
