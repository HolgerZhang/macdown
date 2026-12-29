#import <XCTest/XCTest.h>
#import "NSDocumentController+Document.h"

@interface MPRecentDocumentTests : XCTestCase
@end

@implementation MPRecentDocumentTests

- (void)testOnlyLocalNonTemporaryFilesAreNoted
{
    NSURL *temporary = NSFileManager.defaultManager.temporaryDirectory;
    NSURL *file = [temporary URLByAppendingPathComponent:@"帮助 文件.md"];
    XCTAssertFalse([NSDocumentController mp_shouldNoteRecentDocumentURL:nil]);
    NSURL *remote = [NSURL URLWithString:@"https://example.com/test.md"];
    XCTAssertFalse([NSDocumentController mp_shouldNoteRecentDocumentURL:remote]);
    XCTAssertFalse([NSDocumentController mp_shouldNoteRecentDocumentURL:file]);
    XCTAssertFalse([NSDocumentController mp_shouldNoteRecentDocumentURL:file.URLByResolvingSymlinksInPath]);
    NSURL *normal = [NSURL fileURLWithPath:[NSHomeDirectory()
        stringByAppendingPathComponent:@"最近 打开.md"]];
    XCTAssertTrue([NSDocumentController mp_shouldNoteRecentDocumentURL:normal]);
}

- (void)testFailedCreationDoesNotOverwriteFile
{
    NSURL *url = [NSFileManager.defaultManager.temporaryDirectory
        URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSData *data = [@"existing" dataUsingEncoding:NSUTF8StringEncoding];
    XCTAssertTrue([data writeToURL:url atomically:YES]);
    @try
    {
        NSError *error = nil;
        XCTAssertNil([NSDocumentController.sharedDocumentController
            createNewEmptyDocumentForURL:url display:NO error:&error]);
        XCTAssertNotNil(error);
        XCTAssertEqualObjects([NSData dataWithContentsOfURL:url], data);
    }
    @finally
    {
        [NSFileManager.defaultManager removeItemAtURL:url error:NULL];
    }
}

@end
