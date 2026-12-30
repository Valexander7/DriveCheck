#pragma once
#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/resource.h>
#include <sys/xattr.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>

// Only in the single-threaded worker. No changes to the user's settings.
static inline int dc_guard_active(void) {
    int p = getiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_PROCESS);
    int t = getiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD);
    return p == IOPOL_MATERIALIZE_DATALESS_FILES_OFF && t == IOPOL_MATERIALIZE_DATALESS_FILES_OFF;
}

static inline int dc_guard(void) {
    int kind = IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES;
    int off = IOPOL_MATERIALIZE_DATALESS_FILES_OFF;
    return setiopolicy_np(kind, IOPOL_SCOPE_PROCESS, off) == 0 &&
           setiopolicy_np(kind, IOPOL_SCOPE_THREAD, off) == 0 && dc_guard_active();
}

static inline int dc_kind(const struct stat *s) {
    if (S_ISREG(s->st_mode)) return 1;
    if (S_ISDIR(s->st_mode)) return 2;
    if (S_ISLNK(s->st_mode)) return 3;
    return 0;
}

static inline int dc_root(void) {
    if (!dc_guard_active()) return -1;
    return open("/", O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY | O_NONBLOCK | O_RDONLY);
}

static inline int dc_stat(int parent, const char *name, struct stat *s) {
    return fstatat(parent, name, s, AT_SYMLINK_NOFOLLOW);
}

// Called only for a single component observed in the pinned parent. Repeat the
// metadata checks after opening to reject rename, symlink and mount races.
static inline int dc_child(int parent, const char *name, const struct stat *before) {
    if (!dc_guard_active() || !S_ISDIR(before->st_mode) || before->st_flags & SF_DATALESS ||
        !name[0] || strchr(name, '/') || !strcmp(name, ".") || !strcmp(name, "..")) return -1;
    int fd = openat(parent, name, O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY | O_NONBLOCK | O_RDONLY);
    if (fd == -1) return -1;
    struct stat now;
    if (fstat(fd, &now) != 0 || !S_ISDIR(now.st_mode) || now.st_flags & SF_DATALESS ||
        now.st_dev != before->st_dev || now.st_ino != before->st_ino) {
        close(fd);
        return -1;
    }
    return fd;
}

static inline int dc_next(DIR *dir, char *buffer, size_t size) {
    errno = 0;
    struct dirent *e = readdir(dir);
    if (!e) return errno ? -1 : 0;
    if (e->d_namlen + 1U > size) return -2;
    memcpy(buffer, e->d_name, e->d_namlen);
    buffer[e->d_namlen] = 0;
    return 1;
}

// Optional, named *metadata* read on a single selected item. Never enumerate or
// read resource forks. The app never treats this local ID as proof of upload.
static inline ssize_t dc_drive_id(const char *path, char *buffer, size_t size) {
    if (!dc_guard_active()) return -1;
    return getxattr(path, "com.google.drivefs.item-id#S", buffer, size, 0, XATTR_NOFOLLOW_ANY);
}
