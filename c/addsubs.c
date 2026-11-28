#include <asm-generic/errno-base.h> // Error number definitions
#include <linux/limits.h> // Constants for limits (e.g., PATH_MAX)
#define _DEFAULT_SOURCE // Enables GNU extensions
#include <dirent.h> // Directory entry definitions and functions
#include <stdbool.h> // Boolean type definitions
#include <stddef.h> // Common definitions (size_t, NULL, etc.)
#include <stdio.h> // Standard I/O functions
#include <stdlib.h> // Standard library functions (malloc, free, etc.)
#include <string.h> // String manipulation functions
#include <unistd.h> // POSIX operating system API functions
#include <pthread.h> // POSIX threads for multithreading
#include <sys/stat.h> // File status and creation functions (mkdir)
#include <sys/wait.h> // Process termination (waitpid)
#include <errno.h> // Error handling definitions
#include <stc/cstr.h> // C string manipulation library
#define i_keypro cstr
#define i_cmp cstr_raw_cmp
#define i_eq cstr_raw_eq
#define i_keydrop cstr_drop
#define i_keyclone cstr_clone
#include <stc/vec.h> // C vector (dynamic array) implementation

#define DIR_PERMS 0770 // Directory permissions for mkdir
#define RESPONSE_MAX 10 // Maximum length for user response input
#define ARG_COUNT 5 // Expected number of command-line arguments

enum ProgramError {
	LANGUAGE_ERR = 1,
	DIR_ERR,
	NO_FILE_ERR,
	MISMATCH_ERR,
	RESPONSE_ERR,
	USER_CANCEL,
	OUTPUT_MKDIR_ERR,
	ARG_COUNT_ERR,
	FORK_ERR,
	EXEC_ERR,
	MALLOC_ERR,
	REAP_ERR,
	CMD_ERR,
	MKVMERGE_ERR,
};

static const char* program_error_msg(int err) {
	switch (err) {
		case LANGUAGE_ERR:
			return "LANGUAGE_ERR: language not supported.";
		case DIR_ERR:
			return "DIR_ERR: that is not a directory.";
		case NO_FILE_ERR:
			return "NO_FILE_ERR: either there are no video files or sub files that meet the file format specified.";
		case MISMATCH_ERR:
			return "MISMATCH_ERR: no equal ammount of video and sub files.";
		case RESPONSE_ERR:
			return "RESPONSE_ERR: response was too long?";
		case USER_CANCEL:
			return "user cancelled execution.";
		case OUTPUT_MKDIR_ERR:
			return "OUTPUT_MKDIR_ERR: mkdir error out unexepectedly. Check permissios on the directory.";
		case ARG_COUNT_ERR:
			return "ARG_COUNT_ERR: wrong amount of arguments.";
		case FORK_ERR:
			return "FORK_ERR: fork failed.";
		case EXEC_ERR:
			return "EXEC_ERR: exec failed.";
		case MALLOC_ERR:
			return "MALLOC_ERR: malloc failed.";
		case REAP_ERR:
			return "REAP_ERR: reap failed.";
		case CMD_ERR:
			return "CMD_ERR: command exited with non-zero status.";
		case MKVMERGE_ERR:
			return "MKVMERGE_ERR: mkvmerge failed.";
		default:
			return "undefined error";
	}
}

static int program_error_puts_return(int err) {
	puts(program_error_msg(err));
	return err;
}

static const struct {
	const char* lang;
	const char* name;
} LANG_MAP[] = {
	{"kor", "Korean"},
	{"fre", "French"},
	{"ger", "German"},
	{"ita", "Italian"},
	{"por", "Portuguese"},
	{"rus", "Russian"},
	{"chi", "Chinese"},
	{"ara", "Arabic"},
	{"tur", "Turkish"},
	{"jpn", "Japanese"},
	{"eng", "English"},
	{"spa", "Spanish"},
};

#define COUNT(a) (sizeof (a) / sizeof (a)[0])

static const char* langs(const char* lang) {

	if (lang == NULL) {
		return NULL;
	}

	for (size_t i = 0; i < COUNT(LANG_MAP); ++i) {
		if (strcmp(LANG_MAP[i].lang, lang) == 0) {
			return LANG_MAP[i].name;
		}
	}
	return NULL;
}

static pid_t spawn(const char** cmd) {
	pid_t pid = fork();
	if (pid < 0) {
		return pid;
	}

	execvp(cmd[0], (char* const*)cmd);
	_exit(EXEC_ERR);
}

static int reap(pid_t pid) {
	int status;
	while (waitpid(pid, &status, 0) < 0) {
		return REAP_ERR; // only return error if waitpid fails, otherwise keep waiting for child to exit
	}
	if (WIFEXITED(status)) {
		if (WEXITSTATUS(status)) {
			return CMD_ERR; // return error if child exited with non-zero status
		}
	} else {
		return REAP_ERR; //return erro if child is killed or stopped, which should not happen in this program
	}
	return 0;
}

static int addsubs(const char* dir, const char* videoformat, const char* subformat, const char* lang) {
	const char* language = langs(lang);
	if (language == NULL) {
		return program_error_puts_return(LANGUAGE_ERR);
	}

	vec_cstr videofiles = {0};
	vec_cstr subfiles = {0};
	pid_t* pids = NULL;
	size_t pid_counter = 0;
	int result = 0;

	DIR* folder = opendir(dir);
	if (folder == NULL) {
		result = DIR_ERR;
		goto cleanup;
	}

	struct dirent* entry;
	while ((entry = readdir(folder))) {
		if (entry->d_type == DT_REG) {
			if (strstr(entry->d_name, videoformat) != NULL) {
				vec_cstr_emplace(&videofiles, entry->d_name);
			} else if (strstr(entry->d_name, subformat) != NULL) {
				vec_cstr_emplace(&subfiles, entry->d_name);
			}
		}
	}
	closedir(folder);

	if (vec_cstr_is_empty(&videofiles) || vec_cstr_is_empty(&subfiles)) {
		result = NO_FILE_ERR;
		goto cleanup;
	}
	if (vec_cstr_size(&videofiles) != vec_cstr_size(&subfiles)) {
		result = MISMATCH_ERR;
		goto cleanup;
	}

	vec_cstr_sort(&videofiles);
	vec_cstr_sort(&subfiles);
	
	const size_t process_count = (size_t)vec_cstr_size(&videofiles);

	for (;;) {
		puts("Are these pairs correct? (Y/n):");
		for (size_t i = 0; i < process_count; ++i) {
			const cstr* vid = vec_cstr_at(&videofiles, (isize)i);
			const cstr* sub = vec_cstr_at(&subfiles, (isize)i);
			printf("%s \t %s\n", cstr_str(sub), cstr_str(vid));
		}
		
		char response[RESPONSE_MAX];
		if (fgets(response, sizeof(response), stdin) == NULL) {
			result = RESPONSE_ERR;
			goto cleanup;
		}
		if (strstr(response, "n") != NULL) {
			result = USER_CANCEL;
			goto cleanup;
		} else if (strstr(response, "y") != NULL) {
			break;
		} else {
			puts("Invalid response. Please enter 'Y' or 'n'.");
		}
	}

	const char* os = "/output";
	char output_dir[PATH_MAX];
	strcpy(output_dir, dir);
	strcat(output_dir, os);
	int ret = mkdir(output_dir, DIR_PERMS);
	if (ret != 0 && errno != EEXIST) {
		result = OUTPUT_MKDIR_ERR;
		goto cleanup;
	}

	pids = malloc(sizeof *pids * process_count);
	if (pids == NULL) {
		result = MALLOC_ERR;
		goto cleanup;
	}

	for (size_t i = 0; i < process_count; ++i) {
		const cstr* vid = vec_cstr_at(&videofiles, (isize)i);
		const cstr* sub = vec_cstr_at(&subfiles, (isize)i);

		cstr output = cstr_from_fmt("%s/%s", output_dir, *vid);
		cstr lang_f = cstr_from_fmt("0:%s", lang);
		cstr language_f = cstr_from_fmt("0:%s", language);
		bool fork_failed = false;
		c_defer (cstr_drop(&output), cstr_drop(&lang_f), cstr_drop(&language_f)) {
			const char* cmd[] = {
				"mkvmerge",
				"-o",
				cstr_str(&output),
				cstr_str(vid),
				"--language",
				cstr_str(&lang_f),
				"--track-name",
				cstr_str(&language_f),
				cstr_str(sub),
				NULL,
			};

			pid_t pid = spawn(cmd);
			if (pid < 0) {
				result = FORK_ERR;
				fork_failed = true;
			} else {
				pids[pid_counter++] = pid;
			}
		}
		if (fork_failed) { break; };
	}

	for (size_t i = 0; i < pid_counter; ++i) {
		int reap_result = reap(pids[i]);
		if (reap_result == CMD_ERR) {
			result = MKVMERGE_ERR;
			break;
		}
		if (reap_result != 0 && result == 0) {
			result = reap_result;
			break;
		}
	}

cleanup:
	free(pids);
	vec_cstr_drop(&videofiles);
	vec_cstr_drop(&subfiles);
	return result == 0 ? 0 : program_error_puts_return(result);
}

int main(int argc, char* argv[]) {
	if (argc != ARG_COUNT) {
		return program_error_puts_return(ARG_COUNT_ERR);
	}
	int ret = addsubs(argv[1], argv[2], argv[3], argv[4]);
	if (ret != 0) {
		return ret;
	}

	return 0;
}
