/* Reports which namespaces and seccomp filtering the running kernel allows the
 * caller to create, one "name=result" pair per feature on a single line.
 * Usage: kindle-ns-probe [UID GID]  (drops to UID/GID before testing) */
#define _GNU_SOURCE
#include <errno.h>
#include <grp.h>
#include <linux/filter.h>
#include <linux/seccomp.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <unistd.h>

/* Short names keep each "name=result" pair a single word. */
static const char *error_name(int error)
{
    static char other[16];
    switch (error) {
    case 0: return "ok";
    case EPERM: return "EPERM";
    case EINVAL: return "EINVAL";
    case ENOSPC: return "ENOSPC";
    case EUSERS: return "EUSERS";
    case ENOMEM: return "ENOMEM";
    case EACCES: return "EACCES";
    case ENOSYS: return "ENOSYS";
    case EFAULT: return "EFAULT";
    case EIO: return "EIO";
    default:
        snprintf(other, sizeof other, "errno%d", error);
        return other;
    }
}

static int try_seccomp(void)
{
    struct sock_filter allow = BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW);
    struct sock_fprog program = { 1, &allow };
    if (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0)
        return -1;
    return prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &program, 0, 0);
}

/* Runs each attempt in a child so one namespace never affects the next. */
static void probe(const char *name, int flag)
{
    int pipefd[2], error = 0;
    if (pipe(pipefd) != 0) {
        printf(" %s=pipe-%s", name, error_name(errno));
        return;
    }
    pid_t child = fork();
    if (child == 0) {
        close(pipefd[0]);
        int result = flag ? unshare(flag) : try_seccomp();
        error = result == 0 ? 0 : errno;
        if (write(pipefd[1], &error, sizeof error) != sizeof error)
            _exit(2);
        _exit(0);
    }
    close(pipefd[1]);
    if (child < 0 || read(pipefd[0], &error, sizeof error) != sizeof error)
        error = child < 0 ? errno : EIO;
    close(pipefd[0]);
    if (child > 0)
        waitpid(child, NULL, 0);
    printf(" %s=%s", name, error_name(error));
}

int main(int argc, char **argv)
{
    if (argc == 3) {
        gid_t gid = (gid_t)strtoul(argv[2], NULL, 10);
        if (setgroups(0, NULL) != 0 || setgid(gid) != 0 || setuid((uid_t)strtoul(argv[1], NULL, 10)) != 0) {
            printf("uid-drop=%s\n", error_name(errno));
            return 1;
        }
    } else if (argc != 1) {
        fprintf(stderr, "usage: %s [UID GID]\n", argv[0]);
        return 2;
    }
    printf("uid=%u", (unsigned)getuid());
    probe("user", CLONE_NEWUSER);
    probe("mount", CLONE_NEWNS);
    probe("pid", CLONE_NEWPID);
    probe("net", CLONE_NEWNET);
    probe("ipc", CLONE_NEWIPC);
    probe("uts", CLONE_NEWUTS);
    probe("seccomp", 0);
    printf("\n");
    return 0;
}
