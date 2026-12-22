/* WP6.5: the main program of EV Override.app. It starts the engine beside it (Contents/MacOS/Kestrel) with the
 * game's paths, as AppRun does in the Linux AppImage. Compiled, not a shell script: a script's code signature lives
 * in extended attributes, which unzipping can lose.
 *
 * Pilots, preferences, plug-ins, logs and screenshots go in ~/Library/Application Support/EVOverride, or in
 * EVO_DATA_HOME when it is set. The game data is in the app (Contents/Resources), or, for an app packed with
 * --engine-only, in the "Game Data" folder there. */
#include <errno.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static void fail(const char *what, const char *path)
{
    fprintf(stderr, "EV Override: %s: %s (%s)\n", what, path, strerror(errno));
    exit(1);
}

static void join(char *out, const char *folder, const char *name)
{
    if (snprintf(out, PATH_MAX, "%s/%s", folder, name) >= PATH_MAX) {
        errno = ENAMETOOLONG;
        fail("path too long", folder);
    }
}

/* mkdir -p */
static void make_folder(const char *path)
{
    char part[PATH_MAX];
    if (snprintf(part, sizeof part, "%s", path) >= (int)sizeof part) {
        errno = ENAMETOOLONG;
        fail("path too long", path);
    }
    for (char *p = part + 1; ; ++p) {
        if (*p != '/' && *p != '\0') continue;
        char end = *p;
        *p = '\0';
        if (mkdir(part, 0755) != 0 && errno != EEXIST) fail("could not make the folder", part);
        *p = end;
        if (end == '\0') break;
    }
}

int main(int argc, char **argv)
{
    char raw[PATH_MAX], self[PATH_MAX], contents[PATH_MAX], resources[PATH_MAX], engine[PATH_MAX], fonts[PATH_MAX];
    char home[PATH_MAX], folder[PATH_MAX], mods[PATH_MAX], data[PATH_MAX], core[PATH_MAX], scenarios[PATH_MAX];

    uint32_t size = sizeof raw;
    if (_NSGetExecutablePath(raw, &size) != 0 || !realpath(raw, self)) fail("could not find the app", argv[0]);
    /* <app>/Contents/MacOS/<this program> */
    snprintf(contents, sizeof contents, "%s", self);
    for (int up = 0; up < 2; ++up) {
        char *slash = strrchr(contents, '/');
        if (!slash) fail("not inside an app", self);
        *slash = '\0';
    }
    join(resources, contents, "Resources");
    join(fonts, resources, "Fonts");
    join(engine, contents, "MacOS/Kestrel");

    const char *chosen = getenv("EVO_DATA_HOME");
    if (chosen && *chosen) {
        if (snprintf(home, sizeof home, "%s", chosen) >= (int)sizeof home) fail("path too long", chosen);
    } else {
        const char *user = getenv("HOME");
        if (!user || !*user) {
            struct passwd *entry = getpwuid(getuid());
            user = entry ? entry->pw_dir : NULL;
        }
        if (!user) fail("no home folder", "HOME");
        join(home, user, "Library/Application Support/EVOverride");
    }
    join(folder, home, "Saves");
    make_folder(folder);
    join(mods, home, "Mods");
    make_folder(mods);
    if (chdir(home) != 0) fail("could not open the folder", home);
    /* The game may have been given a relative EVO_DATA_HOME: it gets the absolute one. */
    if (!getcwd(home, sizeof home)) fail("could not read the folder", home);
    join(mods, home, "Mods");
    if (setenv("EVO_DATA_HOME", home, 1) != 0) fail("could not set EVO_DATA_HOME", home);

    snprintf(data, sizeof data, "%s", resources);
    join(core, data, "override-core.rsrc");
    if (access(core, R_OK) != 0) {
        join(data, home, "Game Data");
        make_folder(data);
        join(core, data, "override-core.rsrc");
    }
    if (access(core, R_OK) != 0) {
        fprintf(stderr, "EV Override: no game data. Put override-core.rsrc and Scenarios in %s\n", data);
        if (getenv("EVO_NO_DIALOG")) return 3;
        execl("/usr/bin/osascript", "osascript",
            "-e", "on run argv",
            "-e", "display dialog \"The game data isn't installed yet. Put override-core.rsrc and the Scenarios folder "
                  "in the Game Data folder, then open EV Override again.\" with title \"EV Override\" "
                  "buttons {\"Quit\", \"Open Folder\"} default button 2",
            "-e", "if button returned of result is \"Open Folder\" then do shell script "
                  "\"open \" & quoted form of item 1 of argv",
            "-e", "end run", data, (char *)NULL);
        return 3;
    }
    join(scenarios, data, "Scenarios");

    char **args = calloc((size_t)argc + 10, sizeof *args);
    if (!args) fail("out of memory", engine);
    int n = 0;
    args[n++] = engine;
    args[n++] = "--game";
    args[n++] = core;
    args[n++] = "--scenarios";
    args[n++] = scenarios;
    args[n++] = "--mods";
    args[n++] = mods;
    args[n++] = "--fonts";
    args[n++] = fonts;
    for (int i = 1; i < argc; ++i) {
        if (strncmp(argv[i], "-psn_", 5) != 0) args[n++] = argv[i]; /* Finder's process number, on old systems */
    }
    args[n] = NULL;
    execv(engine, args);
    fail("could not start the engine", engine);
    return 1;
}
