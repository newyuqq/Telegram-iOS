#import "Trace.h"
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import <mach-o/loader.h>
#import <fcntl.h>
#import <signal.h>
#import <sys/ucontext.h>
#import <unistd.h>

// One launch only. Never store raw pointers, stack memory, exception text or user data.
static const char *const modules[] = {
    "Telegram", "TelegramUIFramework", "TelegramCoreFramework", "PostboxFramework",
    "SwiftSignalKitFramework", "MtProtoKitFramework", "WidgetRuntimeFramework",
    "libswiftCore.dylib", "libdispatch.dylib", "UIKitCore", "CoreFoundation",
    "libobjc.A.dylib", "Foundation", "libsystem_kernel.dylib"
};
static const char moduleCodes[] = "AUCPSMWXDKFOBL";
enum { count = sizeof(modules) / sizeof(modules[0]), frameCount = 6 };
static struct { uintptr_t start, end; } images[count];
static int output = -1;

typedef struct {
    uint32_t type;
    uint32_t value;
    uint32_t frames[frameCount];
} Entry;
enum { stage = 1, exception, fault };

static void indexImages(void) {
    for (uint32_t n = 0; n < _dyld_image_count(); n++) {
        const char *path = _dyld_get_image_name(n);
        const char *name = path ? strrchr(path, '/') : NULL;
        if (!name) continue;
        const struct mach_header_64 *header = (const void *)_dyld_get_image_header(n);
        if (!header || header->magic != MH_MAGIC_64) continue;
        for (unsigned i = 0; i < count; i++) {
            if (strcmp(name + 1, modules[i])) continue;
            const struct load_command *cmd = (const void *)(header + 1);
            for (unsigned k = 0; k < header->ncmds; k++) {
                if (cmd->cmd == LC_SEGMENT_64) {
                    const struct segment_command_64 *segment = (const void *)cmd;
                    if (!strcmp(segment->segname, "__TEXT")) {
                        images[i].start = (uintptr_t)header;
                        images[i].end = images[i].start + segment->vmsize;
                        break;
                    }
                }
                cmd = (const void *)((const char *)cmd + cmd->cmdsize);
            }
        }
    }
}

static uint32_t frame(uintptr_t location) {
    for (unsigned i = 0; i < count; ++i) {
        if (location >= images[i].start && location < images[i].end) {
            uintptr_t offset = location - images[i].start;
            if (offset < (1u << 28)) return ((i + 1u) << 28) | (uint32_t)offset;
        }
    }
    return 0;
}

static void record(Entry entry) {
    if (output >= 0) (void)write(output, &entry, sizeof(entry));
}

void YGMarkStage(unsigned number) {
    record((Entry){stage, number, {0}});
}

// SA_RESETHAND restores the OS handler. No Foundation, heap, stack walk or dynamic
// loader calls in the signal context. Let the OS produce its usual crash report.
static void captureSignal(int number, siginfo_t *info, void *opaque) {
    Entry entry = {fault, (unsigned)number, {0}};
#if defined(__arm64__)
    ucontext_t *context = opaque;
    if (context && context->uc_mcontext) {
        entry.frames[0] = frame(arm_thread_state64_get_pc(context->uc_mcontext->__ss));
        entry.frames[1] = frame(arm_thread_state64_get_lr(context->uc_mcontext->__ss));
    }
#endif
    record(entry);
    kill(getpid(), number);
}

static NSUncaughtExceptionHandler *previousHandler;

static void captureException(NSException *error) {
    // Only fixed categories and image-relative offsets make it to disk.
    NSArray *topics = @[@"entitlement", @"app group", @"keychain", @"Siri", @"iCloud",
                        @"permission", @"invalid update", @"unrecognized selector",
                        @"nil", @"index", @"constraint", @"notification", @"scene"];
    Entry entry = {exception, 0, {0}};
    for (unsigned i = 0; i < topics.count; ++i) {
        if ([error.reason localizedCaseInsensitiveContainsString:topics[i]]) {
            entry.value = i + 1;
            break;
        }
    }
    unsigned n = 0;
    for (NSNumber *address in error.callStackReturnAddresses) {
        uint32_t value = frame(address.unsignedLongLongValue);
        if (value && (value >> 28) <= 7) {
            entry.frames[n++] = value;
            if (n == frameCount) break;
        }
    }
    record(entry);
    if (previousHandler) previousHandler(error);
}

BOOL YGStartTrace(NSString *path) {
    output = open(path.fileSystemRepresentation,
                  O_WRONLY | O_CREAT | O_TRUNC | O_APPEND | O_CLOEXEC | O_NOFOLLOW, 0600);
    if (output < 0) return NO;
    YGMarkStage(1);
    indexImages();
    previousHandler = NSGetUncaughtExceptionHandler();
    NSSetUncaughtExceptionHandler(captureException);
    const int signals[] = {SIGABRT, SIGILL, SIGSEGV, SIGBUS, SIGTRAP, SIGFPE};
    struct sigaction action = {0};
    action.sa_sigaction = captureSignal;
    sigemptyset(&action.sa_mask);
    action.sa_flags = SA_SIGINFO | SA_RESETHAND;
    for (unsigned i = 0; i < sizeof(signals)/sizeof(signals[0]); i++) {
        struct sigaction existing = {0};
        if (!sigaction(signals[i], NULL, &existing) && existing.sa_handler == SIG_DFL) {
            sigaction(signals[i], &action, NULL);
        }
    }
    return YES;
}

NSString *YGReadReport(NSString *path) {
    NSData *data = [NSData dataWithContentsOfFile:path];
    const Entry *entries = data.bytes;
    unsigned last = 0;
    NSMutableString *details = [NSMutableString string];
    for (NSUInteger i = 0; i < data.length / sizeof(Entry); ++i) {
        Entry entry = entries[i];
        if (entry.type == stage) {
            last = entry.value;
            continue;
        }
        if (entry.type != fault && entry.type != exception) continue;
        [details appendFormat:@"\n%c%u", entry.type == fault ? 'S' : 'E', entry.value];
        for (unsigned j = 0; j < frameCount; ++j) {
            uint32_t id = entry.frames[j] >> 28;
            if (id > 0 && id <= count) {
                [details appendFormat:@" %c+%x", moduleCodes[id - 1], entry.frames[j] & 0x0fffffff];
            }
        }
    }
    // Stage 5 means a stable foreground window, 6 means the user left the app.
    if (!details.length && (!last || last >= 5)) return nil;
    return [NSString stringWithFormat:@"YG10-D1  P%u%@", last, details.length ? details : @"\nSTOP"];
}
