#import <Foundation/Foundation.h>
#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <sys/wait.h>
#include <unistd.h>
#import "../BaseBin/libjailbreak/src/guaos_apt.h"

int main(void)
{
    @autoreleasepool {
        NSString *input =
            @"Package: essential\nStatus: install ok installed\nVersion: 1\n"
             "Depends: apt, com.zhi2028.zhios (>= 2.0) |\n com.zhifukkk.zhios, coreutils\n"
             "Description: preserve com.zhi2028.zhios here\n\n"
             "Package: com.guapioss.guaos\nStatus: install ok installed\nVersion: 2.5.1\n"
             "Provides: unrelated\n\n";
        BOOL changed = NO;
        NSString *fixed = guaos_repair_status_text(input, &changed);
        assert(changed);
        assert([fixed containsString:@"Depends: apt, com.guapioss.guaos (>= 2.0) | com.guapioss.guaos, coreutils"]);
        assert([fixed containsString:@"Description: preserve com.zhi2028.zhios here"]);
        assert([fixed containsString:@"Provides: unrelated, org.coolstar.sileo (= 2.5.1), guaos-sileo (= 2.5.1)"]);
        assert([guaos_repair_status_text(fixed, &changed) isEqualToString:fixed] && !changed);
        NSString *removed = [input stringByReplacingOccurrencesOfString:@"Status: install ok installed\nVersion: 2.5.1"
            withString:@"Status: deinstall ok config-files\nVersion: 2.5.1"];
        assert([guaos_repair_status_text(removed, &changed) isEqualToString:removed] && !changed);

        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        NSString *dpkg = [root stringByAppendingPathComponent:@"var/lib/dpkg"];
        NSString *status = [dpkg stringByAppendingPathComponent:@"status"];
        assert([[NSFileManager defaultManager] createDirectoryAtPath:[dpkg stringByAppendingPathComponent:@"updates"]
            withIntermediateDirectories:YES attributes:nil error:NULL]);
        assert([input writeToFile:status atomically:YES encoding:NSUTF8StringEncoding error:NULL]);

        int ready[2], done[2];
        assert(!pipe(ready) && !pipe(done));
        const char *lockPath = [[dpkg stringByAppendingPathComponent:@"lock"] fileSystemRepresentation];
        pid_t child = fork();
        assert(child >= 0);
        if (child == 0) {
            int fd = open(lockPath, O_RDWR | O_CREAT, 0640);
            struct flock lock = {.l_type = F_WRLCK, .l_whence = SEEK_SET};
            int ok = fd >= 0 && fcntl(fd, F_SETLK, &lock) == 0;
            write(ready[1], &ok, sizeof(ok));
            read(done[0], &ok, sizeof(ok));
            _exit(0);
        }
        int ok = 0;
        assert(read(ready[0], &ok, sizeof(ok)) == sizeof(ok) && ok);
        assert(guaos_repair_apt(root.fileSystemRepresentation) == EBUSY);
        write(done[1], &ok, sizeof(ok));
        assert(waitpid(child, NULL, 0) == child);
        for (unsigned i = 0; i < 2; i++) { close(ready[i]); close(done[i]); }

        NSString *journal = [dpkg stringByAppendingPathComponent:@"updates/0001"];
        assert([@"pending" writeToFile:journal atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        assert(guaos_repair_apt(root.fileSystemRepresentation) == EBUSY);
        assert([[NSFileManager defaultManager] removeItemAtPath:journal error:NULL]);
        assert(guaos_repair_apt(root.fileSystemRepresentation) == 0);
        assert([[NSString stringWithContentsOfFile:status encoding:NSUTF8StringEncoding error:NULL] isEqualToString:fixed]);
        assert([[NSString stringWithContentsOfFile:[status stringByAppendingString:@".guaos.bak"]
            encoding:NSUTF8StringEncoding error:NULL] isEqualToString:input]);
        assert(guaos_repair_apt(root.fileSystemRepresentation) == 0);
        assert([[NSFileManager defaultManager] removeItemAtPath:root error:NULL]);
        puts("PASS: dependency parsing, installed-state guard, idempotence, dpkg locks, pending journal, backup");
    }
    return 0;
}
