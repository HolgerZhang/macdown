#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import <PDFKit/PDFKit.h>
#import "MPDocument.h"
#import "pmh_parser.h"
#import "MPQuickLookRenderer.h"
#import "MPExport.h"

@interface MPSettings : NSObject
+ (NSData *)exportDataAndReturnError:(NSError **)error;
+ (BOOL)importData:(NSData *)data error:(NSError **)error;
@end
@interface MPLineIndex : NSObject
@property (nonatomic, readonly) NSInteger count;
- (instancetype)initWithText:(NSString *)text;
- (NSInteger)offsetAt:(NSInteger)line;
- (NSInteger)lineContaining:(NSInteger)position;
@end
@interface MPTableEditor : NSObject
@property (nonatomic, readonly) BOOL editing;
- (instancetype)initWithEditor:(NSTextView *)editor;
- (void)addRowAfter:(NSInteger)index;
- (void)removeRow:(NSInteger)index;
- (void)addColumnAfter:(NSInteger)index;
- (void)removeColumn:(NSInteger)index;
- (void)setCell:(NSString *)value row:(NSInteger)row column:(NSInteger)column;
- (void)align:(NSInteger)column marker:(NSString *)marker;
- (BOOL)apply;
@end
@interface MPThemes : NSObject
+ (NSString *)current:(NSInteger)index;
+ (NSArray *)highlightingNames;
@end
@interface MPNavigator : NSObject
+ (NSArray *)documents:(NSURL *)url;
@end
@interface MPPreviewSearch : NSTitlebarAccessoryViewController
- (void)find:(BOOL)backwards;
- (void)hide;
@end
#import "MPEditorView.h"
#import "MPDocumentSplitView.h"
#import "MPPreferences.h"
#import "MPRenderer.h"
#import "MPUtilities.h"

// 测试提供拖动位置和独立的粘贴板，类型选择、插入点和撤销由 AppKit 处理。
@interface MPTestImageDrag : NSObject
@property (strong) NSPasteboard *draggingPasteboard;
@property (weak) NSWindow *draggingDestinationWindow;
@property NSPoint draggingLocation;
@property NSInteger numberOfValidItemsForDrop;
@property BOOL animatesToDestination;
@property NSDraggingFormation draggingFormation;
@end

@implementation MPTestImageDrag
- (id)draggingSource { return nil; }
- (NSPoint)draggedImageLocation { return self.draggingLocation; }
- (NSImage *)draggedImage { return nil; }
- (NSDragOperation)draggingSourceOperationMask { return NSDragOperationCopy; }
- (NSInteger)draggingSequenceNumber { return 1; }
@end

@interface MPEditorView (MPImageDropTesting)
- (NSString *)savePastedPNG:(NSData *)png inFolder:(NSURL *)folder error:(NSError **)error;
- (BOOL)insertDroppedImagesFromPasteboard:(NSPasteboard *)board;
@end

@interface MPDocument (MPPreviewTesting)
- (void)goToSourceLine:(id)sender;
- (void)toggleLineNumbers:(id)sender;
- (void)toggleInvisibles:(id)sender;
- (void)zoomDocumentIn:(id)sender;
- (void)zoomDocumentActual:(id)sender;
- (void)exportToURL:(NSURL *)url pdf:(BOOL)pdf styles:(BOOL)styles
       highlighting:(BOOL)highlighting completion:(void (^)(NSError *))completion;
- (BOOL)canRepeatExport;
- (void)repeatExport:(id)sender;
- (void)previousHeading:(id)sender;
- (void)nextHeading:(id)sender;
- (void)navigateToFragment:(NSString *)fragment;
- (void)jumpToHeading:(NSInteger)index;
- (void)invalidateScrollPositions;
- (void)findInPreview:(id)sender;
- (void)reloadExternalFile;
- (IBAction)togglePreviewPane:(id)sender;
- (IBAction)toggleEditorPane:(id)sender;
- (IBAction)setEditorOneQuarter:(id)sender;
- (IBAction)setEditorThreeQuarters:(id)sender;
- (void)withCurrentHTML:(dispatch_block_t)action;
- (BOOL)canOpenPreviewURL:(NSURL *)url;
- (BOOL)canCreatePreviewFileAtURL:(NSURL *)url;
@end

@interface MPPreviewTests : XCTestCase
@property (strong) MPDocument *document;
@property (strong) NSDictionary *savedSettings;
@property (strong) NSURL *directory;
@property BOOL restoreLayout;
@property (strong) NSDictionary *previousOptions;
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
    NSDictionary *options = @{@"appearanceMode":@"custom",@"editorLineNumbers":@NO,
        @"pastedImageLocation":@0,
        @"showInvisibles":@NO,@"openInTabs":@NO,@"openLayout":@0,@"reloadExternal":@NO,
        @"foldFrontMatter":@NO,@"wrapCode":@NO,@"pdfPageNumbers":@NO,@"pdfPageBreaks":@NO,
        @"dark.editorStyleName":@"Tomorrow+",@"light.editorStyleName":@"Mou Paper+",
        @"dark.htmlStyleName":@"Clearness Dark"};
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    self.previousOptions = [defaults dictionaryWithValuesForKeys:options.allKeys];
    [defaults setValuesForKeysWithDictionary:options];
    NSDictionary *settings = @{
        @"markdownManualRender": @NO, @"editorShowWordCount": @YES,
        @"extensionTables": @YES, @"extensionFencedCode": @YES, @"htmlSyntaxHighlighting": @YES,
        @"htmlMathJax": @NO, @"htmlTaskList": @YES, @"htmlRendersTOC": @NO,
        @"extensionFootnotes": @YES, @"extensionSuperscript": @NO, @"htmlDetectFrontMatter": @YES,
        @"htmlCodeBlockAccessory": @(MPCodeBlockAccessoryNone),
        @"htmlMermaid": @NO, @"htmlGraphviz": @NO,
        @"editorSyncScrolling": @YES, @"htmlLineNumbers": @NO,
        @"editorOnRight": @NO, @"editorStyleName": @"Writer",
        @"editorInsertPrefixInBlock": @YES, @"editorAutoIncrementNumberedLists": @YES,
        @"editorCompleteMatchingCharacters": @YES, @"editorConvertTabs": @YES, @"editorSmartHome": @YES, @"editorScrollsPastEnd": @NO,
        @"htmlDefaultDirectoryUrl": self.directory, @"htmlStyleName": @"GitHub2",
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
    [NSUserDefaults.standardUserDefaults setValuesForKeysWithDictionary:self.previousOptions];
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
    [self loadDocumentWindow];
}

- (void)openMarkdown:(NSString *)markdown atURL:(NSURL *)url
{
    XCTAssertTrue([markdown writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    self.document = [[MPDocument alloc] initWithContentsOfURL:url
        ofType:@"net.daringfireball.markdown" error:NULL];
    XCTAssertNotNil(self.document);
    [self loadDocumentWindow];
}

- (void)loadDocumentWindow
{
    [self.document makeWindowControllers];
    XCTAssertNotNil(self.document.windowControllers.firstObject.window);
    // 每个用例从相同布局开始，不读写用户保存的分栏比例。
    MPDocumentSplitView *split = [self.document valueForKey:@"splitView"];
    if (!self.restoreLayout)
    {
        split.autosaveName = nil;
        [split setDividerLocation:0.5];
    }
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

- (void)testDarkEditorFollowsThemeWithoutChangingPreviewStyle
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    prefs.editorStyleName = @"Mou Night";
    prefs.htmlStyleName = @"Clearness Dark";
    [self openMarkdown:@"# Dark"];
    NSWindow *window = self.document.windowForSheet;
    XCTAssertEqualObjects(window.appearance.name, NSAppearanceNameDarkAqua);
    [self waitUntil:^BOOL{
        return [self.document valueForKey:@"cachedPreviewBackgroundColor"] != nil;
    }];
    NSColor *color = [self.preview.underPageBackgroundColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    XCTAssertEqualWithAccuracy(color.redComponent, 40.0 / 255, 0.015);
    XCTAssertEqualWithAccuracy(color.greenComponent, 42.0 / 255, 0.015);
    XCTAssertEqualWithAccuracy(color.blueComponent, 54.0 / 255, 0.015);
    prefs.editorStyleName = @"Writer";
    XCTAssertNil(window.appearance);
    XCTAssertEqualObjects([self evaluate:@"getComputedStyle(document.body).backgroundColor"], @"rgb(40, 42, 54)");
    prefs.editorStyleName = @"Solarized (Dark)";
    XCTAssertEqualObjects(window.appearance.name, NSAppearanceNameDarkAqua);
    prefs.editorStyleName = @"";
    XCTAssertNil(window.appearance);
    prefs.htmlStyleName = @"GitHub2";
    [self waitUntil:^BOOL{
        NSColor *current = [self.preview.underPageBackgroundColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        return current.redComponent > .95;
    }];
}

- (void)testReopeningWithEditorOnRightKeepsDivider
{
    self.restoreLayout = YES;
    NSURL *url = [self.directory URLByAppendingPathComponent:@"layout.md"];
    NSString *key = [@"NSSplitView Subview Frames " stringByAppendingString:url.absoluteString];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    MPPreferences.sharedInstance.editorOnRight = YES;
    @try
    {
        for (int index = 0; index < 4; index++)
        {
            self.document.fileURL = url;
            [self openMarkdown:@"# Test"];
            self.continueAfterFailure = YES;
            MPDocumentSplitView *split = [self.document valueForKey:@"splitView"];
            XCTAssertEqual(split.subviews.firstObject, self.preview);
            if (index == 0)
                [self.document setEditorOneQuarter:nil];
            [split layoutSubtreeIfNeeded];
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.08]];
            XCTAssertEqual([defaults arrayForKey:key].count, 2u);
            XCTAssertEqualWithAccuracy(split.dividerLocation, 0.25, 0.01);
            [self.document close];
            self.document = [MPDocument new];
        }
    }
    @finally
    {
        [defaults removeObjectForKey:key];
        [NSWindow removeFrameUsingName:url.absoluteString];
    }
}

- (void)testSwappingEditorPreservesWidthAndRestoresHiddenPanes
{
    [self openMarkdown:@"# Layout"];
    self.continueAfterFailure = YES;
    MPPreferences *prefs = MPPreferences.sharedInstance;
    MPDocumentSplitView *split = [self.document valueForKey:@"splitView"];
    [self.document setEditorOneQuarter:nil];
    XCTAssertEqualWithAccuracy(split.dividerLocation, 0.25, 0.01);
    prefs.editorOnRight = YES;
    XCTAssertEqual(split.subviews.firstObject, self.preview);
    XCTAssertEqualWithAccuracy(split.dividerLocation, 0.75, 0.01);
    [self.document setEditorOneQuarter:nil];
    XCTAssertEqualWithAccuracy(split.dividerLocation, 0.25, 0.01);
    [self.document toggleEditorPane:nil];
    XCTAssertFalse(self.document.editorVisible);
    prefs.editorOnRight = NO;
    XCTAssertFalse(self.document.editorVisible);
    [self.document toggleEditorPane:nil];
    XCTAssertTrue(self.document.editorVisible);
    XCTAssertEqualWithAccuracy(split.dividerLocation, 0.75, 0.01);
    [self.document togglePreviewPane:nil];
    prefs.editorOnRight = YES;
    XCTAssertFalse(self.document.previewVisible);
    [self.document togglePreviewPane:nil];
    XCTAssertTrue(self.document.previewVisible);
    XCTAssertEqualWithAccuracy(split.dividerLocation, 0.25, 0.01);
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

- (void)testBundledPrismThemes
{
    NSArray *names = @[@"Dracula", @"Ghcolors", @"Gruvbox-Dark", @"Material-Dark",
                       @"Nord", @"One-Dark", @"One-Light", @"Vs"];
    for (NSString *name in names)
    {
        NSURL *url = MPHighlightingThemeURLForName(name);
        NSString *file = [NSString stringWithFormat:@"prism-%@.css", name.lowercaseString];
        XCTAssertEqualObjects(url.lastPathComponent, file);
        XCTAssertTrue([url checkResourceIsReachableAndReturnError:NULL]);
    }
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

- (void)testDiagramsAreLocalAndKeepSurroundingText
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    prefs.htmlGraphviz = YES;
    prefs.htmlMermaid = YES;
    prefs.htmlCodeBlockAccessory = MPCodeBlockAccessoryLanguageName;
    [self openMarkdown:@"Before\n\n```mermaid\ngraph TD\n A-->B\n```\n\nBetween\n\n"
                        @"```graphviz\ndigraph G { A -> B }\n```\n\n"
                        @"```mermaid\nsequenceDiagram\n Alice->>Bob: Hello\n```\n\nAfter\n"];
    XCTAssertEqualObjects([self evaluate:@"[...document.querySelectorAll('img.macdown-diagram')]"
        @".map(i => [i.alt, i.naturalWidth > 0, i.src.startsWith('data:image/svg+xml')])"],
        (@[@[@"mermaid", @YES, @YES], @[@"dot", @YES, @YES], @[@"mermaid", @YES, @YES]]));
    XCTAssertEqualObjects([self evaluate:@"[...document.querySelectorAll('p')].map(p => p.textContent)"],
                          (@[@"Before", @"Between", @"After"]));
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('pre, .code-toolbar').length"], @0);
}

- (void)testBadDiagramKeepsSourceWithoutBlockingOtherBlocks
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    prefs.htmlSyntaxHighlighting = NO;
    prefs.htmlGraphviz = YES;
    prefs.htmlMermaid = YES;
    [self openMarkdown:@"```mermaid\nnot a diagram\n```\n\n```dot\nnot a graph\n```\n\n"
                        @"```gv\ngraph { a -- b }\n```\n\n```mermaid\ngraph LR\n A-->B\n```\n"];
    XCTAssertEqualObjects([self evaluate:@"[...document.querySelectorAll('pre code')].map(c => c.textContent)"],
                          (@[@"not a diagram", @"not a graph"]));
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('img.macdown-diagram').length"], @2);
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('body > svg, body > div > svg').length"], @0);
}

- (void)testStandaloneHTMLRendersWithoutTheApp
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    prefs.htmlGraphviz = YES;
    prefs.htmlMermaid = YES;
    prefs.htmlMathJax = YES;
    [self openMarkdown:@"# Local\n\n```mermaid\ngraph LR\n A-->B\n```\n\n"
                        @"```dot\ndigraph G { p -> q }\n```\n\n"
                        @"```ts\nconst x: number = 1;\n```\n\n$$x^2$$\n"];
    MPRenderer *renderer = [self.document valueForKey:@"renderer"];
    NSString *html = [renderer HTMLForExportWithStyles:YES highlighting:YES];
    NSURL *file = [self.directory URLByAppendingPathComponent:@"export.html"];
    XCTAssertTrue([html writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    WKWebView *web = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, 600, 400)];
    [web loadFileURL:file allowingReadAccessToURL:file];
    [self waitUntil:^BOOL{ return !web.isLoading && web.URL != nil; }];
    XCTestExpectation *ready = [self expectationWithDescription:@"浏览器独立渲染"];
    [web callAsyncJavaScript:
        @"await Promise.all([window.macDownDiagrams, MathJax.startup.promise]);"
         "return [document.querySelectorAll('img.macdown-diagram').length,"
         "document.querySelectorAll('mjx-container svg').length,"
         "document.querySelector('code.language-typescript .keyword')?.textContent,"
         "document.querySelectorAll('script[src]').length];"
        arguments:nil inFrame:nil inContentWorld:WKContentWorld.pageWorld
        completionHandler:^(id result, NSError *error) {
            XCTAssertNil(error);
            XCTAssertEqualObjects(result, (@[@2, @1, @"const", @0]));
            [ready fulfill];
        }];
    [self waitForExpectationsWithTimeout:8 handler:nil];
}

- (void)testPlainDocumentsSkipDiagramAndMathEngines
{
    MPPreferences.sharedInstance.htmlGraphviz = YES;
    MPPreferences.sharedInstance.htmlMermaid = YES;
    MPPreferences.sharedInstance.htmlMathJax = YES;
    [self openMarkdown:@"plain document"];
    MPRenderer *renderer = [self.document valueForKey:@"renderer"];
    NSArray *names = [renderer.previewScriptURLs valueForKey:@"lastPathComponent"];
    XCTAssertFalse([names containsObject:@"mermaid.min.js"]);
    XCTAssertFalse([names containsObject:@"viz.js"]);
    XCTAssertFalse([names containsObject:@"tex-mml-svg.js"]);
    NSString *html = [renderer HTMLForExportWithStyles:NO highlighting:YES];
    XCTAssertFalse([html containsString:@"macDownDiagrams"]);
    XCTAssertFalse([html containsString:@"window.MathJax"]);
}

- (void)testMathMLWithoutTeXLoadsMathEngine
{
    MPPreferences.sharedInstance.htmlMathJax = YES;
    [self openMarkdown:@"<math><msup><mi>x</mi><mn>2</mn></msup></math>"];
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('mjx-container svg').length"], @1);
}

- (void)testGuideRendersLocalExamplesWithDefaultSettings
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    // 恢复注册默认值，并覆盖旧版常见的上标设置，避免 ^ 拆开公式。
    for (NSString *key in @[@"htmlTaskList", @"htmlMermaid", @"htmlGraphviz", @"htmlMathJax",
                            @"htmlSyntaxHighlighting", @"extensionTables", @"extensionFencedCode"])
    {
        [prefs.userDefaults removeObjectForKey:key];
        XCTAssertEqualObjects([prefs valueForKey:key], @YES, @"%@", key);
    }
    prefs.extensionSuperscript = YES;
    NSURL *url = [NSBundle.mainBundle URLForResource:@"help" withExtension:@"md"];
    NSString *help = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:NULL];
    XCTAssertTrue(help.length > 0);
    [self openMarkdown:help];
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('img.macdown-diagram').length"], @2);
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('mjx-container svg').length"], @2);
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('mjx-merror,[data-mjx-error]').length"], @0);
    XCTAssertTrue([[self evaluate:@"!!document.querySelector('code.language-swift .token')"] boolValue]);
    // 快捷键表和 Markdown 示例表各自保持完整。
    XCTAssertEqualObjects([self evaluate:@"Array.from(document.querySelectorAll('table'), t=>t.rows.length)"],
                          (@[@6, @9]));
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('tr td:nth-child(4)').length"], @0);
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('input[type=checkbox]').length"], @3);
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('input[type=checkbox]:checked').length"], @1);
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('img[src^=http], script[src]').length"], @0);
    XCTAssertTrue([[self evaluate:@"document.body.innerText"] containsString:@"HolgerZhang/macdown"]);
}

- (void)testDisabledPreviewFeaturesKeepTaskAndDiagramSource
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    prefs.htmlTaskList = NO;
    prefs.htmlMermaid = NO;
    prefs.htmlGraphviz = NO;
    prefs.htmlMathJax = NO;
    [self openMarkdown:@"- [x] Task\n\n```mermaid\ngraph LR\n A-->B\n```\n\n"
                        @"```dot\ndigraph G { A -> B }\n```\n\n$$x^2$$"
                 atURL:[self.directory URLByAppendingPathComponent:@"help.md"]];
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('pre code').length"], @2);
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('input, img.macdown-diagram, mjx-container').length"], @0);
    XCTAssertTrue([[self evaluate:@"document.body.innerText"] containsString:@"[x] Task"]);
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

- (void)document:(NSDocument *)doc didPrint:(BOOL)success contextInfo:(void *)context
{
    XCTAssertEqual(doc, self.document);
    XCTAssertTrue(success);
    [(__bridge XCTestExpectation *)context fulfill];
}

- (void)testHiddenPreviewUsesLatestEditInHTMLAndPDF
{
    MPPreferences.sharedInstance.editorShowWordCount = NO;
    [self openMarkdown:@"BeforeEdits"];
    [self.document togglePreviewPane:nil];
    XCTAssertFalse(self.document.previewVisible);
    @try
    {
        [self edit:@"FirstChange"];
        XCTestExpectation *html = [self expectationWithDescription:@"更新 HTML"];
        [self.document withCurrentHTML:^{
            XCTAssertTrue([self.document.html containsString:@"LatestChange"]);
            [html fulfill];
        }];
        [self edit:@"LatestChange"];
        NSURL *url = [self.directory URLByAppendingPathComponent:@"自动刷新.pdf"];
        XCTestExpectation *printed = [self expectationWithDescription:@"隐藏预览时也能导出 PDF"];
        [self.document printDocumentWithSettings:@{
            NSPrintJobDisposition: NSPrintSaveJob, NSPrintJobSavingURL: url
        } showPrintPanel:NO delegate:self didPrintSelector:@selector(document:didPrint:contextInfo:)
                           contextInfo:(__bridge void *)printed];
        [self waitForExpectationsWithTimeout:10 handler:nil];
        PDFDocument *pdf = [[PDFDocument alloc] initWithURL:url];
        XCTAssertTrue([pdf.string containsString:@"LatestChange"], @"%@", pdf.string);
        XCTAssertFalse(self.document.previewVisible);
    }
    @finally
    {
        [self.document togglePreviewPane:nil];
    }
}

- (void)document:(NSDocument *)doc didCancelPrint:(BOOL)success contextInfo:(void *)context
{
    XCTAssertFalse(success);
    [(__bridge XCTestExpectation *)context fulfill];
}

- (void)testClosingDocumentCancelsPendingPrint
{
    [self openMarkdown:@"BeforeClose"];
    [self edit:@"NewContent"];
    NSURL *url = [self.directory URLByAppendingPathComponent:@"print-result.pdf"];
    XCTestExpectation *cancelled = [self expectationWithDescription:@"关闭窗口后结束等待"];
    [self.document printDocumentWithSettings:@{
        NSPrintJobDisposition: NSPrintSaveJob, NSPrintJobSavingURL: url
    } showPrintPanel:NO delegate:self didPrintSelector:@selector(document:didCancelPrint:contextInfo:)
                       contextInfo:(__bridge void *)cancelled];
    [self.document close];
    self.document = nil;
    [self waitForExpectationsWithTimeout:4 handler:nil];
    XCTAssertFalse([url checkResourceIsReachableAndReturnError:NULL]);
}

- (void)testPrintDocumentAfterLastEditInManualMode
{
    [self openMarkdown:@"PreviousVersion"];
    MPPreferences.sharedInstance.markdownManualRender = YES;
    [self edit:@"CurrentVersion"];
    NSURL *url = [self.directory URLByAppendingPathComponent:@"当前版本.pdf"];
    XCTestExpectation *printed = [self expectationWithDescription:@"使用最新内容打印"];
    [self.document printDocumentWithSettings:@{
        NSPrintJobDisposition: NSPrintSaveJob, NSPrintJobSavingURL: url
    } showPrintPanel:NO delegate:self didPrintSelector:@selector(document:didPrint:contextInfo:)
                       contextInfo:(__bridge void *)printed];
    [self waitForExpectationsWithTimeout:10 handler:nil];
    PDFDocument *pdf = [[PDFDocument alloc] initWithURL:url];
    XCTAssertEqual(pdf.pageCount, 1u);
    XCTAssertTrue([pdf.string containsString:@"CurrentVersion"], @"%@", pdf.string);
    XCTAssertFalse([pdf.string containsString:@"PreviousVersion"]);
}

- (void)printOperationDidRun:(NSPrintOperation *)operation
                      success:(BOOL)success contextInfo:(void *)context
{
    XCTAssertTrue(success);
    [(__bridge XCTestExpectation *)context fulfill];
}

- (void)testPDFUsesPageSetupAndIncludesEveryPage
{
    NSMutableString *markdown = [NSMutableString stringWithString:@"FirstParagraph\n\n"];
    for (int i = 0; i < 72; ++i)
        [markdown appendFormat:@"Row %02d of the export.\n\n", i];
    [markdown appendString:@"LastParagraph\n"];
    [self openMarkdown:markdown];
    // Wait for the initial editor-to-preview scroll before positioning the PDF test.
    [self waitUntil:^BOOL{ return [self.document valueForKey:@"webViewHeaderLocations"] != nil; }];
    [self evaluate:@"window.scrollTo(0, document.documentElement.scrollHeight)"];
    XCTAssertGreaterThan([[self evaluate:@"window.scrollY"] doubleValue], 0.0);

    NSPrintInfo *settings = [self.document.printInfo copy];
    settings.paperSize = NSMakeSize(612, 792);
    settings.leftMargin = 43;
    settings.rightMargin = 68;
    settings.topMargin = 61;
    settings.bottomMargin = 49;
    self.document.printInfo = settings;
    NSURL *url = [self.directory URLByAppendingPathComponent:@"页边距.pdf"];
    NSError *error = nil;
    NSPrintOperation *operation = [self.document printOperationWithSettings:@{
        NSPrintJobDisposition: NSPrintSaveJob, NSPrintJobSavingURL: url
    } error:&error];
    XCTAssertNotNil(operation);
    XCTAssertNil(error);
    operation.showsPrintPanel = NO;
    operation.showsProgressPanel = NO;
    XCTAssertEqualObjects(operation.printInfo.jobDisposition, NSPrintSaveJob);
    XCTAssertEqualObjects(operation.printInfo.dictionary[NSPrintJobSavingURL], url);
    XCTAssertTrue(operation.canSpawnSeparateThread);
    XCTestExpectation *finished = [self expectationWithDescription:@"生成 PDF"];
    [operation runOperationModalForWindow:self.document.windowForSheet delegate:self
        didRunSelector:@selector(printOperationDidRun:success:contextInfo:)
        contextInfo:(__bridge void *)finished];
    [self waitForExpectationsWithTimeout:10 handler:nil];
    PDFDocument *pdf = [[PDFDocument alloc] initWithURL:url];
    XCTAssertGreaterThan(pdf.pageCount, 1u);
    PDFPage *first = [pdf pageAtIndex:0];
    PDFPage *last = [pdf pageAtIndex:pdf.pageCount - 1];
    XCTAssertTrue([first.string containsString:@"FirstParagraph"]);
    XCTAssertTrue([last.string containsString:@"LastParagraph"]);
    NSRect paper = [first boundsForBox:kPDFDisplayBoxMediaBox];
    NSRect text = [first characterBoundsAtIndex:0];
    XCTAssertEqualWithAccuracy(NSWidth(paper), 612, 1);
    XCTAssertEqualWithAccuracy(NSHeight(paper), 792, 1);
    XCTAssertEqualWithAccuracy(NSMinX(text), 43, 3);
    XCTAssertEqualWithAccuracy(NSMaxY(paper) - NSMaxY(text), 61, 9);
    XCTAssertEqualWithAccuracy(operation.printInfo.leftMargin, 43, 0.1);
    XCTAssertEqualWithAccuracy(operation.printInfo.rightMargin, 68, 0.1);
    XCTAssertEqualWithAccuracy(operation.printInfo.topMargin, 61, 0.1);
    XCTAssertEqualWithAccuracy(operation.printInfo.bottomMargin, 49, 0.1);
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

- (BOOL)insertImageURLs:(NSArray<NSURL *> *)urls
{
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
    @try
    {
        XCTAssertTrue([board writeObjects:urls]);
        return [editor insertDroppedImagesFromPasteboard:board];
    }
    @finally
    {
        [board releaseGlobally];
    }
}

- (void)testAppKitDropUsesDropLocationAndRestoresPasteTypes
{
    NSURL *image = [self.directory URLByAppendingPathComponent:@"photo.png"];
    XCTAssertTrue([self.png writeToURL:image atomically:YES]);
    [self openMarkdown:@"Drop:" atURL:[self.directory URLByAppendingPathComponent:@"main.md"]];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    editor.selectedRange = NSMakeRange(0, 0);
    NSArray *originalTypes = editor.readablePasteboardTypes;
    NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
    @try
    {
        XCTAssertTrue([board writeObjects:@[image]]);
        [editor.layoutManager ensureLayoutForTextContainer:editor.textContainer];
        NSRect text = [editor.layoutManager boundingRectForGlyphRange:NSMakeRange(0, 5)
                                                     inTextContainer:editor.textContainer];
        NSPoint end = NSMakePoint(NSMaxX(text) + editor.textContainerOrigin.x + 8,
                                 NSMidY(text) + editor.textContainerOrigin.y);
        XCTAssertEqual([editor characterIndexForInsertionAtPoint:end], 5u);
        MPTestImageDrag *drag = [MPTestImageDrag new];
        drag.draggingPasteboard = board;
        drag.draggingDestinationWindow = editor.window;
        drag.draggingLocation = [editor convertPoint:end toView:nil];
        XCTAssertEqual([editor draggingEntered:(id)drag], NSDragOperationCopy);
        XCTAssertEqual([editor draggingUpdated:(id)drag], NSDragOperationCopy);
        XCTAssertTrue([editor prepareForDragOperation:(id)drag]);
        XCTAssertTrue([editor performDragOperation:(id)drag]);
        [editor concludeDragOperation:(id)drag];
        XCTAssertEqualObjects(editor.readablePasteboardTypes, originalTypes);
        XCTAssertEqualObjects(editor.string, @"Drop:![](photo.png)");
        [editor breakUndoCoalescing];
        [editor.undoManager undo];
        XCTAssertEqualObjects(editor.string, @"Drop:");
    }
    @finally
    {
        [board releaseGlobally];
    }
}

- (void)testDropImagesUsesRelativePathsWithOneUndo
{
    NSURL *images = [self.directory URLByAppendingPathComponent:@"图片" isDirectory:YES];
    XCTAssertTrue([NSFileManager.defaultManager createDirectoryAtURL:images
        withIntermediateDirectories:NO attributes:nil error:NULL]);
    NSURL *first = [images URLByAppendingPathComponent:@"p 1(原图)#%?.png"];
    NSURL *second = [self.directory URLByAppendingPathComponent:@"second.png"];
    XCTAssertTrue([self.png writeToURL:first atomically:YES]);
    XCTAssertTrue([self.png writeToURL:second atomically:YES]);
    [self openMarkdown:@"原文\n\n选区\n\n结尾"
                 atURL:[self.directory URLByAppendingPathComponent:@"main.md"]];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    XCTAssertTrue([editor.acceptableDragTypes containsObject:NSPasteboardTypeFileURL]);
    XCTAssertTrue([editor.registeredDraggedTypes containsObject:NSPasteboardTypeFileURL]);
    editor.selectedRange = [editor.string rangeOfString:@"选区"];
    XCTAssertTrue(([self insertImageURLs:@[first, second]]));
    XCTAssertEqualObjects(editor.string,
        @"原文\n\n![](%E5%9B%BE%E7%89%87/p%201%28%E5%8E%9F%E5%9B%BE%29%23%25%3F.png)\n"
        @"![](second.png)\n\n结尾");
    [self waitUntil:^BOOL{
        return [self.document.html containsString:@"second.png"] &&
            [[self.document valueForKey:@"isPreviewReady"] boolValue];
    }];
    XCTAssertEqualObjects([self evaluate:@"Array.from(document.images, i=>i.naturalWidth)"], (@[@1, @1]));
    [editor breakUndoCoalescing];
    XCTAssertTrue(editor.undoManager.canUndo);
    [editor.undoManager undo];
    XCTAssertEqualObjects(editor.string, @"原文\n\n选区\n\n结尾");
}

- (void)testDropExternalImageUsesItsActualFormat
{
    NSURL *first = [self.directory URLByAppendingPathComponent:@"outside.jpg"];
    XCTAssertTrue([self.png writeToURL:first atomically:YES]);
    [self openMarkdown:@"test"];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    editor.selectedRange = NSMakeRange(4, 0);
    XCTAssertTrue([self insertImageURLs:@[first]]);
    NSString *link = [NSString stringWithFormat:@"![](data:image/png;base64,%@)",
                      [self.png base64EncodedStringWithOptions:0]];
    XCTAssertEqualObjects(editor.string, [@"test" stringByAppendingString:link]);
    [self waitUntil:^BOOL{
        return [self.document.html containsString:@"data:image/png"] &&
            [[self.document valueForKey:@"isPreviewReady"] boolValue];
    }];
    XCTAssertEqualObjects([self evaluate:@"document.images[0].naturalWidth"], @1);
    NSURL *notes = [self.directory URLByAppendingPathComponent:@"notes" isDirectory:YES];
    XCTAssertTrue([NSFileManager.defaultManager createDirectoryAtURL:notes
        withIntermediateDirectories:NO attributes:nil error:NULL]);
    [self.document close];
    [self openMarkdown:@"test" atURL:[notes URLByAppendingPathComponent:@"main.md"]];
    editor = [self.document valueForKey:@"editor"];
    editor.selectedRange = NSMakeRange(0, editor.string.length);
    XCTAssertTrue([self insertImageURLs:@[first]]);
    XCTAssertEqualObjects(editor.string, link);
    XCTAssertFalse([editor.string containsString:self.directory.path]);
    [editor breakUndoCoalescing];
    [editor.undoManager undo];
    XCTAssertEqualObjects(editor.string, @"test");
}

- (void)testDropRejectsNonImagesAndReadOnlyEditorWithoutPartialEdits
{
    [self openMarkdown:@"原文"];
    NSURL *bad = [self.directory URLByAppendingPathComponent:@"invalid.png"];
    NSURL *valid = [self.directory URLByAppendingPathComponent:@"valid.png"];
    NSURL *text = [self.directory URLByAppendingPathComponent:@"test.txt"];
    XCTAssertTrue([self.png writeToURL:valid atomically:YES]);
    for (NSURL *url in @[bad, text])
        XCTAssertTrue([@"plain" writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    NSTextView *editor = [self.document valueForKey:@"editor"];
    editor.selectedRange = NSMakeRange(0, 2);
    XCTAssertFalse(([self insertImageURLs:@[valid, bad]]));
    XCTAssertFalse([self insertImageURLs:@[text]]);
    XCTAssertFalse(([self insertImageURLs:@[valid, text]]));
    XCTAssertFalse([self insertImageURLs:@[[self.directory URLByAppendingPathComponent:@"missing.png"]]]);
    editor.editable = NO;
    XCTAssertFalse([self insertImageURLs:@[valid]]);
    XCTAssertEqualObjects(editor.string, @"原文");
}

- (void)testRelativeImageInReadOnlyDirectory
{
    NSURL *doc = [self.directory URLByAppendingPathComponent:@"文档 名.md"];
    NSString *markdown = @"![图片](image%20name.png)\n\n![子目录](assets/small.png)\n";
    XCTAssertTrue([markdown writeToURL:doc atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    NSURL *picture = [self.directory URLByAppendingPathComponent:@"image name.png"];
    XCTAssertTrue([self.png writeToURL:picture atomically:YES]);
    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *assets = [self.directory URLByAppendingPathComponent:@"assets" isDirectory:YES];
    XCTAssertTrue([files createDirectoryAtURL:assets withIntermediateDirectories:NO
                                  attributes:nil error:NULL]);
    XCTAssertTrue([self.png writeToURL:[assets URLByAppendingPathComponent:@"small.png"]
                            atomically:YES]);
    XCTAssertTrue([files setAttributes:@{NSFilePosixPermissions:@0555}
                          ofItemAtPath:self.directory.path error:NULL]);
    @try
    {
        self.document.fileURL = doc;
        [self openMarkdown:markdown];
        XCTAssertEqualObjects([self evaluate:@"document.images[0].naturalWidth"], @1);
        XCTAssertEqualObjects([self evaluate:@"document.images[1].naturalWidth"], @1);
        XCTAssertEqual([files contentsOfDirectoryAtPath:self.directory.path error:NULL].count, 3u);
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

- (void)testQuoteIndentAndTabUseOneReplacement
{
    [self openMarkdown:@"> 中文> "];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    for (NSArray *example in @[
        @[@"> 中文> ", @4, @"> 中文\n> "],
        @[@"> 中文> 右侧", @4, @"> 中文\n> 右侧"],
        @[@"> > foo", @7, @"> > foo\n> > "],
        @[@"前文\n> 内容\n后文", @7, @"前文\n> 内容\n> \n后文"],
        @[@"> foo", @0, @"\n> foo"],
        @[@"    代码", @6, @"    代码\n    "],
        @[@"  abcd", @4, @"  ab\n  cd"],
        @[@"ab", @2, @"ab  ", @"tab"],
    ])
    {
        editor.string = example[0];
        editor.selectedRange = NSMakeRange([example[1] unsignedIntegerValue], 0);
        [editor breakUndoCoalescing];
        [editor doCommandBySelector:example.count == 4 ? @selector(insertTab:) : @selector(insertNewline:)];
        XCTAssertEqualObjects(editor.string, example[2], @"%@", example);
        [editor breakUndoCoalescing];
        XCTAssertTrue(editor.undoManager.canUndo);
        [editor.undoManager undo];
        XCTAssertEqualObjects(editor.string, example[0], @"%@", example);
    }
}

- (void)testReturnAndUndoInDocumentEditor
{
    [self openMarkdown:@"- [X] 已完成"];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    editor.selectedRange = NSMakeRange(editor.string.length, 0);
    [editor doCommandBySelector:@selector(insertNewline:)];
    XCTAssertEqualObjects(editor.string, @"- [X] 已完成\n- [ ] ");
    [self waitUntil:^BOOL{
        return [self.document.html componentsSeparatedByString:@"task-list-item"].count == 3 &&
               [[self.document valueForKey:@"isPreviewReady"] boolValue];
    }];
    XCTAssertEqualObjects([self evaluate:@"[...document.querySelectorAll('input')].map(i=>i.checked)"],
                          (@[@YES, @NO]));
    [editor breakUndoCoalescing];
    XCTAssertTrue(editor.undoManager.canUndo);
    [editor.undoManager undo];
    XCTAssertEqualObjects(editor.string, @"- [X] 已完成");
    MPPreferences.sharedInstance.editorInsertPrefixInBlock = NO;
    editor.selectedRange = NSMakeRange(editor.string.length, 0);
    [editor doCommandBySelector:@selector(insertNewline:)];
    XCTAssertEqualObjects(editor.string, @"- [X] 已完成\n");
}

- (void)testOutlineMatchesRenderedHeadingsAndKeepsLiteralTitles
{
    MPPreferences.sharedInstance.htmlRendersTOC = YES;
    [self openMarkdown:@"[TOC]\n\n### $1 & `item`\n\n###### [链接](https://example.com)\n\n"
        @"Overview\n========\n\n> ## Quote[^1]\n\n## Last\n\n[^1]: footnote\n\n"
        @"Text [toc] here\n\n```md\n[TOC]\n```\n"];
    XCTAssertEqualObjects([self evaluate:@"Array.from(document.querySelectorAll('ul.toc a'),"
        @" a => [a.hash, a.textContent])"], (@[
            @[@"#toc_0", @"$1 & item"], @[@"#toc_1", @"链接"],
            @[@"#toc_2", @"Overview"], @[@"#toc_3", @"Quote"], @[@"#toc_4", @"Last"]]));
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('#fnref1').length"], @1);
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('ul.toc li').length"], @5);
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('pre code').textContent"], @"[TOC]");
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('h6 a').href"], @"https://example.com/");
    XCTAssertTrue([self.document.html containsString:@"Text [toc] here"]);
    MPRenderer *renderer = [self.document valueForKey:@"renderer"];
    NSString *exported = [renderer HTMLForExportWithStyles:NO highlighting:NO];
    XCTAssertTrue([exported containsString:@"href=\"#toc_0\">$1 &amp; <code>item</code>"]);
    XCTAssertTrue([exported containsString:@"href=\"#toc_4\">Last</a>"]);
}

- (void)testOutlineIsOptionalAndKeepsNestedContent
{
    NSString *quote = [@"> " stringByPaddingToLength:80 withString:@"> " startingAtIndex:0];
    NSString *source = [NSString stringWithFormat:@"[toc]\n\n# Title\n\n%@Nested text\n", quote];
    [self openMarkdown:source];
    XCTAssertTrue([self.document.html containsString:@"[toc]"]);
    XCTAssertFalse([self.document.html containsString:@"<ul class=\"toc\">"]);
    XCTAssertTrue([self.document.html containsString:@"Nested text"]);
    MPPreferences.sharedInstance.htmlRendersTOC = YES;
    [self waitUntil:^BOOL{ return [self.document.html containsString:@"<ul class=\"toc\">"]; }];
    XCTAssertTrue([self.document.html containsString:@"Nested text"]);
}

- (void)testProgrammaticInputRefreshesPreviewAndInvalidUTF8KeepsText
{
    [self openMarkdown:@"loading"];
    self.document.markdown = @"# From pipe";
    [self waitForContent:@"From pipe"];
    NSError *error = nil;
    XCTAssertFalse([self.document readFromData:[NSData dataWithBytes:"\xff" length:1]
                                       ofType:self.document.fileType error:&error]);
    XCTAssertEqual(error.code, NSFileReadInapplicableStringEncodingError);
    XCTAssertEqualObjects(self.document.markdown, @"# From pipe");
}

- (void)testTaskCheckboxesAndOrdinaryBrackets
{
    [self openMarkdown:@"- [x] Done\n- [ ] Pending\n- [X] Done Again\n- [x]literal\n- Plain\n"
                       @"\n1. [ ] First\n\n2. [x] Second\n"];
    XCTAssertEqualObjects([self evaluate:@"[...document.querySelectorAll('li input')].map(i=>i.checked)"],
                          (@[@YES, @NO, @YES, @NO, @YES]));
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('li input:disabled').length"], @5);
    XCTAssertTrue([[self evaluate:@"document.body.innerText"] containsString:@"[x]literal"]);
    MPRenderer *renderer = [self.document valueForKey:@"renderer"];
    NSString *html = [renderer HTMLForExportWithStyles:NO highlighting:NO];
    XCTAssertTrue([html containsString:@"<input type=\"checkbox\" disabled checked>"]);
    XCTAssertFalse([html containsString:@"<script"]);
    MPPreferences.sharedInstance.htmlTaskList = NO;
    [self waitUntil:^BOOL{
        return ![self.document.html containsString:@"type=\"checkbox\""] &&
            [[self.document valueForKey:@"isPreviewReady"] boolValue];
    }];
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('input').length"], @0);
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

- (void)testAbsoluteImageReferenceSurvivesChangeOfDocumentFolder
{
    NSURL *notes = [self.directory URLByAppendingPathComponent:@"notes" isDirectory:YES];
    XCTAssertTrue([NSFileManager.defaultManager createDirectoryAtURL:notes
        withIntermediateDirectories:NO attributes:nil error:NULL]);
    self.document.fileURL = [notes URLByAppendingPathComponent:@"main.md"];
    NSURL *pictures = [self.directory URLByAppendingPathComponent:@"images" isDirectory:YES];
    XCTAssertTrue([NSFileManager.defaultManager createDirectoryAtURL:pictures
        withIntermediateDirectories:NO attributes:nil error:NULL]);
    NSURL *picture = [pictures URLByAppendingPathComponent:
        [NSUUID.UUID.UUIDString stringByAppendingString:@" 中文.png"]];
    XCTAssertTrue([self.png writeToURL:picture atomically:YES]);
    NSString *markdown = [NSString stringWithFormat:@"![图](%@)", picture.absoluteString];
    [self openMarkdown:markdown];
    // WebKit 可能拒绝访问目录外的文件。原链接与替代文字必须保留。
    XCTAssertEqualObjects([self evaluate:@"document.images[0].src"], picture.absoluteString);
    XCTAssertEqualObjects([self evaluate:@"document.images[0].alt"], @"图");
    self.document.fileURL = [pictures URLByAppendingPathComponent:@"main.md"];
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"isPreviewReady"] boolValue];
    }];
    XCTAssertEqualObjects([self evaluate:@"document.images[0].naturalWidth"], @1);
    XCTAssertEqualObjects(self.document.markdown, markdown);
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

- (void)testSmartHomeAfterEmojiAndCombinedCharacters
{
    NSString *line = @"  最后一行";
    NSString *markdown = [@"👨‍👩‍👧‍👦 📒 👋🏽 e\u0301\n" stringByAppendingString:line];
    [self openMarkdown:markdown];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    editor.selectedRange = NSMakeRange(markdown.length, 0);
    [editor doCommandBySelector:@selector(moveToLeftEndOfLine:)];
    XCTAssertEqual(editor.selectedRange.location, [markdown rangeOfString:line].location + 2);
    [editor doCommandBySelector:@selector(moveToLeftEndOfLine:)];
    XCTAssertEqual(editor.selectedRange.location, [markdown rangeOfString:line].location);
}

- (void)testScrollPastEndDoesNotGrowEveryTimeTheEditorLaysOut
{
    MPPreferences.sharedInstance.editorScrollsPastEnd = YES;
    NSMutableString *source = [NSMutableString string];
    for (int i = 0; i < 80; i++)
        [source appendString:@"中英文字 👨‍👩‍👧‍👦 📒 👋🏽 e\u0301\n"];
    [source appendString:@"\n\n\n"];
    [self openMarkdown:source];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    [editor didChangeText];
    CGFloat height = NSHeight(editor.frame);
    for (int i = 0; i < 4; i++)
        [editor didChangeText];
    XCTAssertEqualWithAccuracy(NSHeight(editor.frame), height, 1);
    CGFloat blank = NSHeight(editor.frame) - NSHeight(editor.contentRect);
    XCTAssertGreaterThan(blank, 0);
    XCTAssertLessThan(blank, NSHeight(editor.enclosingScrollView.contentView.bounds));
    [self edit:@"资料📒"];
    [self waitForContent:@"资料📒"];
    XCTAssertLessThanOrEqual(NSHeight(editor.frame), NSHeight(editor.enclosingScrollView.contentView.bounds) + 1);
}

- (void)testScrollPastEndTracksTextWrappingAndToggles
{
    NSMutableString *source = [NSMutableString string];
    for (int i = 0; i < 75; i++)
        [source appendFormat:@"第 %d 段：这是需要自动换行的测试段落。Markdown documents wrap at the edge of the editor.\n", i];
    [self openMarkdown:source];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    MPPreferences *prefs = MPPreferences.sharedInstance;
    for (int i = 0; i < 2; i++)
    {
        prefs.editorScrollsPastEnd = YES;
        [self waitUntil:^BOOL{ return NSHeight(editor.frame) > NSHeight(editor.contentRect); }];
        if (!i)
            [self.document setEditorOneQuarter:nil];
        else
            [self.document setEditorThreeQuarters:nil];
        [self.document.windowForSheet.contentView layoutSubtreeIfNeeded];
        prefs.editorBaseFont = [NSFont monospacedSystemFontOfSize:i ? 16 : 19
                                                           weight:NSFontWeightRegular];
        [editor.layoutManager ensureLayoutForTextContainer:editor.textContainer];
        CGFloat actual = NSHeight([editor.layoutManager usedRectForTextContainer:editor.textContainer])
            + editor.textContainerInset.height * 2;
        CGFloat visible = NSHeight(editor.enclosingScrollView.contentView.bounds);
        XCTAssertEqualWithAccuracy(NSHeight(editor.contentRect), actual, 1);
        XCTAssertGreaterThan(NSHeight(editor.frame), actual);
        XCTAssertLessThan(NSHeight(editor.frame), actual + visible);
        prefs.editorScrollsPastEnd = NO;
        XCTAssertEqualWithAccuracy(NSHeight(editor.frame), actual, 1);
    }
}

- (void)testScrollOffsetsRespectFrontMatterAndFencedCodeSetting
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    prefs.htmlDetectFrontMatter = YES;
    [self openMarkdown:@"---\r\ntitle: 中文📒\r\n# YAML\r\n---\r\n\r\n"
                        @"标题📒\r\n===\r\n\r\n```sh\r\n# Inside\r\n```\r\n\r\n## End"];
    MPRenderer *renderer = [self.document valueForKey:@"renderer"];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    NSMutableIndexSet *expected = [NSMutableIndexSet indexSet];
    [expected addIndex:[editor.string rangeOfString:@"标题"].location];
    [expected addIndex:[editor.string rangeOfString:@"## End"].location];
    XCTAssertEqualObjects(renderer.scrollReferenceOffsets, expected);
    prefs.extensionFencedCode = NO;
    [expected addIndex:[editor.string rangeOfString:@"# Inside"].location];
    [self waitUntil:^BOOL{
        return [renderer.scrollReferenceOffsets isEqual:expected];
    }];
}

- (void)testScrollReferencesIgnoreCodeAndInlineImages
{
    NSMutableString *source = [NSMutableString string];
    for (int i = 0; i < 30; i++)
    {
        [source appendFormat:@"# 标题 %d\n\n", i];
        [source appendString:@"```sh\n# comment\n# second\n![](unused)\n```\n\n"];
        [source appendString:@"~~~text\n# example\n~~~\n\n中文说明\n========\n\n"];
        [source appendString:@"行内 ![图标](missing.png) 文字\n\n![独立图片](missing.png)\n\n"];
        [source appendString:@"再次说明\n------\n\n"];
    }
    [self openMarkdown:source];
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"webViewHeaderLocations"] count] > 0;
    }];
    NSArray *editorLocations = [self.document valueForKey:@"editorHeaderLocations"];
    NSArray *previewLocations = [self.document valueForKey:@"webViewHeaderLocations"];
    XCTAssertEqual(editorLocations.count, 120u);
    XCTAssertEqual(previewLocations.count, 120u);
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('h1, h2').length"], @90);
    [self checkScrollingFromTopToBottom];
    XCTAssertTrue(editorLocations == [self.document valueForKey:@"editorHeaderLocations"]);
}

- (void)checkScrollingFromTopToBottom
{
    NSTextView *editor = [self.document valueForKey:@"editor"];
    NSClipView *clip = editor.enclosingScrollView.contentView;
    CGFloat maxOffset = NSHeight(editor.bounds) - NSHeight(clip.bounds);
    XCTAssertGreaterThan(maxOffset, 0);
    CGFloat lastY = 0;
    for (NSUInteger i = 0; i <= 24; i++)
    {
        [editor scrollPoint:NSMakePoint(0, maxOffset * i / 24)];
        CGFloat y = [[self evaluate:@"scrollY"] doubleValue];
        XCTAssertGreaterThanOrEqual(y + 1, lastY, @"step %lu", (unsigned long)i);
        lastY = y;
    }
    CGFloat maximum = [[self evaluate:@"document.documentElement.scrollHeight - innerHeight"] doubleValue];
    XCTAssertGreaterThan(maximum, 100);
    XCTAssertEqualWithAccuracy(lastY, maximum, 3);
}

- (void)testScrollWithDifferentNumberOfReferencePoints
{
    NSMutableString *source = [NSMutableString stringWithString:@"# First\n\n正文\n\n"];
    for (int i = 0; i < 35; i++)
    {
        [source appendFormat:@"## 文档第 %d 节\n\n正文\n\n", i];
        [source appendString:@"<h3>补充 HTML 标题</h3>\n\n正文\n\n"];
    }
    [self openMarkdown:source];
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"cachedPreviewContentHeight"] doubleValue] > 0;
    }];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    CGFloat range = NSHeight(editor.bounds) - NSHeight(editor.enclosingScrollView.contentView.bounds);
    [editor scrollPoint:NSMakePoint(0, range / 2)];
    CGFloat maximum = [[self evaluate:@"document.documentElement.scrollHeight - innerHeight"] doubleValue];
    XCTAssertEqualWithAccuracy([[self evaluate:@"scrollY"] doubleValue], maximum / 2, 3);
    [self checkScrollingFromTopToBottom];
}

- (void)testScrollRefreshesOnResizeAndZoom
{
    NSMutableString *source = [NSMutableString string];
    for (int i = 0; i < 80; i++)
        [source appendFormat:@"# 第 %d 节\n\n%@\n\n", i,
            [@"中文 English " stringByPaddingToLength:140 withString:@"测试段落 " startingAtIndex:0]];
    [self openMarkdown:source];
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"webViewHeaderLocations"] count] == 80;
    }];
    CGFloat initial = [[self.document valueForKey:@"cachedPreviewContentHeight"] doubleValue];
    [self.document setEditorThreeQuarters:nil];
    [self.document.windowForSheet.contentView layoutSubtreeIfNeeded];
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"cachedPreviewContentHeight"] doubleValue] > initial &&
            [[self.document valueForKey:@"webViewHeaderLocations"] count] == 80;
    }];
    MPPreferences *prefs = MPPreferences.sharedInstance;
    prefs.editorBaseFont = [NSFont monospacedSystemFontOfSize:21 weight:NSFontWeightRegular];
    prefs.previewZoomRelativeToBaseFontSize = YES;
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"webViewHeaderLocations"] count] == 80 &&
            [[self.document valueForKey:@"cachedPreviewVisibleHeight"] doubleValue] <
                NSHeight(self.preview.bounds) * .8;
    }];
    XCTAssertEqualWithAccuracy([[self.document valueForKey:@"cachedPreviewContentHeight"] doubleValue],
        [[self evaluate:@"document.documentElement.scrollHeight"] doubleValue], 1);
    [self checkScrollingFromTopToBottom];
}

- (void)testIndependentScrollingSurvivesEditAndResumes
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    prefs.editorSyncScrolling = NO;
    NSMutableString *source = [NSMutableString string];
    for (int i = 0; i < 80; i++)
        [source appendFormat:@"# 标题%d\n\n正文\n\n", i];
    [self openMarkdown:source];
    [self evaluate:@"window.scrollTo(0, 1000)"];
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"lastPreviewScrollTop"] doubleValue] >= 999;
    }];
    [self edit:[source stringByAppendingString:@"Edited end"]];
    [self waitForContent:@"Edited end"];
    XCTAssertEqualWithAccuracy([[self evaluate:@"window.scrollY"] doubleValue], 1000, 1);
    XCTAssertNil([self.document valueForKey:@"webViewHeaderLocations"]);
    prefs.editorSyncScrolling = YES;
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"webViewHeaderLocations"] count] == 80;
    }];
    [self checkScrollingFromTopToBottom];

    prefs.markdownManualRender = YES;
    [self edit:@"short"];
    [self waitUntil:^BOOL{
        return [[self.document valueForKey:@"webViewHeaderLocations"] count] == 80 &&
            [[self.document valueForKey:@"editorHeaderLocations"] count] == 0;
    }];
    prefs.markdownManualRender = NO;
    [self waitForContent:@"short"];
    XCTAssertEqualObjects([self evaluate:@"window.scrollY"], @0);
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

- (void)test31AppearanceSwitchesAndPreservesCustomThemes
{
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud setObject:@"system" forKey:@"appearanceMode"];
    NSAppearance *saved = NSApp.appearance;
    MPDocument *other = [MPDocument new];
    @try
    {
        NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
        [self openMarkdown:@"# Light"];
        MPEditorView *editor = [self.document valueForKey:@"editor"];
        editor.selectedRange = NSMakeRange(2,3);
        other.markdown = @"# Other";
        [other makeWindowControllers];
        XCTAssertNotNil(other.windowControllers.firstObject.window);
        [self waitUntil:^BOOL{ return [[other valueForKey:@"isPreviewReady"] boolValue]; }];
        XCTAssertEqualObjects([self.document valueForKey:@"activeEditorTheme"],@"Mou Paper+");
        NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        [self waitUntil:^BOOL{
            return [[self.document valueForKey:@"activeEditorTheme"] isEqual:@"Tomorrow+"];
        }];
        XCTAssertEqualObjects([MPThemes current:1],@"Clearness Dark");
        [self waitUntil:^BOOL{
            return [[other valueForKey:@"activeEditorTheme"] isEqual:@"Tomorrow+"] &&
                [[self.document valueForKey:@"isPreviewReady"] boolValue] &&
                [[self evaluate:@"getComputedStyle(document.body).backgroundColor"] isEqual:@"rgb(40, 42, 54)"];
        }];
        XCTAssertTrue(NSEqualRanges(editor.selectedRange,NSMakeRange(2,3)));
        NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
        [self waitUntil:^BOOL{ return [[other valueForKey:@"activeEditorTheme"] isEqual:@"Mou Paper+"]; }];
        NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        [ud setObject:@"Mou Night" forKey:@"dark.editorStyleName"];
        [self waitUntil:^BOOL{
            return [[self.document valueForKey:@"activeEditorTheme"] isEqual:@"Mou Night"];
        }];
        [ud setObject:@"custom" forKey:@"appearanceMode"];
        [self waitUntil:^BOOL{
            return [[self.document valueForKey:@"activeEditorTheme"] isEqual:@"Writer"];
        }];
        XCTAssertEqualObjects([MPThemes current:1],@"GitHub2");
        NSArray *names = [MPThemes highlightingNames];
        XCTAssertTrue([names containsObject:@"One-Dark"]);
        XCTAssertEqual(names.count,[NSSet setWithArray:names].count);
        for (NSString *name in names) XCTAssertFalse([name.lowercaseString hasSuffix:@".min"]);
    }
    @finally { [other close]; NSApp.appearance = saved; }
}

- (void)test31SettingsRoundTripAndInvalidImport
{
    NSWindowController *settings = [(id)NSApp.delegate valueForKey:@"preferencesWindowController"];
    XCTAssertNotNil(settings.window.contentView);
    [settings.window.contentView layoutSubtreeIfNeeded];
    XCTAssertGreaterThan(settings.window.contentView.frame.size.width,700);
    NSMenu *appMenu = NSApp.mainMenu.itemArray.firstObject.submenu;
    XCTAssertNotEqual([appMenu indexOfItemWithTarget:NSApp.delegate andAction:NSSelectorFromString(@"showAboutPanel:")],-1);
    MPPreferences.sharedInstance.pastedImageLocation = MPPastedImageLocationAssets;
    NSError *error = nil;
    NSData *data = [MPSettings exportDataAndReturnError:&error];
    XCTAssertNil(error);
    XCTAssertNotNil(data);
    NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:data options:0 format:nil error:nil];
    NSDictionary *values = plist[@"settings"];
    XCTAssertNotNil(values[@"editorBaseFontInfo"]);
    XCTAssertEqualObjects(values[@"pastedImageLocation"],@(MPPastedImageLocationAssets));
    XCTAssertNil(values[@"automaticUpdates"]);
    MPPreferences.sharedInstance.pastedImageLocation = MPPastedImageLocationDocument;
    XCTAssertNil(values[@"htmlDefaultDirectoryUrl"]);
    XCTAssertNil(values[@"filesToOpen"]);
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud setBool:YES forKey:@"editorLineNumbers"];
    XCTAssertTrue([MPSettings importData:data error:&error]);
    XCTAssertEqual(MPPreferences.sharedInstance.pastedImageLocation,MPPastedImageLocationAssets);
    XCTAssertFalse([ud boolForKey:@"editorLineNumbers"]);
    for (NSDictionary *invalid in @[@{@"appearanceMode":@"wrong"},@{@"openLayout":@10},@{@"openLayout":@YES},
                                    @{@"pastedImageLocation":@3},@{@"editorMaximumWidth":@(-1)},@{@"editorBaseFontInfo":@{}},
                                    @{@"editorStyleName":@"../test"},@{@"wrapCode":@"YES"}])
    {
        NSMutableDictionary *options = [invalid mutableCopy];
        options[@"editorLineNumbers"] = @YES;
        NSData *bad = [NSPropertyListSerialization dataWithPropertyList:
            @{@"MacDown+":@1,@"settings":options} format:NSPropertyListXMLFormat_v1_0 options:0 error:nil];
        XCTAssertFalse([MPSettings importData:bad error:&error]);
        XCTAssertNotNil(error);
        XCTAssertFalse([ud boolForKey:@"editorLineNumbers"]);
    }
}

- (void)testLineRulerDoesNotPaintOverEditor
{
    [self openMarkdown:@"# Heading\nBody"];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"editorLineNumbers"];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    [editor updateMarkers];
    [editor.enclosingScrollView layoutSubtreeIfNeeded];
    NSRulerView *ruler = editor.enclosingScrollView.verticalRulerView;
    XCTAssertGreaterThan(NSWidth(ruler.bounds), 0);
    NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL pixelsWide:200 pixelsHigh:64
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
        colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
    // During a full redraw the dirty rect can include text beyond the ruler.
    NSRect dirty = NSMakeRect(0, 0, 200, 64);
    NSRectFillUsingOperation(dirty, NSCompositingOperationClear);
    [ruler drawHashMarksAndLabelsInRect:dirty];
    [NSGraphicsContext restoreGraphicsState];
    XCTAssertGreaterThan([bitmap colorAtX:4 y:32].alphaComponent, 0);
    XCTAssertEqual([bitmap colorAtX:150 y:32].alphaComponent, 0);
}

- (void)test31LineNumbersMarkersAndZoom
{
    [self openMarkdown:@"一😀\r\n\tTwo\nThree\n"];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    XCTAssertEqual(editor.sourceLines.count,4u);
    XCTAssertFalse([editor goToLine:0]);
    XCTAssertFalse([editor goToLine:5]);
    XCTAssertTrue([editor goToLine:2]);
    XCTAssertEqual(editor.selectedRange.location,5u);
    XCTAssertTrue([editor goToLine:4]);
    XCTAssertEqual(editor.selectedRange.location,editor.string.length);
    [self.document toggleLineNumbers:nil];
    [self.document toggleInvisibles:nil];
    XCTAssertTrue(editor.enclosingScrollView.rulersVisible);
    XCTAssertTrue([[editor valueForKey:@"showWhitespace"] boolValue]);
    [editor insertText:@"last\n" replacementRange:editor.selectedRange];
    XCTAssertEqual(editor.sourceLines.count,5u);
    [editor.undoManager undo];
    XCTAssertEqual(editor.sourceLines.count,4u);
    [self.document zoomDocumentIn:nil];
    XCTAssertEqualWithAccuracy(self.preview.pageZoom,1.1,0.001);
    [self.document zoomDocumentActual:nil];
    XCTAssertEqualWithAccuracy(self.preview.pageZoom,1.0,0.001);
    [self.document toggleLineNumbers:nil];
    XCTAssertFalse(editor.enclosingScrollView.rulersVisible);
}

- (void)test31ClipboardImages
{
    NSURL *url = [self.directory URLByAppendingPathComponent:@"Notes.md"];
    [self openMarkdown:@"" atURL:url];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
    [board setData:[NSImage imageNamed:NSImageNameFolder].TIFFRepresentation forType:NSPasteboardTypeTIFF];
    XCTAssertTrue([editor pasteImageFromPasteboard:board]);
    XCTAssertTrue([editor.string hasPrefix:@"![](image-"]);
    NSString *name = [editor.string substringWithRange:NSMakeRange(4,editor.string.length-5)];
    XCTAssertNotNil([[NSImage alloc] initWithContentsOfURL:[self.directory URLByAppendingPathComponent:name]]);
    [self waitUntil:^BOOL{
        return [self.document.html containsString:name] && [[self.document valueForKey:@"isPreviewReady"] boolValue];
    }];
    XCTAssertTrue([[self evaluate:@"document.images[0].naturalWidth > 0"] boolValue]);
    [editor.undoManager undo];
    XCTAssertEqualObjects(editor.string,@"");
    MPEditorView *scratch = [[MPEditorView alloc] initWithFrame:NSMakeRect(0,0,300,300)];
    XCTAssertTrue([scratch pasteImageFromPasteboard:board]);
    XCTAssertTrue([scratch.string hasPrefix:@"![](data:image/png;base64,"]);
    [board setString:@"text" forType:NSPasteboardTypeString];
    XCTAssertFalse([editor pasteImageFromPasteboard:board]);
    [board releaseGlobally];
}

- (void)test31PasteIntoAssetsAndCache
{
    [self openMarkdown:@"" atURL:[self.directory URLByAppendingPathComponent:@"图片 (1).md"]];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
    [board setData:[NSImage imageNamed:NSImageNameFolder].TIFFRepresentation forType:NSPasteboardTypeTIFF];
    NSMutableArray *cleanup = [NSMutableArray array];
    @try {
        for (NSNumber *option in @[@(MPPastedImageLocationAssets), @(MPPastedImageLocationAssets),
                                   @(MPPastedImageLocationCache)])
        {
            MPPreferences.sharedInstance.pastedImageLocation = option.integerValue;
            XCTAssertTrue([editor pasteImageFromPasteboard:board]);
            BOOL cache = option.integerValue == MPPastedImageLocationCache;
            XCTAssertTrue([editor.string hasPrefix:cache ? @"![](file:///" : @"![](.assets/image-"]);
            NSString *reference = [editor.string substringWithRange:NSMakeRange(4,editor.string.length-5)];
            NSURL *file = [NSURL URLWithString:reference relativeToURL:self.directory].absoluteURL;
            if (cache)
            {
                NSString *base = NSSearchPathForDirectoriesInDomains(NSCachesDirectory,NSUserDomainMask,YES).firstObject;
                XCTAssertTrue([file.path hasPrefix:[base stringByAppendingString:@"/"]]);
                XCTAssertEqualObjects(file.URLByDeletingLastPathComponent.lastPathComponent,@"PastedImages");
                [cleanup addObject:file];
            }
            XCTAssertNotNil([[NSImage alloc] initWithContentsOfURL:file]);
            [self waitUntil:^BOOL{
                return [self.document.html containsString:file.lastPathComponent] &&
                    [[self.document valueForKey:@"isPreviewReady"] boolValue];
            }];
            XCTAssertTrue([[self evaluate:@"document.images[0]?.naturalWidth > 0"] boolValue],
                          @"%@",[self evaluate:@"document.images[0]?.outerHTML"]);
            [editor.undoManager undo];
            XCTAssertEqualObjects(editor.string,@"");
            XCTAssertTrue([file checkResourceIsReachableAndReturnError:nil]);
        }
        NSArray *assets = [NSFileManager.defaultManager contentsOfDirectoryAtPath:
            [self.directory.path stringByAppendingPathComponent:@".assets"] error:nil];
        XCTAssertEqual(assets.count,2);
    } @finally {
        [board releaseGlobally];
        for (NSURL *url in cleanup) [NSFileManager.defaultManager removeItemAtURL:url error:nil];
    }
}

- (void)test31PastedImageWithoutDocumentFolder
{
    MPPreferences.sharedInstance.pastedImageLocation = MPPastedImageLocationCache;
    [self openMarkdown:@""];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
    [board setData:[NSImage imageNamed:NSImageNameFolder].TIFFRepresentation forType:NSPasteboardTypeTIFF];
    NSURL *file = nil;
    @try {
        XCTAssertTrue([editor pasteImageFromPasteboard:board]);
        XCTAssertTrue([editor.string hasPrefix:@"![](file:///"]);
        file = [NSURL URLWithString:[editor.string substringWithRange:NSMakeRange(4,editor.string.length-5)]];
        XCTAssertEqualObjects(file.URLByDeletingLastPathComponent.lastPathComponent,@"PastedImages");
        [self waitUntil:^BOOL{
            return [self.document.html containsString:file.lastPathComponent] &&
                [[self.document valueForKey:@"isPreviewReady"] boolValue];
        }];
        XCTAssertTrue([[self evaluate:@"document.images[0]?.naturalWidth > 0"] boolValue],
                      @"%@",[self evaluate:@"document.images[0]?.outerHTML"]);
        XCTAssertTrue([[self evaluate:@"document.images[0].src.startsWith('data:image/png;')"] boolValue]);
        XCTAssertTrue([NSFileManager.defaultManager removeItemAtURL:file error:nil]);
        NSString *link = editor.string;
        self.document.markdown = [link stringByAppendingString:@"\n\nCache cleared"];
        [self waitUntil:^BOOL{
            return [self.document.html containsString:@"Cache cleared"] &&
                [[self.document valueForKey:@"isPreviewReady"] boolValue] &&
                [[self evaluate:@"document.body.innerText.includes('Cache cleared')"] boolValue];
        }];
        XCTAssertEqualObjects([self evaluate:@"document.images[0].src"],file.absoluteString);
        XCTAssertTrue([editor.string hasPrefix:link]);
        self.document.markdown = @"";
        MPPreferences.sharedInstance.pastedImageLocation = MPPastedImageLocationAssets;
        XCTAssertTrue([editor pasteImageFromPasteboard:board]);
        XCTAssertTrue([editor.string hasPrefix:@"![](data:image/png;base64,"]);
    } @finally {
        [board releaseGlobally];
        if (file) [NSFileManager.defaultManager removeItemAtURL:file error:nil];
    }
}

- (void)test31AssetsFolderConflicts
{
    MPPreferences.sharedInstance.pastedImageLocation = MPPastedImageLocationAssets;
    MPEditorView *editor = [[MPEditorView alloc] initWithFrame:NSMakeRect(0,0,300,300)];
    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *assets = [self.directory URLByAppendingPathComponent:@".assets"];
    NSData *existing = [@"preserve" dataUsingEncoding:NSUTF8StringEncoding];
    NSError *error = nil;
    XCTAssertTrue([existing writeToURL:assets atomically:YES]);
    XCTAssertNil([editor savePastedPNG:existing inFolder:self.directory error:&error]);
    XCTAssertNotNil(error);
    XCTAssertEqualObjects([NSData dataWithContentsOfURL:assets],existing);
    XCTAssertTrue([files removeItemAtURL:assets error:nil]);
    XCTAssertTrue([files createSymbolicLinkAtURL:assets withDestinationURL:self.directory error:nil]);
    error = nil;
    XCTAssertNil([editor savePastedPNG:existing inFolder:self.directory error:&error]);
    XCTAssertNotNil(error);
    XCTAssertEqualObjects([files contentsOfDirectoryAtPath:self.directory.path error:nil],(@[@".assets"]));
}

- (void)testBackspaceSelectionAndIndentation
{
    [self openMarkdown:@"Edit"];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    for (NSArray *item in @[@[@"()abc", @1, @3, @"(c"], @[@"()abc", @1, @0, @"abc"],
        @[@"ab  cd", @4, @0, @"ab cd"], @[@"前文  后文", @4, @0, @"前文 后文"],
        @[@"    cd", @4, @0, @"cd"], @[@"a\n    b", @6, @0, @"a\nb"]])
    {
        editor.string = item[0];
        editor.selectedRange = NSMakeRange([item[1] unsignedIntegerValue], [item[2] unsignedIntegerValue]);
        [editor breakUndoCoalescing];
        [editor doCommandBySelector:@selector(deleteBackward:)];
        XCTAssertEqualObjects(editor.string, item[3]);
        [editor breakUndoCoalescing];
        [editor.undoManager undo];
        XCTAssertEqualObjects(editor.string, item[0]);
    }
}

- (void)testNewDocumentSuggestedNameWithNonDictionaryMetadata
{
    [self openMarkdown:@"# Body"];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    for (NSString *front in @[@"Notes", @"- One\n- Two", @"invalid: [", @"# Comment\ntags: []", @"title: [One, Two]", @"title: Report"])
    {
        editor.string = [NSString stringWithFormat:@"---\n%@\n---\n\n# Body", front];
        NSSavePanel *panel = [NSSavePanel savePanel];
        XCTAssertTrue([self.document prepareSavePanel:panel]);
        XCTAssertEqualObjects(panel.nameFieldStringValue, [front hasSuffix:@"Report"] ? @"Report.md" : @"Body.md");
    }
}

- (void)testEditorCopiesBothPlainTextAndMarkdown
{
    [self openMarkdown:@"# Notes\n\n**中文📕**"];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    NSString *selection = @"**中文📕**";
    editor.selectedRange = [editor.string rangeOfString:selection];
    NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
    @try {
        XCTAssertTrue([editor writeSelectionToPasteboard:board types:editor.writablePasteboardTypes]);
        XCTAssertEqualObjects([board stringForType:NSPasteboardTypeString], selection);
        XCTAssertEqualObjects([board stringForType:@"net.daringfireball.markdown"], selection);
    } @finally { [board releaseGlobally]; }
}

- (void)testLongLinksWrapWithoutWrappingCode
{
    NSString *word = [@"" stringByPaddingToLength:240 withString:@"abc" startingAtIndex:0];
    [self openMarkdown:[NSString stringWithFormat:@"<https://example.com/%@>\n\n%@\n\n```\n%@\n```",word,word,word]];
    XCTAssertEqualObjects([self evaluate:@"document.documentElement.scrollWidth <= innerWidth"], @YES);
    XCTAssertEqualObjects([self evaluate:@"let p=document.querySelector('pre');p.scrollWidth>p.clientWidth"], @YES);
    MPRenderer *renderer = [self.document valueForKey:@"renderer"];
    XCTAssertTrue([[renderer HTMLForExportWithStyles:YES highlighting:NO] containsString:@"overflow-wrap: anywhere"]);
}

- (void)testSharedListsTablesAndFootnotes
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    BOOL tables = prefs.extensionTables;
    @try {
        prefs.extensionTables = YES;
        NSString *text = @"# Report\n\n2. Next\n\nBetween\n\n5. Five\n6. Six\n\n"
            @"test | P(a\\|b) | table\n--- | --- | ---\none | P(a\\|b) | three\n\n"
            @"A[^a] and B[^a].\n\n[^a]: same note.\n";
        NSURL *src = [self.directory URLByAppendingPathComponent:@"source.md"];
        [self openMarkdown:text atURL:src];
        XCTAssertEqualObjects([self evaluate:@"Array.from(document.querySelectorAll('body > ol'), x=>x.start)"], (@[@2,@5]));
        XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('th')[1].innerText"], @"P(a|b)");
        XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('td')[1].innerText"], @"P(a|b)");
        XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('a[rel=footnote]').length"], @2);
        XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('.footnotes li').length"], @1);
        MPRenderer *renderer = [self.document valueForKey:@"renderer"];
        NSData *ql = [MPQuickLookRenderer previewForFileAtURL:src error:NULL];
        XCTAssertNotNil(ql);
        for (NSString *html in @[[renderer HTMLForExportWithStyles:NO highlighting:NO],
                                 [[NSString alloc] initWithData:ql encoding:NSUTF8StringEncoding]])
        {
            for (NSString *s in @[@"<ol start=\"2\">", @"<ol start=\"5\">", @"<th>P(a|b)</th>",
                @"id=\"fnref1-2\"", @"href=\"#fnref1-2\"", @"href=\"#fnref1\""])
                XCTAssertTrue([html containsString:s], @"%@", s);
            XCTAssertFalse([html containsString:@"B[^a]"]);
        }
        NSURL *pdfURL = [self.directory URLByAppendingPathComponent:@"test.pdf"];
        XCTestExpectation *done = [self expectationWithDescription:@"PDF"];
        [self.document exportPDFToURL:pdfURL replaceExisting:NO completion:^(NSError *error){
            XCTAssertNil(error);
            [done fulfill];
        }];
        [self waitForExpectationsWithTimeout:15 handler:nil];
        NSString *pdf = [[PDFDocument alloc] initWithURL:pdfURL].string;
        XCTAssertTrue([pdf containsString:@"5. Five"]);
        XCTAssertTrue([pdf containsString:@"6. Six"]);
        XCTAssertFalse([pdf containsString:@"B[^a]"]);
        XCTAssertFalse([pdf containsString:@"--- | ---"]);
    } @finally { prefs.extensionTables = tables; }
}

- (void)testNestedOrderedListsAndEscapedLastHeader
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    BOOL tables = prefs.extensionTables;
    @try {
        prefs.extensionTables = YES;
        [self openMarkdown:@"0. Zero\n    8. Eight\n\nAfter\n\n| A | B\\| |\n| --- | --- |\n| x | y |\n\n"
            @"A | B\\|\n--- | ---\nx | y\n\n```\n5. Five\n```"];
        XCTAssertEqualObjects([self evaluate:@"Array.from(document.querySelectorAll('ol'),x=>x.start)"], (@[@0,@8]));
        XCTAssertEqualObjects([self evaluate:@"Array.from(document.querySelectorAll('th'),x=>x.innerText)"],
            (@[@"A",@"B|",@"A",@"B|"]));
        XCTAssertEqualObjects([self evaluate:@"document.querySelector('pre').innerText.trim()"], @"5. Five");
    } @finally { prefs.extensionTables = tables; }
}

- (void)testHeadingNavigationWithoutSidebar
{
    MPPreferences.sharedInstance.htmlRendersTOC = YES;
    NSString *prefix = [@"[TOC]\n\n# First\n\n[跳转](#第二章-1)\n\n" stringByPaddingToLength:2400
        withString:@"line of text\n\n" startingAtIndex:0];
    NSString *text = [prefix stringByAppendingString:@"\n\n## 第二章\n\nTest\n\n## 第二章\n\n# Next **Step**\n"];
    [self openMarkdown:text];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    editor.selectedRange = NSMakeRange(0, 0);
    NSRange second = [text rangeOfString:@"## 第二章"];
    NSRange third = [text rangeOfString:@"## 第二章" options:NSBackwardsSearch];
    [self evaluate:@"document.querySelector('ul.toc a[href=\"#toc_1\"]').click()"];
    [self waitUntil:^BOOL{ return editor.selectedRange.location == second.location; }];
    XCTAssertGreaterThan(editor.enclosingScrollView.contentView.bounds.origin.y, 0);
    [self evaluate:@"document.querySelector('p a').click()"];
    [self waitUntil:^BOOL{ return editor.selectedRange.location == third.location; }];
    [self.document previousHeading:nil];
    XCTAssertEqual(editor.selectedRange.location, second.location);
    [self.document nextHeading:nil];
    XCTAssertEqual(editor.selectedRange.location, third.location);
    XCTAssertEqualObjects([self evaluate:@"document.getElementById('next-step').parentElement.tagName"], @"H1");
    MPRenderer *renderer = [self.document valueForKey:@"renderer"];
    XCTAssertTrue([[renderer HTMLForExportWithStyles:NO highlighting:NO] containsString:@"id=\"第二章-1\""]);
}

- (void)testMarkdownFileLinkOpensAtHeading
{
    NSURL *source = [self.directory URLByAppendingPathComponent:@"source.md"];
    NSURL *target = [self.directory URLByAppendingPathComponent:@"notes.md"];
    NSString *text = @"# Intro\n\n## 第二章\n\n# Last\n";
    XCTAssertTrue([text writeToURL:target atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    [self openMarkdown:@"[Notes](notes.md#第二章)\n\n[Last](notes.md#last)" atURL:source];
    NSDocumentController *controller = NSDocumentController.sharedDocumentController;
    @try {
        [self evaluate:@"document.querySelector('a').click()"];
        [self waitUntil:^BOOL{
            NSTextView *editor = [[controller documentForURL:target] valueForKey:@"editor"];
            return editor.selectedRange.location == [text rangeOfString:@"## 第二章"].location;
        }];
        NSDocument *opened = [controller documentForURL:target];
        [self evaluate:@"document.querySelectorAll('a')[1].click()"];
        [self waitUntil:^BOOL{
            NSTextView *editor = [opened valueForKey:@"editor"];
            return editor.selectedRange.location == [text rangeOfString:@"# Last"].location;
        }];
        XCTAssertEqual([controller documentForURL:target], opened);
    } @finally { [[controller documentForURL:target] close]; }
}

- (void)testRepeatExportReadsLatestEditsAndKeepsLastSuccess
{
    [self openMarkdown:@"# First"];
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(repeatExport:) keyEquivalent:@""];
    XCTAssertFalse([self.document validateUserInterfaceItem:item]);
    NSURL *url = [self.directory URLByAppendingPathComponent:@"export.html"];
    void (^save)(NSURL *,BOOL) = ^(NSURL *target, BOOL success){
        XCTestExpectation *done = [self expectationWithDescription:@"Export"];
        [self.document exportToURL:target pdf:NO styles:NO highlighting:NO completion:^(NSError *e) {
            XCTAssertEqual(e == nil,success);
            [done fulfill];
        }];
        [self waitForExpectationsWithTimeout:5 handler:nil];
    };
    save(url,YES);
    save([self.directory URLByAppendingPathComponent:@"missing/bad.html"],NO);
    XCTAssertTrue([self.document validateUserInterfaceItem:item]);
    XCTAssertTrue([item.title containsString:@"export.html"]);
    XCTAssertTrue(self.document.canRepeatExport);
    self.document.markdown = @"# Second";
    [self.document repeatExport:nil];
    [self waitUntil:^BOOL{
        return [[NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:NULL] containsString:@"Second"];
    }];
    XCTAssertTrue(self.document.canRepeatExport);
    XCTAssertTrue([@"Other changes" writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    XCTAssertFalse(self.document.canRepeatExport);
}

- (void)testRepeatPDFExport
{
    [self openMarkdown:@"# Alpha"];
    NSURL *url = [self.directory URLByAppendingPathComponent:@"export.pdf"];
    XCTestExpectation *done = [self expectationWithDescription:@"PDF"];
    [self.document exportToURL:url pdf:YES styles:NO highlighting:NO completion:^(NSError *e) {
        XCTAssertNil(e);
        [done fulfill];
    }];
    [self waitForExpectationsWithTimeout:15 handler:nil];
    XCTAssertTrue(self.document.canRepeatExport);
    self.document.markdown = @"# Beta";
    [self.document repeatExport:nil];
    [self waitUntil:^BOOL{
        return [[[PDFDocument alloc] initWithURL:url].string containsString:@"Beta"];
    }];
}

- (void)testEditTablePreservesEscapesAndUndo
{
    NSString *source = @"Intro\n\nName | P(a\\|b)\n--- | ---:\nfoo | `a|b`\n\nEnd";
    [self openMarkdown:source];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    editor.selectedRange = [source rangeOfString:@"foo"];
    MPTableEditor *model = [[MPTableEditor alloc] initWithEditor:editor];
    XCTAssertTrue(model.editing);
    [model addRowAfter:1];
    [model addColumnAfter:0];
    [model align:1 marker:@":---:"];
    [model setCell:@"A|B" row:0 column:1];
    [model setCell:@"中文📕" row:2 column:2];
    [model addColumnAfter:2];
    [model removeColumn:3];
    [model addRowAfter:2];
    [model removeRow:3];
    XCTAssertTrue([model apply]);
    XCTAssertEqualObjects(editor.string, @"Intro\n\n| Name | A\\|B | P(a\\|b) |\n| --- | :---: | ---: |\n"
        @"| foo |  | `a|b` |\n|  |  | 中文📕 |\n\nEnd");
    [self waitUntil:^BOOL{ return [self.document.html containsString:@"中文📕"]; }];
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('th').length"], @3);
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('th:nth-child(2)').innerText"], @"A|B");
    [editor.undoManager undo];
    XCTAssertEqualObjects(editor.string,source);
}

- (void)testInsertTableAndStaleEditor
{
    [self openMarkdown:@"First\nLast"];
    NSTextView *editor = [self.document valueForKey:@"editor"];
    editor.selectedRange = NSMakeRange(6,0);
    MPTableEditor *model = [[MPTableEditor alloc] initWithEditor:editor];
    XCTAssertFalse(model.editing);
    [model removeColumn:2];
    [model removeRow:2];
    [model setCell:@"Date" row:0 column:0];
    [model setCell:@"Place" row:0 column:1];
    XCTAssertTrue([model apply]);
    XCTAssertEqualObjects(editor.string, @"First\n\n| Date | Place |\n| --- | --- |\n|  |  |\n\nLast");
    XCTAssertFalse([model apply]);
    [editor.undoManager undo];
    XCTAssertEqualObjects(editor.string,@"First\nLast");
}

- (void)testTableToolbarOpensNativeSheet
{
    [self openMarkdown:@"# Sheet"];
    NSWindow *window = self.document.windowForSheet;
    NSToolbar *toolbar = window.toolbar;
    NSToolbarItem *button = [toolbar.delegate toolbar:toolbar itemForItemIdentifier:@"table" willBeInsertedIntoToolbar:NO];
    XCTAssertEqual(button.target,self.document);
    XCTAssertNotNil(button.image);
    @try {
        [window orderBack:nil];
        XCTAssertTrue([NSApp sendAction:button.action to:button.target from:button]);
        [self waitUntil:^BOOL{ return window.attachedSheet.contentView != nil; }];
        NSWindow *sheet = window.attachedSheet;
        [sheet.contentView layoutSubtreeIfNeeded];
        XCTAssertGreaterThanOrEqual(sheet.contentView.bounds.size.width,470);
        XCTAssertTrue(([@[@"Insert Table",@"插入表格"] containsObject:sheet.title]));
    } @finally { if (window.attachedSheet) [window endSheet:window.attachedSheet]; }
    XCTAssertEqualObjects(self.document.markdown,@"# Sheet");
}

- (void)testEditorMathHighlightingDoesNotSpanPrices
{
    char input[] = "Total $45, charger $15, case $25.\n\nInline $2x + 1$ and $$x^2$$.";
    pmh_element **elements = NULL;
    pmh_markdown_to_elements(input, pmh_EXT_NONE, &elements);
    XCTAssertNotEqual(elements, NULL);
    pmh_sort_elements_by_pos(elements);
    NSMutableArray *spans = [NSMutableArray array];
    for (pmh_element *e = elements[pmh_CODE]; e; e = e->next)
        [spans addObject:[[NSString stringWithUTF8String:input] substringWithRange:NSMakeRange(e->pos, e->end - e->pos)]];
    pmh_free_elements(elements);
    XCTAssertEqualObjects(spans, (@[@"$2x + 1$", @"$$x^2$$"]));
}

- (void)testHeadingAliasesAvoidGeneratedIDs
{
    [self openMarkdown:@"# fn1\n\n## fn1\n\n## fnref1-2\n\n## toc_0\n\n# A\n\n# A-1\n\n# A\n\nNote[^a] twice[^a].\n\n[^a]: shared."];
    XCTAssertEqualObjects([self evaluate:@"Array.from(document.querySelectorAll('h1 span[id],h2 span[id]'), e=>e.id)"],
        (@[@"fn1-heading",@"fn1-heading-1",@"fnref1-2-heading",@"toc_0-heading",@"a",@"a-1",@"a-2"]));
    XCTAssertEqualObjects([self evaluate:@"const ids=Array.from(document.querySelectorAll('[id]'),e=>e.id); new Set(ids).size===ids.length"], @YES);
}

- (void)testSourceLineIndexMatchesNSString
{
    NSString *prefix = [@"x" stringByPaddingToLength:8191 withString:@"x" startingAtIndex:0];
    NSString *dense = [@"\n" stringByPaddingToLength:16385 withString:@"\n" startingAtIndex:0];
    NSArray *samples = @[@"", @"尾行", @"\r", @"\n\n", @"一😀\r\nB\rC\n\u2028\u2029\xc2\x85" @"D\v\f",
                         [prefix stringByAppendingString:@"\r\n# 第二行\n"],
                         [prefix stringByAppendingString:@"\rX"],
                         [prefix stringByAppendingString:@"😀\r\n末尾"], dense];
    for (NSString *text in samples) {
        MPLineIndex *index = [[MPLineIndex alloc] initWithText:text];
        NSUInteger start = 0, end = 0, content = 0;
        NSInteger line = 0;
        while (start < text.length) {
            [text getLineStart:NULL end:&end contentsEnd:&content forRange:NSMakeRange(start,0)];
            XCTAssertEqual([index offsetAt:line], start);
            XCTAssertEqual([index lineContaining:start], line);
            XCTAssertEqual([index lineContaining:end - 1], line);
            if (end > content) line++;
            start = end;
        }
        XCTAssertEqual(index.count, line + 1);
        XCTAssertEqual([index lineContaining:text.length], line);
        if (end == 0 || end > content) XCTAssertEqual([index offsetAt:line], text.length);
        XCTAssertEqual([index offsetAt:-1], NSNotFound);
        XCTAssertEqual([index offsetAt:index.count], NSNotFound);
    }
}

- (void)testSourceLineIndexAfterEdits
{
    [self openMarkdown:@"first\n😀last"];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    MPLineIndex *initial = editor.sourceLines;
    XCTAssertEqual(initial, editor.sourceLines);
    [editor insertText:@"\r\n中文\n" replacementRange:NSMakeRange(5,1)];
    XCTAssertNotEqual(initial, editor.sourceLines);
    XCTAssertTrue([editor goToLine:3]);
    XCTAssertEqual(editor.selectedRange.location,10u);
    [editor.undoManager undo];
    XCTAssertTrue([editor goToLine:2]);
    XCTAssertEqual(editor.selectedRange.location,6u);
    [editor.undoManager redo];
    XCTAssertTrue([editor goToLine:3]);
    XCTAssertEqual(editor.selectedRange.location,10u);
    editor.string = @"\r\n";
    XCTAssertEqual(editor.sourceLines.count,2);
    XCTAssertTrue([editor goToLine:2]);
    XCTAssertEqual(editor.selectedRange.location,2u);
}

- (void)testGoToLineSheet
{
    [self openMarkdown:@"一😀\r\nTwo\n"];
    NSWindow *window = self.document.windowForSheet;
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    [self.document toggleEditorPane:nil];
    @try {
        [window orderBack:nil];
        [self.document goToSourceLine:nil];
        [self waitUntil:^BOOL{ return window.attachedSheet.contentView != nil; }];
        NSWindow *sheet = window.attachedSheet;
        XCTAssertTrue(([@[@"Go to Line",@"跳转到行"] containsObject:sheet.title]));
        [self waitUntil:^BOOL{ return [sheet.firstResponder isKindOfClass:NSTextView.class]; }];
        NSTextView *field = (NSTextView *)sheet.firstResponder;
        if (![field isKindOfClass:NSTextView.class]) return;
        void (^submit)(NSString *) = ^(NSString *value) {
            [field insertText:value replacementRange:NSMakeRange(0,field.string.length)];
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
            NSEvent *key = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
                modifierFlags:0 timestamp:0 windowNumber:sheet.windowNumber context:nil
                characters:@"\r" charactersIgnoringModifiers:@"\r" isARepeat:NO keyCode:36];
            [sheet performKeyEquivalent:key];
        };
        submit(@"4");
        XCTAssertEqual(window.attachedSheet, sheet);
        XCTAssertFalse(self.document.editorVisible);
        submit(@"2");
        [self waitUntil:^BOOL{ return !window.attachedSheet; }];
        XCTAssertTrue(self.document.editorVisible);
        XCTAssertEqual(editor.selectedRange.location,5u);
        [self.document goToSourceLine:nil];
        [self waitUntil:^BOOL{ return [window.attachedSheet.firstResponder isKindOfClass:NSTextView.class]; }];
        NSWindow *second = window.attachedSheet;
        NSEvent *escape = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
            modifierFlags:0 timestamp:0 windowNumber:second.windowNumber context:nil
            characters:@"\033" charactersIgnoringModifiers:@"\033" isARepeat:NO keyCode:53];
        [second performKeyEquivalent:escape];
        [self waitUntil:^BOOL{ return !window.attachedSheet; }];
        XCTAssertEqual(editor.selectedRange.location,5u);
    } @finally { if (window.attachedSheet) [window endSheet:window.attachedSheet]; }
}

- (void)testDirectTableInsertionWithSmartDashes
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    BOOL tables = prefs.extensionTables;
    prefs.extensionTables = YES;
    [self openMarkdown:@""];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    BOOL dashes = editor.automaticDashSubstitutionEnabled;
    BOOL quotes = editor.automaticQuoteSubstitutionEnabled;
    @try {
        editor.automaticDashSubstitutionEnabled = YES;
        editor.automaticQuoteSubstitutionEnabled = YES;
        NSWindow *window = self.document.windowForSheet;
        [window orderBack:nil];
        [window makeFirstResponder:editor];
        NSToolbar *toolbar = window.toolbar;
        NSToolbarItem *button = [toolbar.delegate toolbar:toolbar itemForItemIdentifier:@"table" willBeInsertedIntoToolbar:NO];
        XCTAssertTrue([NSApp sendAction:button.action to:button.target from:button]);
        [self waitUntil:^BOOL{ return window.attachedSheet.contentView != nil; }];
        NSWindow *sheet = window.attachedSheet;
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.4]];
        NSEvent *key = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
            modifierFlags:0 timestamp:0 windowNumber:sheet.windowNumber context:nil
            characters:@"\r" charactersIgnoringModifiers:@"\r" isARepeat:NO keyCode:36];
        [sheet performKeyEquivalent:key];
        [self waitUntil:^BOOL{ return !window.attachedSheet; }];
        [editor checkTextInRange:NSMakeRange(0,editor.string.length) types:NSTextCheckingTypeDash options:@{}];
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.8]];
        NSString *inserted = editor.string.copy;
        NSArray *lines = [inserted componentsSeparatedByString:@"\n"];
        XCTAssertEqual(lines.count,4u);
        if (lines.count != 4) return;
        XCTAssertEqualObjects(lines[1], @"| --- | --- | --- |");
        XCTAssertTrue(editor.automaticDashSubstitutionEnabled);
        XCTAssertTrue(editor.automaticQuoteSubstitutionEnabled);
        [self waitUntil:^BOOL{ return [[self.document valueForKey:@"renderer"] hasCurrentHTML] && [[self.document valueForKey:@"isPreviewReady"] boolValue]; }];
        XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('table thead th').length"], @3);
        XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('table tbody tr').length"], @2);
        [editor.undoManager undo];
        XCTAssertEqualObjects(editor.string, @"");
        [editor.undoManager redo];
        XCTAssertEqualObjects(editor.string, inserted);
    } @finally {
        editor.automaticDashSubstitutionEnabled = dashes;
        editor.automaticQuoteSubstitutionEnabled = quotes;
        prefs.extensionTables = tables;
    }
}

- (void)testGuideRendersWithSavedFeaturesDisabled
{
    MPPreferences *prefs = MPPreferences.sharedInstance;
    prefs.htmlTaskList = prefs.htmlSyntaxHighlighting = NO;
    prefs.extensionTables = prefs.extensionFencedCode = NO;
    NSURL *url = [MPExampleDirectory() URLByAppendingPathComponent:@"help.md"];
    NSURL *guide = [NSBundle.mainBundle URLForResource:@"help" withExtension:@"md"];
    [self openMarkdown:[NSString stringWithContentsOfURL:guide encoding:NSUTF8StringEncoding error:NULL] atURL:url];
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('img.macdown-diagram').length"], @2);
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('mjx-container svg').length"], @2);
    XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('input[type=checkbox]').length"], @3);
    XCTAssertTrue([[self evaluate:@"!!document.querySelector('code.language-swift .token')"] boolValue]);
    XCTAssertFalse(prefs.htmlMermaid || prefs.htmlGraphviz || prefs.htmlMathJax ||
                   prefs.htmlTaskList || prefs.htmlSyntaxHighlighting || prefs.extensionFencedCode);
}

- (void)testSmartDashesPreserveMarkdownDelimiters
{
    NSString *syntax = @"---\ntitle: Test\n---\n\n正文\n\n---\n\n标题\n--\n\n| :--- | :---: | ---: |\n";
    [self openMarkdown:[syntax stringByAppendingString:@"正文 --- 正文"]];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    BOOL dashes = editor.automaticDashSubstitutionEnabled;
    @try {
        editor.automaticDashSubstitutionEnabled = YES;
        // Also exercise the delegate directly: system checks vary with the input language.
        NSArray *matches = [[NSRegularExpression regularExpressionWithPattern:@"-{2,}" options:0 error:nil]
            matchesInString:editor.string options:0 range:NSMakeRange(0,editor.string.length)];
        NSMutableArray *proposals = [NSMutableArray array];
        for (NSTextCheckingResult *match in matches)
            [proposals addObject:[NSTextCheckingResult dashCheckingResultWithRange:match.range replacementString:@"—"]];
        NSArray *accepted = [editor.delegate textView:editor didCheckTextInRange:NSMakeRange(0,editor.string.length)
            types:NSTextCheckingTypeDash options:@{} results:proposals orthography:nil wordCount:0];
        XCTAssertEqualObjects(accepted, @[proposals.lastObject]);
        [editor checkTextInRange:NSMakeRange(0,editor.string.length) types:NSTextCheckingTypeDash options:@{}];
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
        XCTAssertTrue([editor.string hasPrefix:syntax]);
        XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('hr').length"], @1);
    } @finally { editor.automaticDashSubstitutionEnabled = dashes; }
}

- (void)testSourceOutlineSeparatesImageReferencesAndHeadingLevels
{
    NSString *text = @"---\r\ntitle: 例子📕\r\n---\r\n\r\n# 标题🙂\r\n\r\n"
        @"![Photo](missing.png)\r\n\r\n~~~swift\r\n# ignored\r\n~~~\r\n---\r\n\r\n"
        @"!Important\r\n---\r\n\r\n### 标题🙂\r\n";
    [self openMarkdown:text];
    MPRenderer *renderer = [self.document valueForKey:@"renderer"];
    NSArray *positions = @[@([text rangeOfString:@"# 标题"].location),
                           @([text rangeOfString:@"!Important"].location),
                           @([text rangeOfString:@"### 标题"].location)];
    XCTAssertEqualObjects(renderer.headingOffsets, positions);
    XCTAssertEqualObjects(renderer.headingLevels, (@[@1, @2, @3]));
    XCTAssertEqual(renderer.scrollReferenceOffsets.count, 4u);
    [self waitUntil:^BOOL{ return [[self.document valueForKey:@"headingOffsets"] isEqual:positions]; }];
    [self.document jumpToHeading:1];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    XCTAssertEqual(editor.selectedRange.location, [text rangeOfString:@"!Important"].location);
}

- (void)testUnmappedHTMLHeadingKeepsEditorSelection
{
    [self openMarkdown:@"# Markdown\n\n<h2>HTML</h2>\n"];
    [self waitUntil:^BOOL{ return [[self.document valueForKey:@"headingOffsets"] count] == 2; }];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    editor.selectedRange = NSMakeRange(4,0);
    [self.document jumpToHeading:1];
    XCTAssertEqual(editor.selectedRange.location,4u);
}

- (void)testTypingHorizontalRuleWithSmartDashes
{
    [self openMarkdown:@"Paragraph\n\n"];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    BOOL dashes = editor.automaticDashSubstitutionEnabled;
    @try {
        editor.automaticDashSubstitutionEnabled = YES;
        editor.selectedRange = NSMakeRange(editor.string.length, 0);
        for (NSUInteger i = 0; i < 3; i++) {
            [editor insertText:@"-" replacementRange:editor.selectedRange];
            [editor checkTextInRange:NSMakeRange(0,editor.string.length) types:NSTextCheckingTypeDash options:@{}];
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
        }
        [editor insertNewline:nil];
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
        XCTAssertEqualObjects(editor.string, @"Paragraph\n\n---\n");
        [self waitUntil:^BOOL{ return [[self.document valueForKey:@"renderer"] hasCurrentHTML] &&
            [[self.document valueForKey:@"isPreviewReady"] boolValue]; }];
        XCTAssertEqualObjects([self evaluate:@"document.querySelectorAll('hr').length"], @1);
    } @finally { editor.automaticDashSubstitutionEnabled = dashes; }
}

- (void)testSidebarLayoutAndScrollPosition
{
    NSString *text = [@"# Heading\n\nA paragraph.\n\n" stringByPaddingToLength:2500
        withString:@"A short line.\n\n" startingAtIndex:0];
    [self openMarkdown:text];
    NSWindow *window = self.document.windowForSheet;
    [window setFrameAutosaveName:@""];
    [window setFrame:NSMakeRect(60, 80, 1040, 522) display:YES];
    window.toolbar.visible = YES;
    [window orderBack:nil];
    NSSplitViewController *container = (id)window.contentViewController;
    NSSplitViewItem *sidebar = container.splitViewItems.firstObject;
    MPDocumentSplitView *split = [self.document valueForKey:@"splitView"];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    NSClipView *clip = editor.enclosingScrollView.contentView;
    NSToolbarItem *toggle = window.toolbar.items[1];
    NSMenuItem *menuItem = nil;
    for (NSMenuItem *root in NSApp.mainMenu.itemArray)
        for (NSMenuItem *item in root.submenu.itemArray)
            if (item.action == @selector(toggleSidebar:)) menuItem = item;
    XCTAssertNotNil(menuItem);
    XCTAssertEqualObjects(menuItem.keyEquivalent, @"s");
    XCTAssertEqual(menuItem.keyEquivalentModifierMask, NSEventModifierFlagControl | NSEventModifierFlagCommand);

    void (^checkLayout)(BOOL) = ^(BOOL collapsed){
        [self waitUntil:^BOOL{
            if (sidebar.collapsed != collapsed || split.inLiveResize) return NO;
            CGFloat width = collapsed ? 0 : NSWidth(sidebar.viewController.view.frame);
            return fabs(NSWidth(split.frame) + width - NSWidth(window.contentView.bounds)) <= 1;
        }];
        [window.contentView layoutSubtreeIfNeeded];
        NSRect body = [split convertRect:split.bounds toView:nil];
        XCTAssertEqualWithAccuracy(NSMaxY(body), NSMaxY(window.contentLayoutRect), 1);
        XCTAssertEqualWithAccuracy(NSMaxX(body), NSWidth(window.contentView.bounds), 1);
        CGFloat sidebarWidth = sidebar.collapsed ? 0 : NSWidth(sidebar.viewController.view.frame);
        XCTAssertEqualWithAccuracy(NSMinX(body), sidebarWidth, 1);
    };
    checkLayout(YES);
    // Keep the insertion point offscreen so a resize would normally scroll to it.
    editor.selectedRange = NSMakeRange(text.length, 0);
    [clip scrollToPoint:NSZeroPoint];
    XCTAssertTrue([NSApp sendAction:toggle.action to:toggle.target from:toggle]);
    checkLayout(NO);
    XCTAssertEqualWithAccuracy(NSMinY(clip.bounds), 0, 1);
    XCTAssertEqualWithAccuracy([[self evaluate:@"window.scrollY"] doubleValue], 0, 1);
    XCTAssertEqualWithAccuracy(NSHeight(sidebar.viewController.view.frame), NSHeight(window.contentView.bounds), 1);
    [clip scrollToPoint:NSMakePoint(0, 180)];
    [container.splitView setPosition:285 ofDividerAtIndex:0];
    checkLayout(NO);
    XCTAssertEqualWithAccuracy(NSWidth(sidebar.viewController.view.frame), 285, 1);
    XCTAssertEqualWithAccuracy(NSMinY(clip.bounds), 180, 1);

    // The test window runs in the background. Start at its own first responder.
    XCTAssertTrue([window.firstResponder tryToPerform:menuItem.action with:menuItem]);
    checkLayout(YES);
    XCTAssertEqualWithAccuracy(NSMinY(clip.bounds), 180, 1);
    XCTAssertEqual(editor.selectedRange.location, text.length);

    [self.document showPreviewOnly];
    [window makeFirstResponder:self.preview];
    XCTAssertTrue([NSApp sendAction:toggle.action to:toggle.target from:toggle]);
    checkLayout(NO);
    XCTAssertEqualWithAccuracy(NSWidth(sidebar.viewController.view.frame), 285, 1);
    XCTAssertFalse(self.document.editorVisible);
    XCTAssertTrue(self.document.previewVisible);
    [self.document toggleEditorPane:nil];
    XCTAssertTrue(self.document.editorVisible);
    window.toolbar.visible = NO;
    checkLayout(NO);
    window.toolbar.visible = YES;
    [self.document findInPreview:nil];
    checkLayout(NO);
    [(MPPreviewSearch *)[self.document valueForKey:@"searchBar"] hide];
    checkLayout(NO);
}

- (void)test31OutlineAndTree
{
    [self openMarkdown:@"# First\n\n```\n# Not a heading\n```\n\n## Second"];
    NSWindow *window = self.document.windowForSheet;
    [window setFrameAutosaveName:@""];
    [window setFrame:NSMakeRect(60, 80, 1280, 620) display:YES];
    [window orderBack:nil];
    NSSplitViewController *container = (NSSplitViewController *)window.contentViewController;
    NSSplitViewItem *sidebar = container.splitViewItems.firstObject;
    XCTAssertTrue(sidebar.collapsed);
    XCTAssertEqual(sidebar.behavior, NSSplitViewItemBehaviorSidebar);
    [self.document showNavigatorForFolder:nil];
    [window.contentView layoutSubtreeIfNeeded];
    NSView *pane = sidebar.viewController.view;
    XCTAssertGreaterThan(pane.frame.size.width,180);
    [self waitUntil:^BOOL{ return [[self.document valueForKey:@"headingOffsets"] count] == 2; }];
    [self.document jumpToHeading:1];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    XCTAssertEqual(editor.selectedRange.location,[editor.string rangeOfString:@"## Second"].location);
    for (NSString *name in @[@"A.MD",@"B.markdown",@"C.png",@".hidden.md"])
        [@"# Test" writeToURL:[self.directory URLByAppendingPathComponent:name] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSURL *sub = [self.directory URLByAppendingPathComponent:@"Sub" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:sub withIntermediateDirectories:YES attributes:nil error:nil];
    [NSFileManager.defaultManager createSymbolicLinkAtURL:[self.directory URLByAppendingPathComponent:@"loop"]
                                     withDestinationURL:self.directory error:nil];
    [self.document showNavigatorForFolder:self.directory];
    XCTAssertEqualObjects([[MPNavigator documents:self.directory] valueForKey:@"lastPathComponent"],
                          (@[@"Sub",@"A.MD",@"B.markdown"]));
    sidebar.collapsed = YES;
    NSToolbar *toolbar = window.toolbar;
    NSToolbarItem *button = toolbar.items[1];
    XCTAssertEqualObjects(button.itemIdentifier, NSToolbarToggleSidebarItemIdentifier);
    XCTAssertEqualObjects(toolbar.items[2].itemIdentifier, NSToolbarSidebarTrackingSeparatorItemIdentifier);
    XCTAssertEqual(button.action, @selector(toggleSidebar:));
    XCTAssertTrue([NSApp sendAction:button.action to:button.target from:button]);
    [self waitUntil:^BOOL{ return !sidebar.collapsed; }];
    XCTAssertEqualObjects([self.document valueForKeyPath:@"navigator.visibleFolder"], self.directory);
    XCTAssertTrue([NSApp sendAction:button.action to:button.target from:button]);
    [self waitUntil:^BOOL{ return sidebar.collapsed; }];
}

- (void)test31ClosePreviewSearchClearsMatch
{
    [self openMarkdown:@"123\n1234\n222"];
    [self.document findInPreview:nil];
    MPPreviewSearch *search = [self.document valueForKey:@"searchBar"];
    XCTAssertNotNil(search.view.window);
    NSSearchField *field = nil;
    for (NSView *v in [(NSStackView *)search.view arrangedSubviews])
        if ([v isKindOfClass:NSSearchField.class]) field = (NSSearchField *)v;
    XCTAssertNotNil(field);
    field.stringValue = @"1";
    [search find:NO];
    [self waitUntil:^BOOL{ return [[self evaluate:@"window.getSelection().toString()"] isEqual:@"1"]; }];
    NSString *cleared = @"window.getSelection().isCollapsed && !document.querySelector('style[data-macdown-find]')";
    XCTAssertNotNil([self evaluate:@"document.querySelector('style[data-macdown-find]')?.textContent"]);
    [search find:NO];
    [self waitUntil:^BOOL{ return [[self evaluate:@"window.getSelection().getRangeAt(0).startOffset > 0"] boolValue]; }];
    [search find:YES];
    [self waitUntil:^BOOL{ return [[self evaluate:@"window.getSelection().getRangeAt(0).startOffset === 0"] boolValue]; }];
    [search hide];
    XCTAssertNil(search.view.window);
    [self waitUntil:^BOOL{ return [[self evaluate:cleared] boolValue]; }];
    [self.document findInPreview:nil];
    field.stringValue = @"222";
    [search find:YES];
    [self waitUntil:^BOOL{ return [[self evaluate:@"window.getSelection().toString()"] isEqual:@"222"]; }];
    field.stringValue = @"";
    [search find:NO];
    [self waitUntil:^BOOL{ return [[self evaluate:cleared] boolValue]; }];
    field.stringValue = @"123";
    [search find:NO];
    XCTAssertTrue([field.delegate control:field textView:[NSTextView new] doCommandBySelector:@selector(cancelOperation:)]);
    XCTAssertNil(search.view.window);
    [self waitUntil:^BOOL{ return [[self evaluate:cleared] boolValue]; }];
    [self.document findInPreview:nil];
    field.stringValue = @"1234";
    [search find:NO];
    [self waitUntil:^BOOL{ return [[self evaluate:@"window.getSelection().toString()"] isEqual:@"1234"]; }];
    [((NSStackView *)search.view).arrangedSubviews.lastObject performClick:nil];
    XCTAssertNil(search.view.window);
    [self waitUntil:^BOOL{ return [[self evaluate:cleared] boolValue]; }];
}

- (void)test31PreviewSearchLongDocument
{
    NSString *text = [@"A paragraph.\n\n" stringByPaddingToLength:7000 withString:@"A paragraph.\n\n" startingAtIndex:0];
    [self openMarkdown:[text stringByAppendingString:@"\n\n文末 MacDown+"]];
    [self.document findInPreview:nil];
    MPPreviewSearch *search = [self.document valueForKey:@"searchBar"];
    NSStackView *stack = (NSStackView *)search.view;
    NSSearchField *field = (NSSearchField *)stack.arrangedSubviews[1];
    field.stringValue = @"文末 macdown+";
    [search find:NO];
    [self waitUntil:^BOOL{
        return [[self evaluate:@"window.getSelection().toString() === '文末 MacDown+'"] boolValue];
    }];
    // Layout triggered by the new search bar can finish after the first match.
    [self.document invalidateScrollPositions];
    [self waitUntil:^BOOL{ return [self.document valueForKey:@"webViewHeaderLocations"] != nil; }];
    XCTAssertTrue([[self evaluate:@"window.scrollY > 0"] boolValue]);
    field.stringValue = @"No \"match\" \\";
    [search find:NO];
    [self waitUntil:^BOOL{ return ((NSTextField *)stack.arrangedSubviews.firstObject).stringValue.length > 0; }];
    XCTAssertTrue([[self evaluate:@"window.getSelection().isCollapsed"] boolValue]);
    [search hide];
}

- (void)test31HelpAndContributingOpenInPreview
{
    [NSUserDefaults.standardUserDefaults setInteger:2 forKey:@"openLayout"];
    [self openMarkdown:@"# Keep editing"];
    NSDocumentController *controller = NSDocumentController.sharedDocumentController;
    for (NSString *name in @[@"help", @"contribute"])
    {
        SEL action = NSSelectorFromString([name isEqual:@"help"] ? @"showHelp:" : @"showContributing:");
        NSURL *url = [MPExampleDirectory() URLByAppendingPathComponent:[name stringByAppendingPathExtension:@"md"]];
        XCTAssertTrue([NSApp sendAction:action to:NSApp.delegate from:nil]);
        [self waitUntil:^BOOL{ return [controller documentForURL:url] != nil; }];
        MPDocument *doc = (MPDocument *)[controller documentForURL:url];
        @try {
            [self waitUntil:^BOOL{ return doc.previewVisible && !doc.editorVisible && doc.html.length > 0; }];
            NSMenuToolbarItem *layout = (NSMenuToolbarItem *)doc.windowForSheet.toolbar.items.lastObject;
            [layout.menu update];
            NSMenuItem *restore = layout.menu.itemArray.firstObject;
            XCTAssertEqualObjects(restore.title, NSLocalizedString(@"Restore Editor Pane", @""));
            XCTAssertFalse(restore.hidden);
            XCTAssertTrue(restore.enabled);
            [layout.menu performActionForItemAtIndex:0];
            XCTAssertTrue(doc.editorVisible);
            XCTAssertTrue([NSApp sendAction:action to:NSApp.delegate from:nil]);
            [self waitUntil:^BOOL{ return doc.previewVisible && !doc.editorVisible; }];
            XCTAssertTrue(self.document.editorVisible);
            XCTAssertFalse(self.document.previewVisible);
            XCTAssertEqual([NSUserDefaults.standardUserDefaults integerForKey:@"openLayout"],2);
        } @finally {
            [doc close];
        }
    }
}

- (void)test31LayoutAndTabs
{
    [NSUserDefaults.standardUserDefaults setInteger:2 forKey:@"openLayout"];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"openInTabs"];
    [self openMarkdown:@"# Layout"];
    XCTAssertTrue(self.document.editorVisible);
    XCTAssertFalse(self.document.previewVisible);
    XCTAssertEqual(self.document.windowForSheet.tabbingMode,NSWindowTabbingModePreferred);
}

- (void)test31DiskChangeAndLocalEdits
{
    NSURL *url = [self.directory URLByAppendingPathComponent:@"external.md"];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"reloadExternal"];
    [self openMarkdown:@"# Original" atURL:url];
    [NSDocumentController.sharedDocumentController addDocument:self.document];
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    editor.selectedRange = NSMakeRange(9,0);
    XCTAssertTrue([@"# New" writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    [self waitUntil:^BOOL{ return [editor.string isEqual:@"# New"]; }];
    XCTAssertEqual(editor.selectedRange.location,5u);
    XCTAssertFalse(self.document.isDocumentEdited);
    [editor insertText:@" local" replacementRange:editor.selectedRange];
    // Exercise the gap before the undo group updates NSDocument's change count.
    XCTAssertTrue([@"# External" writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    [self.document reloadExternalFile];
    XCTAssertEqualObjects(editor.string,@"# New local");
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.6]];
    XCTAssertEqualObjects(editor.string,@"# New local");
    [self.document updateChangeCount:NSChangeCleared];
}

- (void)test31ReloadAfterSaveAndSaveCopy
{
    NSURL *url = [self.directory URLByAppendingPathComponent:@"save.md"];
    NSURL *copy = [self.directory URLByAppendingPathComponent:@"copy.md"];
    [self openMarkdown:@"# Original" atURL:url];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"reloadExternal"];
    self.document.markdown = @"# Saved\n";
    XCTestExpectation *done = [self expectationWithDescription:@"Save"];
    [self.document saveToURL:url ofType:self.document.fileType forSaveOperation:NSSaveOperation
           completionHandler:^(NSError *error) {
        XCTAssertNil(error);
        [done fulfill];
    }];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    XCTAssertEqualObjects([self.document valueForKey:@"lastDiskText"],@"# Saved\n");
    XCTAssertTrue([@"# Other" writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    [self.document reloadExternalFile];
    XCTAssertEqualObjects(self.document.markdown,@"# Other");
    self.document.markdown = @"# Local\n";
    XCTAssertTrue([self.document writeSafelyToURL:copy ofType:self.document.fileType
                                  forSaveOperation:NSSaveToOperation error:nil]);
    XCTAssertEqualObjects([self.document valueForKey:@"lastDiskText"],@"# Other");
    XCTAssertTrue([@"# Newer" writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    [self.document reloadExternalFile];
    XCTAssertEqualObjects(self.document.markdown,@"# Local\n");
}

- (void)test31FoldedYAMLAndLongDocument
{
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud setBool:YES forKey:@"foldFrontMatter"];
    [ud setBool:YES forKey:@"wrapCode"];
    [self openMarkdown:@"---\ntitle: Test\n---\n# Body\n\n```\nfoo\n```"];
    XCTAssertEqualObjects([self evaluate:@"document.querySelector('details.front-matter').open"],@NO);
    XCTAssertEqualObjects([self evaluate:@"getComputedStyle(document.querySelector('pre code')).whiteSpace"],@"pre-wrap");
    MPEditorView *editor = [self.document valueForKey:@"editor"];
    NSMutableString *text = [NSMutableString string];
    for (NSInteger i=0;i<1100;i++) [text appendString:@"one two three four five six seven eight nine ten eleven twelve thirteen\n\n"];
    [editor insertText:text replacementRange:NSMakeRange(0,editor.string.length)];
    for (NSString *s in @[@"# Last",@" heading"]) [editor insertText:s replacementRange:NSMakeRange(editor.string.length,0)];
    [self waitUntil:^BOOL{ return [self.document.html containsString:@"Last heading"]; }];
    XCTAssertFalse([self.document.html containsString:@"front-matter"]);
}

- (void)test31PrintStylesFollowSelectedStylesheets
{
    [self openMarkdown:@"# Report"];
    MPRenderer *renderer = [self.document valueForKey:@"renderer"];
    NSString *light = [renderer HTMLForExportWithStyles:YES highlighting:YES];
    XCTAssertFalse([light containsString:@"body, body * { background-color: white !important"]);
    NSString *printHeadings = @"body, h1, h2, h3, h4, h5, h6 { background-color: white; color: black; }";
    XCTAssertFalse([light containsString:printHeadings]);
    MPPreferences.sharedInstance.htmlStyleName = @"Clearness Dark";
    XCTAssertTrue([[renderer HTMLForExportWithStyles:YES highlighting:NO] containsString:printHeadings]);
    XCTAssertFalse([[renderer HTMLForExportWithStyles:NO highlighting:NO] containsString:printHeadings]);
}

- (void)test31PDFPagesAndLongCode
{
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"pdfPageNumbers"];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"pdfPageBreaks"];
    NSString *line = [@"START" stringByPaddingToLength:360 withString:@"abcd" startingAtIndex:0];
    [self openMarkdown:[NSString stringWithFormat:@"# First\n\n```txt\n%@LAST\n```\n\n# Second\n\nFinal",line]];
    NSURL *url = [self.directory URLByAppendingPathComponent:@"report.pdf"];
    XCTestExpectation *done = [self expectationWithDescription:@"PDF"];
    [self.document exportPDFToURL:url replaceExisting:NO completion:^(NSError *error) {
        XCTAssertNil(error);
        [done fulfill];
    }];
    [self waitForExpectationsWithTimeout:12 handler:nil];
    PDFDocument *pdf = [[PDFDocument alloc] initWithURL:url];
    XCTAssertEqual(pdf.pageCount,2u);
    XCTAssertTrue([[pdf pageAtIndex:0].string containsString:@"LAST"]);
    XCTAssertTrue([[pdf pageAtIndex:1].string containsString:@"Final"]);
    XCTAssertEqualObjects([pdf pageAtIndex:1].annotations.lastObject.contents,@"2 / 2");
    XCTAssertTrue([pdf pageAtIndex:1].annotations.lastObject.shouldPrint);
}

@end
