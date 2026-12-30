// Compile in a separate host test binary so we can inspect the file format.
#import "Trace.m"
#include <assert.h>
int main(void) {
    @autoreleasepool {
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        assert(!YGReadReport(path));
        assert(YGStartTrace(path));
        assert([YGReadReport(path) isEqualToString:@"YG10-D1  P1\nSTOP"]);
        YGMarkStage(4);
        assert([YGReadReport(path) isEqualToString:@"YG10-D1  P4\nSTOP"]);
        YGMarkStage(5);
        assert(!YGReadReport(path));
        YGMarkStage(6);
        assert(!YGReadReport(path));
        images[1].start = 0x5000000;
        images[1].end = 0x6000000;
        assert(frame(0) == 0 && frame(0x6000000) == 0);
        record((Entry){fault, SIGTRAP, {frame(0x5001234)}});
        assert([YGReadReport(path) isEqualToString:@"YG10-D1  P6\nS5 U+1234"]);
        previousHandler = NULL;
        captureException([NSException exceptionWithName:NSInternalInconsistencyException
                                           reason:@"private-example keychain" userInfo:nil]);
        assert([YGReadReport(path) hasSuffix:@"\nE3"]);
        assert(![YGReadReport(path) containsString:@"private-example"]);
        [NSFileManager.defaultManager removeItemAtPath:path error:NULL];
        puts("Startup state, crash offsets, clean launch and privacy checks passed");
    }
}
