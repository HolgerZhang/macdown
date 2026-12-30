#import "MPDocument.h"

@interface MPDocument (MPExport)
- (void)exportPDFToURL:(NSURL *)url replaceExisting:(BOOL)replace
            completion:(void (^)(NSError *error))completion;
@end

int MPExportCommand(const char *destination, const char *source);
