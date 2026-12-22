#define _GNU_SOURCE
#include <errno.h>
#include <unistd.h>

int faccessat(int fd, const char *path, int mode, int flags)
{
    (void)fd;
    (void)path;
    (void)mode;
    (void)flags;
    errno = EINVAL;
    return -1;
}
