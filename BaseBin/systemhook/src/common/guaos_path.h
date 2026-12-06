#ifndef GUAOS_PATH_H
#define GUAOS_PATH_H

#include <stdbool.h>
#include <stddef.h>
#include <string.h>

// Lexical normalization only: do not follow symlinks through intercepted APIs.
static inline bool guaos_normalize_path(const char *path, char *out, size_t capacity)
{
    if (!path || path[0] != '/' || capacity < 2) return false;
    size_t used = 1;
    out[0] = '/';
    while (*path) {
        while (*path == '/') path++;
        const char *start = path;
        while (*path && *path != '/') path++;
        size_t count = (size_t)(path - start);
        if (!count || (count == 1 && start[0] == '.')) continue;
        if (count == 2 && start[0] == '.' && start[1] == '.') {
            while (used > 1 && out[used - 1] != '/') used--;
            if (used > 1) used--;
            continue;
        }
        if (used + (used > 1 ? 1 : 0) + count >= capacity) return false;
        if (used > 1) out[used++] = '/';
        memcpy(out + used, start, count);
        used += count;
    }
    out[used] = '\0';
    return true;
}

#endif
