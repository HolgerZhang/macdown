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

- (void)testNewDocumentOpensAsAnExistingFile
{
    NSURL *folder = [NSFileManager.defaultManager.temporaryDirectory
        URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    XCTAssertTrue([NSFileManager.defaultManager createDirectoryAtURL:folder
        withIntermediateDirectories:NO attributes:nil error:NULL]);
    @try
    {
        for (NSString *name in @[@"笔记 %20 #1?.md", @"新建.txt", @"没有扩展名"])
        {
            NSURL *url = [folder URLByAppendingPathComponent:name];
            XCTestExpectation *opened = [self expectationWithDescription:name];
            [NSDocumentController.sharedDocumentController createNewEmptyDocumentForURL:url display:NO
                completionHandler:^(NSDocument *doc, BOOL alreadyOpen, NSError *error) {
                    XCTAssertNil(error);
                    XCTAssertNotNil(doc);
                    XCTAssertFalse(alreadyOpen);
                    XCTAssertFalse(doc.isDraft);
                    XCTAssertFalse(doc.isDocumentEdited);
                    XCTAssertEqualObjects(doc.fileURL.lastPathComponent, name);
                    XCTAssertEqual([NSData dataWithContentsOfURL:url].length, 0u);
                    [doc close];
                    [opened fulfill];
                }];
            [self waitForExpectationsWithTimeout:5 handler:nil];
        }
    }
    @finally
    {
        [NSFileManager.defaultManager removeItemAtURL:folder error:NULL];
    }
}

- (void)testFailedCreationDoesNotOverwriteFile
{
    NSURL *url = [NSFileManager.defaultManager.temporaryDirectory
        URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSData *data = [@"existing" dataUsingEncoding:NSUTF8StringEncoding];
    XCTAssertTrue([data writeToURL:url atomically:YES]);
    @try
    {
        XCTestExpectation *failed = [self expectationWithDescription:@"保留已有文件"];
        [NSDocumentController.sharedDocumentController createNewEmptyDocumentForURL:url display:NO
            completionHandler:^(NSDocument *doc, BOOL alreadyOpen, NSError *error) {
                XCTAssertNil(doc);
                XCTAssertNotNil(error);
                [failed fulfill];
            }];
        [self waitForExpectationsWithTimeout:5 handler:nil];
        XCTAssertEqualObjects([NSData dataWithContentsOfURL:url], data);
    }
    @finally
    {
        [NSFileManager.defaultManager removeItemAtURL:url error:NULL];
    }
}

@end
