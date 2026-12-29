#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import "MPDocument.h"
#import "MPPreferences.h"
#import "MPRenderer.h"

@interface MPDocument (MPLinkTests)
- (BOOL)canOpenPreviewURL:(NSURL *)url;
- (BOOL)canCreatePreviewFileAtURL:(NSURL *)url;
@end

@interface MPPreviewTests : XCTestCase
@property (strong) MPDocument *document;
@property (strong) NSDictionary *savedSettings;
@property (strong) NSURL *directory;
@end

@implementation MPPreviewTests

- (void)setUp
{
    [super setUp];
    self.directory = [NSURL fileURLWithPath:[NSTemporaryDirectory()
        stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
    XCTAssertTrue([NSFileManager.defaultManager createDirectoryAtURL:self.directory
        withIntermediateDirectories:YES attributes:nil error:NULL]);
    MPPreferences *prefs = MPPreferences.sharedInstance;
    NSDictionary *settings = @{
        @"markdownManualRender": @NO, @"editorShowWordCount": @YES,
        @"extensionFencedCode": @YES, @"htmlSyntaxHighlighting": @YES,
        @"htmlMathJax": @NO, @"htmlTaskList": @YES,
        @"htmlCodeBlockAccessory": @(MPCodeBlockAccessoryNone),
        @"htmlMermaid": @NO, @"htmlGraphviz": @NO,
        @"editorSyncScrolling": @YES, @"htmlLineNumbers": @NO,
        @"htmlDefaultDirectoryUrl": self.directory,
        @"previewZoomRelativeToBaseFontSize": @NO,
        @"editorBaseFontInfo": prefs.editorBaseFontInfo,
    };
    self.savedSettings = [prefs dictionaryWithValuesForKeys:settings.allKeys];
    [prefs setValuesForKeysWithDictionary:settings];
    self.document = [MPDocument new];
}

- (void)tearDown
{
    [self.document close];
    self.document = nil;
    [MPPreferences.sharedInstance setValuesForKeysWithDictionary:self.savedSettings];
    [NSFileManager.defaultManager removeItemAtURL:self.directory error:NULL];
    [super tearDown];
}

- (WKWebView *)preview
{
    return [self.document valueForKey:@"preview"];
}

- (void)waitUntil:(BOOL (^)(void))condition
{
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:10];
    while (!condition() && limit.timeIntervalSinceNow > 0)
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    XCTAssertTrue(condition());
}

- (void)openMarkdown:(NSString *)markdown
{
    XCTAssertTrue([self.document readFromData:[markdown dataUsingEncoding:NSUTF8StringEncoding]
                                       ofType:self.document.fileType error:NULL]);
    [self.document makeWindowControllers];
    XCTAssertNotNil(self.document.windowControllers.firstObject.window);
    self.continueAfterFailure = NO;
    XCTAssertTrue([self.preview isKindOfClass:WKWebView.class]);
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"isPreviewReady"] boolValue];
    }];
}

- (id)evaluate:(NSString *)script
{
    XCTestExpectation *finished = [self expectationWithDescription:script];
    __block id value;
    [self.preview evaluateJavaScript:script completionHandler:^(id result, NSError *error) {
        XCTAssertNil(error);
        value = result;
        [finished fulfill];
    }];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    return value;
}

- (void)testPreviewUsesRenderedDOM
{
    [self openMarkdown:@"# Header\n\nHello **world** `two words`\n\n"
                        @"```javascript\nconst test = 10;\n```\n"];
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('h1').textContent"], @"Header");
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('strong').textContent"], @"world");
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('pre .token.keyword')?.textContent"], @"const");
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"totalWords"] unsignedIntegerValue] == 4;
    }];
    XCTAssertEqualObjects([self.document valueForKey:@"totalCharactersNoSpaces"], @24);
}

- (void)testDocumentScriptsAreSeparateFromBuiltInHighlighting
{
    [self openMarkdown:@"<script>document.title = 'inline';</script>\n\n"
                        @"```js\nlet x = 1;\n```\n"];
    XCTAssertFalse(self.preview.configuration.defaultWebpagePreferences.allowsContentJavaScript);
    XCTAssertFalse(self.preview.configuration.websiteDataStore.persistent);
    XCTAssertTrue([self.document.html containsString:@"<script>document.title = 'inline';</script>"],
                  @"%@", self.document.html);
    XCTAssertNotEqualObjects([self evaluate:@"document.title"], @"inline");
    XCTAssertEqualObjects([self evaluate:@"typeof window.Prism"], @"undefined");
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('code .keyword').textContent"], @"let");
}

- (void)testHighlightingDependenciesAliasesAndAccessories
{
    MPPreferences.sharedInstance.htmlLineNumbers = YES;
    MPPreferences.sharedInstance.htmlCodeBlockAccessory = MPCodeBlockAccessoryLanguageName;
    [self openMarkdown:@"```TS\nconst x: number = 4;\nlet y = x;\n```\n\n"
                        @"```json\n{\"key\": 1}\n```\n\n```rs\nfn test() {}\n```\n"
                        @"\n```unknownlang\nplain\n```\n"];
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('code.language-typescript .keyword')?.textContent"], @"const");
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('code.language-json .property')?.textContent"], @"\"key\"");
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('code.language-rust .keyword')?.textContent"], @"fn");
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('code.language-unknownlang')?.textContent"], @"plain");
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('pre .line-numbers-rows')?.childElementCount"], @2);
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('.toolbar-item')?.textContent"], @"TypeScript");
}

- (void)testCustomCodeBlockLabel
{
    MPPreferences.sharedInstance.htmlCodeBlockAccessory = MPCodeBlockAccessoryCustom;
    [self openMarkdown:@"```js:Hello&\"World\"\nlet a = 1;\n```\n"];
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('pre')?.dataset.information"], @"Hello&\"World\"");
}

- (void)testMathIsRenderedByLocalScripts
{
    MPPreferences.sharedInstance.htmlMathJax = YES;
    [self openMarkdown:@"$$x^2 + y^2 = z^2$$"];
    [self waitUntil:^BOOL{
        return [[self evaluate:@"document.querySelectorAll('mjx-container svg').length"] intValue] == 1;
    }];
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('script[src]').length"], @0);
}

- (void)testLatestEditWins
{
    [self openMarkdown:@"first"];
    WKNavigation *original = [self.document valueForKey:@"previewNavigation"];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    for (NSUInteger i = 0; i < 60; i++)
    {
        editor.string = [NSString stringWithFormat:@"# Revision %lu", (unsigned long)i];
        [editor didChangeText];
    }
    [self waitUntil:^BOOL{
        return [self.document.html containsString:@"Revision 59"] &&
            [self.document valueForKey:@"previewNavigation"] != original &&
            [[self.document valueForKey:@"isPreviewReady"] boolValue];
    }];
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('h1').textContent"], @"Revision 59");
}

- (NSData *)png
{
    return [[NSData alloc] initWithBase64EncodedString:
        @"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFAAH/VscvDQAAAABJRU5ErkJggg==" options:0];
}

- (void)testAnchorLinksStayInThePreview
{
    [self openMarkdown:@"[Jump](#section)\n\n<h2 id=\"section\">Target</h2>\n"];
    [self evaluate:@"document.querySelector('a').click()"];
    [self waitUntil:^BOOL{
        return [[self evaluate:@"location.hash"] isEqualToString:@"#section"];
    }];
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('h2').textContent"], @"Target");
}

- (void)testLinkTargetsAndDocumentFolder
{
    NSURL *docFolder = [self.directory URLByAppendingPathComponent:@"notes" isDirectory:YES];
    NSURL *subfolder = [docFolder URLByAppendingPathComponent:@"chapter" isDirectory:YES];
    NSFileManager *files = NSFileManager.defaultManager;
    XCTAssertTrue([files createDirectoryAtURL:subfolder withIntermediateDirectories:YES
                                    attributes:nil error:NULL]);
    NSURL *sibling = [docFolder URLByAppendingPathComponent:@"related.md"];
    XCTAssertFalse([self.document canCreatePreviewFileAtURL:sibling]);
    self.document.fileURL = [docFolder URLByAppendingPathComponent:@"main.md"];
    XCTAssertTrue([self.document canCreatePreviewFileAtURL:sibling]);
    XCTAssertTrue([self.document canCreatePreviewFileAtURL:
        [subfolder URLByAppendingPathComponent:@"another.md"]]);
    XCTAssertFalse([self.document canCreatePreviewFileAtURL:
        [self.directory URLByAppendingPathComponent:@"other.md"]]);
    NSURL *link = [docFolder URLByAppendingPathComponent:@"shortcut" isDirectory:YES];
    XCTAssertTrue([files createSymbolicLinkAtURL:link withDestinationURL:self.directory error:NULL]);
    XCTAssertFalse([self.document canCreatePreviewFileAtURL:
        [link URLByAppendingPathComponent:@"remote.md"]]);
    XCTAssertTrue([@"test" writeToURL:sibling atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    XCTAssertTrue([self.document canOpenPreviewURL:sibling]);
    XCTAssertTrue([self.document canOpenPreviewURL:[NSURL URLWithString:@"https://example.com/"]]);
    XCTAssertFalse([self.document canOpenPreviewURL:NSBundle.mainBundle.bundleURL]);
    XCTAssertFalse([self.document canOpenPreviewURL:NSBundle.mainBundle.executableURL]);
}

- (void)testRelativeImageInReadOnlyDirectory
{
    NSURL *doc = [self.directory URLByAppendingPathComponent:@"文档 名.md"];
    NSString *markdown = @"![图片](image%20name.png)\n";
    XCTAssertTrue([markdown writeToURL:doc atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    NSURL *picture = [self.directory URLByAppendingPathComponent:@"image name.png"];
    XCTAssertTrue([self.png writeToURL:picture atomically:YES]);
    NSFileManager *files = NSFileManager.defaultManager;
    XCTAssertTrue([files setAttributes:@{NSFilePosixPermissions:@0555}
                          ofItemAtPath:self.directory.path error:NULL]);
    @try
    {
        self.document.fileURL = doc;
        [self openMarkdown:markdown];
        XCTAssertEqualObjects([self evaluate:@"document.images[0].naturalWidth"], @1);
        XCTAssertEqual([files contentsOfDirectoryAtPath:self.directory.path error:NULL].count, 2u);
    }
    @finally
    {
        [files setAttributes:@{NSFilePosixPermissions:@0700}
                ofItemAtPath:self.directory.path error:NULL];
    }
}

- (void)edit:(NSString *)markdown
{
    NSTextView *editor = [self.document valueForKey:@"editor"];
    editor.string = markdown;
    [editor didChangeText];
}

- (void)waitForContent:(NSString *)text
{
    [self waitUntil:^BOOL{
        return [self.document.html containsString:text] &&
            [[self.document valueForKey:@"isPreviewReady"] boolValue];
    }];
    XCTAssertTrue([[self evaluate:@"document.body.innerText"] containsString:text]);
}

- (void)testManualRenderBackToLive
{
    [self openMarkdown:@"first"];
    MPPreferences *prefs = MPPreferences.sharedInstance;
    prefs.markdownManualRender = YES;
    [self edit:@"second"];
    XCTAssertTrue([self.document.html containsString:@"first"]);
    prefs.markdownManualRender = NO;
    [self waitForContent:@"second"];
}

- (void)testImageOutsideDocumentDirectory
{
    self.document.fileURL = [self.directory URLByAppendingPathComponent:@"main.md"];
    NSURL *caches = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory
        inDomains:NSUserDomainMask].firstObject;
    NSURL *picture = [caches URLByAppendingPathComponent:
        [NSUUID.UUID.UUIDString stringByAppendingString:@" 中文.png"]];
    XCTAssertTrue([self.png writeToURL:picture atomically:YES]);
    @try
    {
        NSString *markdown = [NSString stringWithFormat:@"![图](%@)", picture.absoluteString];
        [self openMarkdown:markdown];
        XCTAssertEqualObjects([self evaluate:@"document.images[0].naturalWidth"], @1);
        XCTAssertEqualObjects(self.document.markdown, markdown);
    }
    @finally
    {
        [NSFileManager.defaultManager removeItemAtURL:picture error:NULL];
    }
}

- (void)testMovedDocumentResolvesRelativeLinksAgain
{
    [self openMarkdown:@"after move\n\n![photo](image.png)"];
    XCTAssertEqualObjects([self evaluate:@"document.images[0].naturalWidth"], @0);
    NSURL *folder = [self.directory URLByAppendingPathComponent:@"新目录" isDirectory:YES];
    XCTAssertTrue([NSFileManager.defaultManager createDirectoryAtURL:folder
        withIntermediateDirectories:NO attributes:nil error:NULL]);
    XCTAssertTrue([self.png writeToURL:[folder URLByAppendingPathComponent:@"image.png"]
                            atomically:YES]);
    self.document.fileURL = [folder URLByAppendingPathComponent:@"新建.md"];
    [self waitForContent:@"after move"];
    XCTAssertEqualObjects([self evaluate:@"document.images[0].naturalWidth"], @1);
}

- (void)testScrollSyncAndZoom
{
    NSMutableString *source = [NSMutableString string];
    for (int i = 0; i < 120; i++)
        [source appendFormat:@"## Title %d\n\nText\n\n", i];
    [self openMarkdown:source];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    [editor scrollRangeToVisible:NSMakeRange(editor.string.length, 0)];
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"lastPreviewScrollTop"] doubleValue] > 0;
    }];
    XCTAssertLessThanOrEqual([[self evaluate:
        @"document.documentElement.scrollHeight - innerHeight - scrollY"] doubleValue], 3);
    [editor scrollRangeToVisible:NSMakeRange(0, 0)];
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"lastPreviewScrollTop"] doubleValue] < 3;
    }];
    MPPreferences *prefs = MPPreferences.sharedInstance;
    prefs.editorBaseFont = [NSFont monospacedSystemFontOfSize:21 weight:NSFontWeightRegular];
    prefs.previewZoomRelativeToBaseFontSize = YES;
    XCTAssertEqualWithAccuracy(self.preview.pageZoom, 1.5, 0.01);
    prefs.previewZoomRelativeToBaseFontSize = NO;
    XCTAssertEqualWithAccuracy(self.preview.pageZoom, 1.0, 0.01);
}

- (void)testNewEditAfterCancelledLoad
{
    [self openMarkdown:@"first"];
    WKNavigation *first = [self.document valueForKey:@"previewNavigation"];
    [self edit:@"cancelled"];
    [self waitUntil:^BOOL{
        return [self.document valueForKey:@"previewNavigation"] != first;
    }];
    [self.preview stopLoading];
    [self edit:@"third"];
    [self waitForContent:@"third"];
}

- (void)testCloseDetachesPreview
{
    [self openMarkdown:@"# Close"];
    WKWebView *preview = self.preview;
    [self.document close];
    XCTAssertNil(preview.navigationDelegate);
    self.document = nil;
}

@end
