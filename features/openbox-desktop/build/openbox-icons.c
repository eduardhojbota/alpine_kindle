#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdlib.h>
#include <string.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>

#define SELF "/usr/local/lib/kindle-openbox-icons.so"

// Only Openbox needs this; keep it out of the apps Openbox starts.
__attribute__((constructor)) static void drop_from_children(void)
{
    const char *preload = getenv("LD_PRELOAD");
    if (!preload || !strstr(preload, SELF))
        return;
    char *copy = strdup(preload), *kept = calloc(strlen(preload) + 1, 1);
    if (!copy || !kept) {
        free(copy);
        free(kept);
        return;
    }
    for (char *save = NULL, *item = strtok_r(copy, ": ", &save); item; item = strtok_r(NULL, ": ", &save)) {
        if (strcmp(item, SELF) == 0)
            continue;
        if (*kept)
            strcat(kept, ":");
        strcat(kept, item);
    }
    if (*kept)
        setenv("LD_PRELOAD", kept, 1);
    else
        unsetenv("LD_PRELOAD");
    free(copy);
    free(kept);
}

XWMHints *XGetWMHints(Display *display, Window window)
{
    static XWMHints *(*original)(Display *, Window);
    if (!original)
        original = (XWMHints *(*)(Display *, Window))dlsym(RTLD_NEXT, "XGetWMHints");
    if (!original)
        return NULL;

    XWMHints *hints = original(display, window);
    if (hints && (hints->flags & IconPixmapHint)) {
        Window root;
        int x, y;
        unsigned int width, height, border, depth;
        // Openbox aborts on icon pixmaps between 2 and 14 bits deep, such as
        // xterm's on the Kindle's 8-bit display. Use its default icon instead.
        if (!XGetGeometry(display, hints->icon_pixmap, &root, &x, &y, &width, &height, &border, &depth) ||
            (depth != 1 && depth < 15))
            hints->flags &= ~(IconPixmapHint | IconMaskHint);
    }
    return hints;
}
