#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#include <shellapi.h>
#include <io.h>
#include <fcntl.h>
#else
#include <unistd.h>
#endif

typedef struct { const char *flag; int arity; int index; } Option;
typedef struct { const char *target; const char *value; int opt; } Launch;
static const Option options[] = {
@@OPTIONS@@
};
static const Launch defaults[] = {
@@LAUNCH@@
};
static const char *help_path = @@HELP@@;
static const char *color_path = @@COLOR@@;
typedef struct { int state; const char *flag; int arity; int target; } HelpRule;
static const HelpRule help_rules[] = {
@@HELPRULES@@
};
static const struct { const char *plain; const char *color; } help_pages[] = {
@@HELPPAGES@@
};

static void *allocate(size_t bytes) {
    void *memory = calloc(bytes, 1);
    if (!memory) { fputs("Cannot allocate launcher memory\n", stderr); exit(127); }
    return memory;
}

#ifdef _WIN32
static wchar_t *wide(const char *text) {
    int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, -1, NULL, 0);
    if (!count) { fputs("Invalid UTF-8 argument\n", stderr); exit(127); }
    wchar_t *result = allocate((size_t)count * sizeof(wchar_t));
    MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, -1, result, count);
    return result;
}

static char *utf8(const wchar_t *text) {
    int count = WideCharToMultiByte(CP_UTF8, 0, text, -1, NULL, 0, NULL, NULL);
    if (!count) { fputs("Cannot decode command line\n", stderr); exit(127); }
    char *result = allocate((size_t)count);
    WideCharToMultiByte(CP_UTF8, 0, text, -1, result, count, NULL, NULL);
    return result;
}

static BOOL WINAPI interrupt_handler(DWORD event) {
    return event == CTRL_C_EVENT || event == CTRL_BREAK_EVENT;
}

static int execute(char **arguments) {
    size_t size = 1;
    for (size_t index = 0; arguments[index]; ++index) size += strlen(arguments[index]) * 2 + 4;
    char *command = allocate(size);
    char *output = command;
    for (size_t index = 0; arguments[index]; ++index) {
        if (index) *output++ = ' ';
        *output++ = '"';
        const char *input = arguments[index];
        while (*input) {
            size_t slashes = 0;
            while (*input == '\\') { ++slashes; ++input; }
            size_t copies = (*input == '"' || !*input) ? slashes * 2 : slashes;
            while (copies--) *output++ = '\\';
            if (*input == '"') *output++ = '\\';
            if (*input) *output++ = *input++;
        }
        *output++ = '"';
    }
    *output = 0;
    wchar_t *line = wide(command);
    wchar_t *program = wide(arguments[0]);
    STARTUPINFOW startup;
    PROCESS_INFORMATION process;
    memset(&startup, 0, sizeof(startup));
    memset(&process, 0, sizeof(process));
    startup.cb = sizeof(startup);
    if (!CreateProcessW(program, line, NULL, NULL, TRUE, 0, NULL, NULL, &startup, &process)) {
        fprintf(stderr, "Cannot start Julia (Windows error %lu)\n", GetLastError());
        return 127;
    }
    SetConsoleCtrlHandler(interrupt_handler, TRUE);
    WaitForSingleObject(process.hProcess, INFINITE);
    DWORD status = 127;
    GetExitCodeProcess(process.hProcess, &status);
    CloseHandle(process.hThread);
    CloseHandle(process.hProcess);
    free(program); free(line); free(command);
    return (int)status;
}
#else
static int execute(char **arguments) {
    execv(arguments[0], arguments);
    perror("Cannot start Julia");
    return 127;
}
#endif

static int show_help(void) {
    int colored = 0;
    const char *no_color = getenv("NO_COLOR");
    const char *term = getenv("TERM");
    int allow_color = (!no_color || !*no_color) && (!term || strcmp(term, "dumb") != 0);
#ifdef _WIN32
    DWORD mode = 0;
    HANDLE console = GetStdHandle(STD_OUTPUT_HANDLE);
    if (allow_color && *color_path && GetConsoleMode(console, &mode))
        colored = SetConsoleMode(console, mode | 0x0004);
    wchar_t *path = wide(colored ? color_path : help_path);
    FILE *file = _wfopen(path, L"rb");
    free(path);
    _setmode(_fileno(stdout), _O_BINARY);
#else
    colored = allow_color && *color_path && isatty(STDOUT_FILENO);
    FILE *file = fopen(colored ? color_path : help_path, "rb");
#endif
    if (!file) {
#ifdef _WIN32
        if (colored) SetConsoleMode(console, mode);
#endif
        perror("Cannot read static help"); return 127;
    }
    char buffer[8192];
    size_t count;
    int status = 0;
    while ((count = fread(buffer, 1, sizeof(buffer), file)) != 0) {
        if (fwrite(buffer, 1, count, stdout) != count) { status = 127; break; }
    }
    if (ferror(file) || fflush(stdout) != 0) status = 127;
    fclose(file);
#ifdef _WIN32
    if (colored) SetConsoleMode(console, mode);
#endif
    return status;
}

int main(int argc, char **argv) {
#ifdef _WIN32
    wchar_t **wide_args = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (!wide_args) return 127;
    argv = allocate(((size_t)argc + 1) * sizeof(char *));
    for (int index = 0; index < argc; ++index) argv[index] = utf8(wide_args[index]);
    LocalFree(wide_args);
#endif
    int help_requested = @@AUTOHELP@@ && argc == 1;
    int help_state = 0;
    if (*help_path) {
        for (int index = 1; index < argc; ++index) {
            const char *token = argv[index];
            if (!strcmp(token, "--")) break;
            if (!strcmp(token, "-V") || !strcmp(token, "--version")) { help_requested = 0; break; }
            if (!strcmp(token, "-h") || !strcmp(token, "--help")) {
                help_requested = 1; continue;
            }
            int matched = 0;
            int fallback = 0;
            for (size_t rule_index = 0; help_rules[rule_index].flag; ++rule_index) {
                const HelpRule *rule = &help_rules[rule_index];
                if (rule->state != help_state) continue;
                size_t length = strlen(rule->flag);
                int exact = !strcmp(token, rule->flag);
                int attached = rule->arity && !strncmp(rule->flag, "--", 2) &&
                    !strncmp(token, rule->flag, length) && token[length] == '=';
                if (!exact && !attached) continue;
                matched = 1;
                if (rule->target != help_state) {
                    if (help_requested) fallback = 1;
                    help_state = rule->target;
                } else if (rule->arity && exact) ++index;
                break;
            }
            if (fallback || (@@STRICTROOT@@ && help_state == 0 && !matched)) { help_requested = 0; break; }
        }
        if (help_requested) {
            help_path = help_pages[help_state].plain;
            color_path = help_pages[help_state].color;
            return show_help();
        }
    }
    const size_t launch_count = @@COUNT@@;
    Launch *launch = allocate((launch_count + 1) * sizeof(Launch));
    memcpy(launch, defaults, (launch_count + 1) * sizeof(Launch));
    char **rest = allocate(((size_t)argc + 1) * sizeof(char *));
    size_t rest_count = 0;
    int stopped = 0;
    for (int index = 1; index < argc; ++index) {
        const char *token = argv[index];
        if (stopped || !strcmp(token, "--")) {
            stopped = 1; rest[rest_count++] = argv[index]; continue;
        }
        const Option *matched = NULL;
        const char *attached = NULL;
        for (size_t option_index = 0; options[option_index].flag; ++option_index) {
            const Option *option = &options[option_index];
            if (!strcmp(token, option->flag)) { matched = option; break; }
            size_t length = strlen(option->flag);
            if (option->arity && !strncmp(option->flag, "--", 2) &&
                !strncmp(token, option->flag, length) && token[length] == '=') {
                matched = option; attached = token + length + 1; break;
            }
        }
        if (!matched) { rest[rest_count++] = argv[index]; continue; }
        if (matched->index == -2) { stopped = 1; rest[rest_count++] = argv[index]; continue; }
        const char *value = attached;
        if (matched->index < 0) rest[rest_count++] = argv[index];
        if (matched->arity && !attached) {
            if (index + 1 == argc) { fprintf(stderr, "Missing value for %s\n", token); return 2; }
            value = argv[++index];
            if (matched->index < 0) rest[rest_count++] = argv[index];
        }
        if (matched->index >= 0) {
            Launch *option = &launch[matched->index];
            option->value = option->opt ? value : option->target;
        }
    }
    char **output = allocate(((size_t)argc + launch_count * 2 + 4) * sizeof(char *));
    size_t count = 0;
    output[count++] = (char *)@@JULIA@@;
    output[count++] = (char *)@@PROJECT@@;
    for (size_t index = 0; index < launch_count; ++index) {
        if (!launch[index].value) continue;
        output[count++] = (char *)launch[index].target;
        if (launch[index].opt) output[count++] = (char *)launch[index].value;
    }
    output[count++] = (char *)@@ENTRY@@;
    for (size_t index = 0; index < rest_count; ++index) output[count++] = rest[index];
    output[count] = NULL;
    return execute(output);
}
