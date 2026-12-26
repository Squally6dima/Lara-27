#import "terminus_bridge.h"

#import <Foundation/Foundation.h>
#import <fcntl.h>
#import <sys/sysctl.h>
#import <unistd.h>

#import "terminus/krw/krw.h"
#import "terminus/krw/sandbox_token.h"

extern int64_t sandbox_extension_consume(const char *token);

static NSString *SysctlString(const char *name) {
    char value[128] = {0};
    size_t size = sizeof value - 1;
    if (sysctlbyname(name, value, &size, NULL, 0) != 0) return nil;
    return @(value);
}

static NSURL *StateURL(NSString *name) {
    NSURL *documents = [NSFileManager.defaultManager
        URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask]
        .firstObject;
    return [documents URLByAppendingPathComponent:name];
}

// Tokens are keyed to the boot they were issued in.
static NSString *BootIdentity(void) {
    NSString *session = SysctlString("kern.bootsessionuuid");
    if (session.length) return session;
    struct timeval boot = {0};
    size_t size = sizeof boot;
    if (sysctlbyname("kern.boottime", &boot, &size, NULL, 0) != 0) return nil;
    return [NSString stringWithFormat:@"boot-%ld", (long)boot.tv_sec];
}

// One-line outcome in Documents/terminus_status.txt, readable from Filza
// itself when no console is attached.
static NSString *gLastStatus;

const char *terminus_last_status(void) {
    @synchronized ([NSFileManager class]) {
        return gLastStatus.UTF8String;
    }
}

static void RecordStatus(NSString *status) {
    NSLog(@"[Terminus] %@", status);
    @synchronized ([NSFileManager class]) {
        gLastStatus = [NSString stringWithFormat:@"%@ %@: %@",
            SysctlString("hw.machine") ?: @"?",
            SysctlString("kern.osversion") ?: @"?", status];
    }
    NSString *line = [NSString stringWithFormat:@"%@ %@ %@ %@\n", [NSDate date],
        SysctlString("hw.machine") ?: @"?", SysctlString("kern.osversion") ?: @"?",
        status];
    [line writeToURL:StateURL(@"terminus_status.txt") atomically:YES
            encoding:NSUTF8StringEncoding error:nil];
}

static BOOL CanWriteOutsideContainer(void) {
    int fd = open("/var/mobile/.sbx_check", O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) return NO;
    close(fd);
    unlink("/var/mobile/.sbx_check");
    return YES;
}

static BOOL ConsumeTokens(NSDictionary<NSString *, NSString *> *tokens) {
    BOOL any = NO;
    for (NSString *path in tokens) {
        int64_t handle = sandbox_extension_consume(tokens[path].UTF8String);
        NSLog(@"[Terminus] consume %@ -> handle %lld", path, handle);
        any = any || handle >= 0;
    }
    return any && CanWriteOutsideContainer();
}

bool terminus_os_supported(void) {
    NSString *build = SysctlString("kern.osversion");
    return [build hasPrefix:@"24A"] || [build hasPrefix:@"24B"];
}

bool terminus_consume_cached_tokens(void) {
    NSDictionary *cache =
        [NSDictionary dictionaryWithContentsOfURL:StateURL(@".terminus_tokens")];
    NSString *boot = BootIdentity();
    NSDictionary *tokens = cache[@"tokens"];
    if (!boot.length || ![cache[@"boot"] isEqual:boot] ||
        ![tokens isKindOfClass:NSDictionary.class] || !tokens.count) {
        return false;
    }
    BOOL escaped = ConsumeTokens(tokens);
    if (escaped) RecordStatus(@"OK: cached sandbox tokens consumed");
    else NSLog(@"[Terminus] cached tokens rejected");
    return escaped;
}

// A run that takes the device down never reaches the cleanup below, so the
// counter survives. After two such runs the exploit stays off until the user
// deletes Documents/.terminus_attempts.
static const NSInteger kMaximumUnfinishedAttempts = 2;

int terminus_sandbox_escape(void) {
    @autoreleasepool {
        // "<count> <build stamp>": a new build of the tweak starts from zero,
        // so an update is never locked out by an older build's failures.
        NSURL *attemptsURL = StateURL(@".terminus_attempts");
        NSString *stamp = @(__DATE__ "_" __TIME__);
        stamp = [stamp stringByReplacingOccurrencesOfString:@" " withString:@"_"];
        NSArray<NSString *> *saved = [[[NSString
            stringWithContentsOfURL:attemptsURL encoding:NSUTF8StringEncoding
                              error:nil] stringByTrimmingCharactersInSet:
                NSCharacterSet.whitespaceAndNewlineCharacterSet]
            componentsSeparatedByString:@" "];
        NSInteger attempts = (saved.count == 2 && [saved[1] isEqual:stamp]) ?
            saved[0].integerValue : 0;
        if (attempts >= kMaximumUnfinishedAttempts) {
            RecordStatus([NSString stringWithFormat:
                @"disabled: %ld earlier runs did not finish. Delete "
                @"Documents/.terminus_attempts to try again.", (long)attempts]);
            return -10;
        }
        void (^arm)(BOOL) = ^(BOOL armed) {
            if (armed) {
                [[NSString stringWithFormat:@"%ld %@\n", (long)attempts + 1,
                    stamp] writeToURL:attemptsURL atomically:YES
                             encoding:NSUTF8StringEncoding error:nil];
            } else {
                [NSFileManager.defaultManager removeItemAtURL:attemptsURL
                                                        error:nil];
            }
        };
        arm(YES);

        // Closing the app during the kernelcache download is not a crash:
        // the counter is off for exactly that phase.
        krw_log_block_t logger = ^(NSString *line) {
            NSLog(@"[Terminus] %@", line);
            if ([line containsString:@"KASLR KERNELCACHE downloading"]) {
                arm(NO);
            } else if ([line containsString:@"KASLR KERNELCACHE downloaded"] ||
                       [line containsString:@"KASLR KERNELCACHE download failed"]) {
                arm(YES);
            }
        };
        int status = krw_init(logger);
        if (status == KRWStatusSlideStaged) status = krw_init(logger);
        if (status != KRWStatusOK) {
            NSString *build = SysctlString("kern.osversion") ?: @"";
            unichar last = build.length ?
                [build characterAtIndex:build.length - 1] : 0;
            // Beta builds end in a lowercase letter; their ANE driver is laid
            // out differently and has no carrier.
            NSString *hint = (last >= 'a' && last <= 'z') ?
                @"\nThis is a beta build. Only the 27.0-27.2.1 releases are "
                @"supported." : @"";
            RecordStatus([NSString stringWithFormat:
                @"krw_init failed (%d): %@%@", status, krw_last_error(), hint]);
            // A clean refusal (unsupported geometry, no network for the
            // kernelcache, ...) is not a crash.
            [NSFileManager.defaultManager removeItemAtURL:attemptsURL error:nil];
            return -1;
        }

        NSString *failure = nil;
        NSDictionary<NSString *, NSString *> *tokens = krw_sandbox_issue_tokens(
            @[@"/", @"/private/var"], logger, &failure);
        int closed = krw_deinit();
        NSLog(@"[Terminus] krw_deinit=%d", closed);
        [NSFileManager.defaultManager removeItemAtURL:attemptsURL error:nil];
        if (!tokens.count) {
            RecordStatus([NSString stringWithFormat:@"no sandbox tokens: %@",
                failure ?: @"unknown"]);
            return -2;
        }

        NSString *boot = BootIdentity();
        if (boot.length) {
            [@{@"boot": boot, @"tokens": tokens}
                writeToURL:StateURL(@".terminus_tokens") atomically:YES];
        }
        BOOL escaped = ConsumeTokens(tokens);
        RecordStatus(escaped ? @"OK: sandbox tokens consumed" :
            @"tokens issued but the sandbox is still closed");
        return escaped ? 0 : -3;
    }
}
