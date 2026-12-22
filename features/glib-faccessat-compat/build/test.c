#define _GNU_SOURCE
#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>

int main(void)
{
    const int flags = AT_EACCESS | AT_SYMLINK_NOFOLLOW;
    assert(symlink("/tmp/akb-nonexistent", "/tmp/akb-dangling") == 0);
    assert(faccessat(AT_FDCWD, "/etc/passwd", F_OK, flags) == 0);
    assert(faccessat(AT_FDCWD, "/tmp/akb-dangling", F_OK, flags) == 0);
    assert(faccessat(AT_FDCWD, "/tmp/akb-nonexistent", F_OK, flags) == -1 && errno == ENOENT);
    assert(faccessat(AT_FDCWD, "/etc/passwd", R_OK, flags) == -1 && errno == EINVAL);
    assert(faccessat(AT_FDCWD, "/etc/passwd", F_OK, AT_SYMLINK_NOFOLLOW) == -1 && errno == EINVAL);
    assert(unlink("/tmp/akb-dangling") == 0);
}
