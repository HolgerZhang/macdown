#import <XCTest/XCTest.h>
#import "NSDocumentController+Document.h"
#import "MPUtilities.h"
#import "MPDocument.h"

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

- (void)testHelpMenuOpensLocalGuidesForThisFork
{
    NSMenu *menu = NSApp.helpMenu;
    NSDocumentController *controller = NSDocumentController.sharedDocumentController;
    NSBundle *bundle = NSBundle.mainBundle;
    NSString *locale = bundle.preferredLocalizations.firstObject;
    NSDictionary *titles = @{
        @"zh-Hans": @[@"MacDown+ 使用指南", @"参与 MacDown+ 项目"],
        @"en": @[@"MacDown+ User Guide", @"Contribute to MacDown+"],
    };
    self.continueAfterFailure = NO;
    for (NSString *resource in @[@"help", @"contribute"])
    {
        BOOL help = [resource isEqualToString:@"help"];
        SEL action = NSSelectorFromString(help ? @"showHelp:" : @"showContributing:");
        NSInteger index = [menu indexOfItemWithTarget:NSApp.delegate andAction:action];
        XCTAssertGreaterThanOrEqual(index, 0);
        if (titles[locale])
            XCTAssertEqualObjects([menu itemAtIndex:index].title, titles[locale][help ? 0 : 1]);

        NSURL *source = [bundle URLForResource:resource withExtension:@"md"];
        XCTAssertNotNil(source);
        if (titles[locale])
            XCTAssertTrue([source.path containsString:[locale stringByAppendingString:@".lproj/"]]);
        NSURL *target = [MPExampleDirectory() URLByAppendingPathComponent:source.lastPathComponent];
        XCTAssertFalse([NSDocumentController mp_shouldNoteRecentDocumentURL:target]);
        XCTAssertNotEqualObjects(target.URLByDeletingLastPathComponent.path,
                                 NSFileManager.defaultManager.temporaryDirectory.path);
        [menu performActionForItemAtIndex:index];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
        MPDocument *document;
        do {
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
            document = (MPDocument *)[controller documentForURL:target];
        } while ((!document || !document.html.length) && deadline.timeIntervalSinceNow > 0);
        @try
        {
            XCTAssertNotNil(document);
            XCTAssertEqualObjects([NSData dataWithContentsOfURL:source], [NSData dataWithContentsOfURL:target]);
            XCTAssertTrue([document.html containsString:@"https://github.com/HolgerZhang/macdown"]);
            XCTAssertTrue([document.html containsString:@"Holger Zhang"]);
            XCTAssertFalse([document.html containsString:@"<img src=\"https://"]);
            XCTAssertTrue([document.html containsString:help ? @"Updates/stable.xml" : @"modernize/arm64"]);
            XCTAssertFalse([document.html containsString:@"gitter.im"]);
        }
        @finally
        {
            [document close];
        }
    }
}

@end
