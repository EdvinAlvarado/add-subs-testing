#+feature dynamic-literals


package main

import "core:flags"
import "core:fmt"
import "core:mem"
import "core:os"
import "core:strings"


Error :: enum {
	LangError,
	MismatchError,
	NoFilesError,
	ExitError,
	InputError,
	JoinError,
}

Args :: struct {
	dir:         ^os.File `args:"pos=0" usage:"Directory containing video and subtitle files"`,
	videoformat: string `args:"pos=1" usage:"Video file format (e.g., mkv, mp4)"`,
	subformat:   string `args:"pos=2" usage:"Subtitle file format (e.g., srt, ass)"`,
	lang:        string `args:"pos=3" usage:"Language code for the subtitle track (e.g., eng, jpn)"`,
	sync:        bool `usage:"Whether to sync subtitles using ffs before merging"`,
}

mkvmerge :: proc(
	videofile_src, subfile_src, language, trackname, output_dir: string,
) -> (
	os.Process,
	os.Error,
) {
	videofile_name := os.base(videofile_src)
	videofile_out, err := os.join_path({output_dir, videofile_name}, context.allocator)
	if err != nil {
		fmt.eprintln("Allocator error")
	}

	cmd := []string {
		"mkvmerge",
		"-o",
		videofile_out,
		videofile_src,
		"--language",
		strings.concatenate({"0:", language}),
		"--track-name",
		strings.concatenate({"0:", trackname}),
		subfile_src,
	}
	return os.process_start({command = cmd})
}

ffs :: proc(video, sub_in, sub_out: string) -> (os.Process, os.Error) {
	cmd := []string{"ffs", video, "-i", sub_in, sub_out}
	return os.process_start({command = cmd})
}

sort_strings_in_place :: proc(items: []string) {
	for i := 0; i < len(items) - 1; i += 1 {
		for j := i + 1; j < len(items); j += 1 {
			if strings.compare(items[j], items[i]) < 0 {
				items[i], items[j] = items[j], items[i]
			}
		}
	}
}

addsubs :: proc(args: ^Args) -> Error {
	langs := map[string]string {
		"jpn" = "Japanese",
		"eng" = "English",
		"spa" = "Spanish",
		"fre" = "French",
		"chi" = "Chinese",
		"kor" = "Korean",
		"deu" = "German",
		"por" = "Portuguese",
		"ita" = "Italian",
		"rus" = "Russian",
		"zhs" = "Chinese Simplified",
		"zht" = "Chinese Traditional",
		"und" = "Undetermined",
		"ara" = "Arabic",
		"hin" = "Hindi",
		"ben" = "Bengali",
		"pan" = "Punjabi",
		"jav" = "Javanese",
		"tam" = "Tamil",
		"tel" = "Telugu",
		"vie" = "Vietnamese",
		"urd" = "Urdu",
		"tur" = "Turkish",
		"tha" = "Thai",
		"pol" = "Polish",
		"ukr" = "Ukrainian",
	}
	defer delete(langs)

	lang, ok := langs[args.lang]
	if !ok {
		fmt.eprintln("Language code not recognized: ", args.lang)
		return .LangError
	}

	videofiles := make([dynamic]string, 0, 12)
	defer delete(videofiles)
	subfiles := make([dynamic]string, 0, 12)
	defer delete(subfiles)

	files, err_dir := os.read_all_directory(args.dir, context.allocator)
	if err_dir != nil {
		fmt.eprintln("Error reading directory: ", err_dir)
		return .InputError
	}

	for file in files {
		name := file.name
		ext := name[len(name) - 3:]

		if ext == args.videoformat {
			append(&videofiles, file.fullpath)
		} else if ext == args.subformat {
			append(&subfiles, file.fullpath)
		}
	}


	if len(videofiles) == 0 {
		fmt.eprintln("No video files found in directory: ", os.name(args.dir))
		return .NoFilesError
	}

	if len(videofiles) != len(subfiles) {
		fmt.eprintln("Number of video files does not match number of subtitle files")
		return .MismatchError
	}

	sort_strings_in_place(videofiles[:])
	sort_strings_in_place(subfiles[:])

	vids := videofiles[:]
	subs := subfiles[:]

	iter := soa_zip(vid = vids, sub = subs)
	fmt.println("Joining following subtitles to these videos:")
	for v, _ in iter {
		fmt.println("%s\t%s", v.sub, v.vid)
	}

	// User Confirmation
	fmt.println("Proceed? (y/n)")
	buf: [5]u8
	_, err_in := os.read(os.stdin, buf[:])
	if err_in != nil {
		fmt.eprintln("Error reading input: ", err_in)
		return .InputError
	}
	input := string(buf[:])
	if strings.contains(input, "n") {
		fmt.println("Aborting...")
		return .ExitError
	}

	output_dir, ee := os.join_path({os.name(args.dir), "output"}, context.allocator)

	if ee != nil {
		fmt.eprintln("Error creating output directory: ", ee)
		return .JoinError
	}
	err := os.make_directory(output_dir)
	if err != nil {
		fmt.eprintln("Error creating output directory: ", ee)
		return .JoinError
	}

	for v, _ in iter {
		if args.sync {
			process_ffs, err_f := ffs(v.vid, v.sub, v.sub)
			if err_f != nil {
				fmt.eprintln("Error syncing subtitles: ", err)
				return .JoinError
			}
			process_wait, err_wait := os.process_wait(process_ffs)
			if err != nil {
				fmt.eprintln("Error waiting for ffs process: ", err_wait)
				return .JoinError
			}
			if process_wait.exit_code != 0 {
				fmt.eprintln("ffs process exited with code: ", process_wait.exit_code)
				return .JoinError
			}
		}

		process_mkv, err_mk := mkvmerge(v.vid, v.sub, args.lang, lang, output_dir)
		if err_mk != nil {
			fmt.eprintln("Error merging subtitles: ", err)
			return .JoinError
		}
		process_wait, err_wait := os.process_wait(process_mkv)
		if err != nil {
			fmt.eprintln("Error waiting for mkvmerge process: ", err_wait)
			return .JoinError
		}
		if process_wait.exit_code != 0 {
			fmt.eprintln("mkvmerge process exited with code: ", process_wait.exit_code)
			return .JoinError
		}
	}

	return nil
}

main :: proc() {
	when ODIN_DEBUG {
		track: mem.Tracking_Allocator
		mem.tracking_allocator_init(&track, context.allocator)
		context.allocator = mem.tracking_allocator(&track)

		defer {
			if len(track.allocation_map) > 0 {
				fmt.eprintf("=== %v allocations not freed: ===\n", len(track.allocation_map))
				for _, entry in track.allocation_map {
					fmt.eprintf("- %v bytes @ %v\n", entry.size, entry.location)
				}
			}
			mem.tracking_allocator_destroy(&track)
		}
	}


	args: Args
	flags.parse_or_exit(&args, os.args)
	err := addsubs(&args)
	if err != nil {
		fmt.eprintln("Error: ", err)
		os.exit(1)
	}
}
