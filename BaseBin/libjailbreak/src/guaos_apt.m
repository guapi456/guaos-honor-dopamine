#import "guaos_apt.h"
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <unistd.h>

static NSString *field_value(NSArray<NSString *> *lines, NSString *field)
{
    NSString *prefix = [field stringByAppendingString:@":"];
    NSMutableString *value = nil;
    for (NSString *line in lines) {
        if ([line hasPrefix:prefix]) {
            value = [[line substringFromIndex:prefix.length] mutableCopy];
        } else if (value && ([line hasPrefix:@" "] || [line hasPrefix:@"\t"])) {
            [value appendFormat:@" %@", [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]];
        } else if (value) {
            break;
        }
    }
    return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
}

static void set_field(NSMutableArray<NSString *> *lines, NSString *field, NSString *value)
{
    NSString *prefix = [field stringByAppendingString:@":"];
    for (NSUInteger i = 0; i < lines.count; i++) {
        if (![lines[i] hasPrefix:prefix]) continue;
        lines[i] = [NSString stringWithFormat:@"%@ %@", prefix, value];
        while (i + 1 < lines.count && ([lines[i + 1] hasPrefix:@" "] || [lines[i + 1] hasPrefix:@"\t"])) {
            [lines removeObjectAtIndex:i + 1];
        }
        return;
    }
    [lines addObject:[NSString stringWithFormat:@"%@ %@", prefix, value]];
}

NSString *guaos_repair_status_text(NSString *text, BOOL *changed)
{
    if (changed) *changed = NO;
    NSMutableArray<NSMutableArray<NSString *> *> *records = [NSMutableArray array];
    NSString *storeVersion = nil;
    for (NSString *record in [text componentsSeparatedByString:@"\n\n"]) {
        NSMutableArray *lines = [[record componentsSeparatedByString:@"\n"] mutableCopy];
        [records addObject:lines];
        if ([field_value(lines, @"Package") isEqualToString:@"com.guapioss.guaos"] &&
            [field_value(lines, @"Status") isEqualToString:@"install ok installed"]) {
            storeVersion = field_value(lines, @"Version");
        }
    }
    if (storeVersion.length == 0) return text;
    BOOL edited = NO;
    for (NSMutableArray<NSString *> *lines in records) {
        NSString *package = field_value(lines, @"Package");
        if ([package isEqualToString:@"com.guapioss.guaos"]) {
            NSString *value = field_value(lines, @"Provides") ?: @"";
            NSMutableArray *provides = [NSMutableArray array];
            NSMutableSet *names = [NSMutableSet set];
            for (NSString *entry in [value componentsSeparatedByString:@","]) {
                NSString *trimmed = [entry stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
                if (!trimmed.length) continue;
                [provides addObject:trimmed];
                [names addObject:[[trimmed componentsSeparatedByCharactersInSet:
                    [NSCharacterSet characterSetWithCharactersInString:@" (\t"]] firstObject]];
            }
            for (NSString *alias in @[@"org.coolstar.sileo", @"guaos-sileo"]) {
                if ([names containsObject:alias]) continue;
                [provides addObject:[NSString stringWithFormat:@"%@ (= %@)", alias, storeVersion]];
                edited = YES;
            }
            if (edited) set_field(lines, @"Provides", [provides componentsJoinedByString:@", "]);
        } else if ([package isEqualToString:@"essential"]) {
            NSString *depends = field_value(lines, @"Depends");
            if (!depends.length) continue;
            NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:
                @"(^|[,|]\\s*)(com\\.zhi2028\\.zhios|com\\.zhifukkk\\.zhios|guaos-sileo)(?=[:\\s(,|]|$)" options:0 error:NULL];
            NSString *updated = [expression stringByReplacingMatchesInString:depends options:0
                range:NSMakeRange(0, depends.length) withTemplate:@"$1com.guapioss.guaos"];
            if (![updated isEqualToString:depends]) {
                set_field(lines, @"Depends", updated);
                edited = YES;
            }
        }
    }
    if (!edited) return text;
    NSMutableArray *serialized = [NSMutableArray array];
    for (NSArray *lines in records) [serialized addObject:[lines componentsJoinedByString:@"\n"]];
    if (changed) *changed = YES;
    return [serialized componentsJoinedByString:@"\n\n"];
}

static int acquire_lock(NSString *path)
{
    int fd = open(path.fileSystemRepresentation, O_RDWR | O_CREAT | O_CLOEXEC, 0640);
    if (fd < 0) return -1;
    struct flock lock = {.l_type = F_WRLCK, .l_whence = SEEK_SET, .l_start = 0, .l_len = 0};
    if (fcntl(fd, F_SETLK, &lock) == 0) return fd;
    int error = errno;
    close(fd);
    errno = (error == EACCES || error == EAGAIN) ? EBUSY : error;
    return -1;
}

static int write_all(int fd, NSData *data)
{
    const char *bytes = data.bytes;
    size_t left = data.length;
    while (left) {
        ssize_t count = write(fd, bytes, left);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) return count < 0 ? errno : EIO;
        bytes += count;
        left -= (size_t)count;
    }
    return fsync(fd) == 0 ? 0 : errno;
}

int guaos_repair_apt(const char *root)
{
    @autoreleasepool {
        if (!root || !*root || root[0] != '/') return EINVAL;
        NSString *directory = [[NSString stringWithUTF8String:root] stringByAppendingPathComponent:@"var/lib/dpkg"];
        int frontend = acquire_lock([directory stringByAppendingPathComponent:@"lock-frontend"]);
        if (frontend < 0) return errno;
        int database = acquire_lock([directory stringByAppendingPathComponent:@"lock"]);
        if (database < 0) {
            int error = errno;
            close(frontend);
            return error;
        }
        int result = 0;
        NSString *statusPath = [directory stringByAppendingPathComponent:@"status"];
        NSString *backupPath = [statusPath stringByAppendingString:@".guaos.bak"];
        char *temporary = NULL;
        int tempFD = -1;
        do {
            // A numbered update journal means dpkg has work to replay. Do not
            // replace its database until dpkg has reconciled that journal.
            NSArray *updates = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:
                [directory stringByAppendingPathComponent:@"updates"] error:NULL];
            for (NSString *entry in updates) {
                if (entry.length && [entry rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound) {
                    result = EBUSY;
                    break;
                }
            }
            if (result) break;
            struct stat metadata;
            if (stat(statusPath.fileSystemRepresentation, &metadata) != 0) { result = errno; break; }
            NSData *original = [NSData dataWithContentsOfFile:statusPath];
            NSString *text = [[NSString alloc] initWithData:original encoding:NSUTF8StringEncoding];
            if (!text) { result = EILSEQ; break; }
            BOOL changed = NO;
            NSString *repaired = guaos_repair_status_text(text, &changed);
            if (!changed) break;
            int backup = open(backupPath.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
            if (backup >= 0) {
                result = write_all(backup, original);
                close(backup);
                if (result) { unlink(backupPath.fileSystemRepresentation); break; }
            } else if (errno != EEXIST) { result = errno; break; }
            temporary = strdup([[statusPath stringByAppendingString:@".guaos.XXXXXX"] fileSystemRepresentation]);
            if (!temporary) { result = ENOMEM; break; }
            tempFD = mkstemp(temporary);
            if (tempFD < 0) { result = errno; break; }
            if (fchown(tempFD, metadata.st_uid, metadata.st_gid) != 0 ||
                fchmod(tempFD, metadata.st_mode & 0777) != 0) { result = errno; break; }
            result = write_all(tempFD, [repaired dataUsingEncoding:NSUTF8StringEncoding]);
            if (result) break;
            if (rename(temporary, statusPath.fileSystemRepresentation) != 0) { result = errno; break; }
            int dirFD = open(directory.fileSystemRepresentation, O_RDONLY | O_CLOEXEC);
            if (dirFD >= 0) { fsync(dirFD); close(dirFD); }
            NSString *cache = [[NSString stringWithUTF8String:root] stringByAppendingPathComponent:@"var/cache/apt"];
            for (NSString *name in @[@"pkgcache.bin", @"srcpkgcache.bin"]) {
                NSString *path = [cache stringByAppendingPathComponent:name];
                if (unlink(path.fileSystemRepresentation) != 0 && errno != ENOENT) {
                    NSLog(@"[GuaOS][apt] failed to invalidate %@: %s", path, strerror(errno));
                }
            }
        } while (0);
        if (tempFD >= 0) close(tempFD);
        if (temporary) { unlink(temporary); free(temporary); }
        close(database);
        close(frontend);
        return result;
    }
}
