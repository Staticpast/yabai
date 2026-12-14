#ifndef USER_FILE_H
#define USER_FILE_H

//
// NOTE: The files of the user in ~/.config/yabai, for example the config file and the settings file.
//

//
// NOTE: The path where yabai looks first for a file with this name. A new file goes there.
//

static bool user_file_new_path(const char *xdg_home, const char *home, const char *name, char *buffer, int size)
{
    int length = 0;

    if (xdg_home && *xdg_home) {
        length = snprintf(buffer, size, "%s/yabai/%s", xdg_home, name);
    } else if (home && *home) {
        length = snprintf(buffer, size, "%s/.config/yabai/%s", home, name);
    }

    return length > 0 && length < size;
}

static NSString *user_file_display_path(const char *file)
{
    return [[NSString stringWithUTF8String:file] stringByAbbreviatingWithTildeInPath];
}

static void user_file_create_directory(const char *file)
{
    NSString *directory = [[NSString stringWithUTF8String:file] stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
}

//
// NOTE: Replaces the file with a rename, so that the file is never incomplete. The file can be a link
// into a repository. Change the target and keep the link. A new file gets its directory.
//

static bool user_file_write(const char *file, const char *text)
{
    char path[PATH_MAX];
    char temp_path[PATH_MAX + 16];
    struct stat info;
    mode_t mode = 0644;

    if (realpath(file, path)) {
        if (stat(path, &info) == -1) return false;
        mode = info.st_mode & 07777;
    } else if (errno == ENOENT && lstat(file, &info) == -1) {
        if (snprintf(path, sizeof(path), "%s", file) >= (int) sizeof(path)) return false;
        user_file_create_directory(path);
    } else {
        // NOTE: For example a link without a target. A rename would replace the link.
        return false;
    }

    snprintf(temp_path, sizeof(temp_path), "%s.XXXXXX", path);

    int handle = mkstemp(temp_path);
    if (handle == -1) return false;

    size_t size = strlen(text);
    bool success = write(handle, text, size) == (ssize_t) size && fchmod(handle, mode) == 0 && fsync(handle) == 0;
    if (close(handle) == -1) success = false;
    if (success) success = rename(temp_path, path) == 0;
    if (!success) unlink(temp_path);
    return success;
}

#endif
