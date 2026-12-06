#ifndef GUAOS_APT_H
#define GUAOS_APT_H

// Returns zero on success/no change, EBUSY while dpkg is active, or errno.
int guaos_repair_apt(const char *root);

#ifdef __OBJC__
#import <Foundation/Foundation.h>
NSString *guaos_repair_status_text(NSString *text, BOOL *changed);
#endif

#endif
