#import <Foundation/Foundation.h>

// These functions are only linked into the standalone diagnostic launcher.
NSString *YGReadReport(NSString *path);
BOOL YGStartTrace(NSString *path);
void YGMarkStage(unsigned number);
