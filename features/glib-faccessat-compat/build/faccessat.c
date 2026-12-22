#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

int faccessat(int fd, const char *path, int mode, int flags)
{
    int (*original)(int, const char *, int, int) = dlsym(RTLD_NEXT, "faccessat");
    if (!original) {
        errno = ENOSYS;
        return -1;
    }

    int result = original(fd, path, mode, flags);
    if (result != -1 || errno != EINVAL || fd != AT_FDCWD || mode != F_OK ||
        flags != (AT_EACCESS | AT_SYMLINK_NOFOLLOW) || path[0] != '/' ||
        getuid() != geteuid() || getgid() != getegid())
        return result;

    // musl without faccessat2 rejects no-follow flags. Use stat only for
    // GLib's existence query, retaining dangling symlinks and lookup failures.
    struct stat info;
    return fstatat(fd, path, &info, AT_SYMLINK_NOFOLLOW);
}
