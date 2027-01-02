//
//  MPDocument.m
//  MacDown
//
//  Created by Tzu-ping Chung  on 6/06/2014.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//  Portions Copyright (c) 2026 Roberto Bissanti.
//

#import "MPDocument.h"
#import "MPExport.h"
#import "MacDownPlus-Swift.h"
#import <WebKit/WebKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <JJPluralForm/JJPluralForm.h>
#import <hoedown/html.h>
#import "hoedown_html_patch.h"
#import "HGMarkdownHighlighter.h"
#import "MPUtilities.h"
#import "MPAutosaving.h"
#import "NSColor+HTML.h"
#import "NSDocumentController+Document.h"
#import "NSPasteboard+Types.h"
#import "NSString+Lookup.h"
#import "NSTextView+Autocomplete.h"
#import "MPPreferences.h"
#import "MPDocumentSplitView.h"
#import "MPEditorView.h"
#import "MPRenderer.h"
#import "MPPreferencesViewController.h"
#import "MPEditorPreferencesViewController.h"
#import "MPExportPanelAccessoryViewController.h"
#import "MPToolbarController.h"

static NSString * const kMPDefaultAutosaveName = @"Untitled";


NS_INLINE NSString *MPEditorPreferenceKeyWithValueKey(NSString *key)
{
    if (!key.length)
        return @"editor";
    NSString *first = [[key substringToIndex:1] uppercaseString];
    NSString *rest = [key substringFromIndex:1];
    return [NSString stringWithFormat:@"editor%@%@", first, rest];
}

NS_INLINE NSDictionary *MPEditorKeysToObserve(void)
{
    static NSDictionary *keys = nil;
    static dispatch_once_t token;
    dispatch_once(&token, ^{
        keys = @{@"automaticDashSubstitutionEnabled": @NO,
                 @"automaticDataDetectionEnabled": @NO,
                 @"automaticQuoteSubstitutionEnabled": @NO,
                 @"automaticSpellingCorrectionEnabled": @NO,
                 @"automaticTextReplacementEnabled": @NO,
                 @"continuousSpellCheckingEnabled": @NO,
                 @"enabledTextCheckingTypes": @(NSTextCheckingAllTypes),
                 @"grammarCheckingEnabled": @NO};
    });
    return keys;
}

NS_INLINE NSSet *MPEditorPreferencesToObserve(void)
{
    static NSSet *keys = nil;
    static dispatch_once_t token;
    dispatch_once(&token, ^{
        keys = [NSSet setWithObjects:
            @"editorBaseFontInfo", @"extensionFootnotes",
            @"editorHorizontalInset", @"editorVerticalInset",
            @"editorWidthLimited", @"editorMaximumWidth", @"editorLineSpacing",
            @"editorOnRight", @"previewZoomRelativeToBaseFontSize",
            @"editorStyleName", @"editorShowWordCount",
            @"editorScrollsPastEnd", @"editorSyncScrolling",
            @"editorLineNumbers", @"showInvisibles", nil
        ];
    });
    return keys;
}

NS_INLINE NSString *MPRectStringForAutosaveName(NSString *name)
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *key = [NSString stringWithFormat:@"NSWindow Frame %@", name];
    NSString *rectString = [defaults objectForKey:key];
    return rectString;
}

@implementation NSURL (Convert)

- (NSString *)absoluteBaseURLString
{
    // Remove fragment (#anchor) and query string.
    NSString *base = self.absoluteString;
    base = [base componentsSeparatedByString:@"?"].firstObject;
    base = [base componentsSeparatedByString:@"#"].firstObject;
    return base;
}

@end


@implementation MPPreferences (Hoedown)
- (int)extensionFlags
{
    int flags = 0;
    if (self.extensionAutolink)
        flags |= HOEDOWN_EXT_AUTOLINK;
    if (self.extensionFencedCode)
        flags |= HOEDOWN_EXT_FENCED_CODE;
    if (self.extensionFootnotes)
        flags |= HOEDOWN_EXT_FOOTNOTES;
    if (self.extensionHighlight)
        flags |= HOEDOWN_EXT_HIGHLIGHT;
    if (!self.extensionIntraEmphasis)
        flags |= HOEDOWN_EXT_NO_INTRA_EMPHASIS;
    if (self.extensionQuote)
        flags |= HOEDOWN_EXT_QUOTE;
    if (self.extensionStrikethough)
        flags |= HOEDOWN_EXT_STRIKETHROUGH;
    if (self.extensionSuperscript)
        flags |= HOEDOWN_EXT_SUPERSCRIPT;
    if (self.extensionTables)
        flags |= HOEDOWN_EXT_TABLES;
    if (self.extensionUnderline)
        flags |= HOEDOWN_EXT_UNDERLINE;
    if (self.htmlMathJax)
        flags |= HOEDOWN_EXT_MATH;
    if (self.htmlMathJaxInlineDollar)
        flags |= HOEDOWN_EXT_MATH_EXPLICIT;
    return flags;
}

- (int)rendererFlags
{
    int flags = 0;
    if (self.htmlTaskList)
        flags |= HOEDOWN_HTML_USE_TASK_LIST;
    if (self.htmlLineNumbers)
        flags |= HOEDOWN_HTML_BLOCKCODE_LINE_NUMBERS;
    if (self.htmlHardWrap)
        flags |= HOEDOWN_HTML_HARD_WRAP;
    if (self.htmlCodeBlockAccessory == MPCodeBlockAccessoryCustom)
        flags |= HOEDOWN_HTML_BLOCKCODE_INFORMATION;
    return flags;
}
@end


@interface MPDocument ()
    <NSSplitViewDelegate, NSTextViewDelegate,
     WKNavigationDelegate, WKScriptMessageHandler,
     MPAutosaving, MPRendererDataSource, MPRendererDelegate>

typedef NS_ENUM(NSUInteger, MPWordCountType) {
    MPWordCountTypeWord,
    MPWordCountTypeCharacter,
    MPWordCountTypeCharacterNoSpaces,
};

@property (weak) IBOutlet NSToolbar *toolbar;
@property (weak) IBOutlet MPDocumentSplitView *splitView;
@property (weak) IBOutlet NSView *editorContainer;
@property (weak) IBOutlet MPEditorView *editor;
@property (weak) IBOutlet NSLayoutConstraint *editorPaddingBottom;
@property (weak) IBOutlet NSView *previewPlaceholder;
@property (weak) WKWebView *preview;
@property (strong) WKNavigation *previewNavigation;
@property (copy) NSArray<NSURL *> *previewScriptURLs;
@property (weak) IBOutlet NSPopUpButton *wordCountWidget;
@property (strong) IBOutlet MPToolbarController *toolbarController;
@property (copy, nonatomic) NSString *autosaveName;
@property (strong) HGMarkdownHighlighter *highlighter;
@property (strong) MPRenderer *renderer;
@property CGFloat previousSplitRatio;
@property BOOL manualRender;
@property (copy) NSString *activeEditorTheme;
@property BOOL adaptive;
@property BOOL darkPalette;
@property BOOL scriptDark;
@property CGFloat zoom;
@property (strong) MPNavigator *navigator;
@property (weak) NSSplitViewItem *sidebar;
@property (copy) NSString *pendingFragment;
@property NSInteger currentHeading;
@property (copy) NSArray<NSNumber *> *headingOffsets;
@property (strong) MPPreviewSearch *searchBar;
@property (copy) NSURL *lastExportURL;
@property (copy) NSDictionary *lastExportAttributes;
@property BOOL lastExportPDF;
@property BOOL lastExportStyles;
@property BOOL lastExportHighlighting;
@property (strong) NSMutableArray<dispatch_block_t> *pendingHTML;
@property (strong) NSMutableArray<dispatch_block_t> *pendingPrint;
@property BOOL scrollRefreshScheduled;
@property BOOL isPreviewReady;
@property (strong) NSURL *currentBaseUrl;
@property CGFloat lastPreviewScrollTop;
@property (nonatomic, readonly) BOOL needsHtml;
@property (nonatomic) NSUInteger totalWords;
@property (nonatomic) NSUInteger totalCharacters;
@property (nonatomic) NSUInteger totalCharactersNoSpaces;
@property (strong) NSMenuItem *wordsMenuItem;
@property (strong) NSMenuItem *charMenuItem;
@property (strong) NSMenuItem *charNoSpacesMenuItem;
@property (nonatomic) BOOL needsToUnregister;
@property (strong) NSArray<NSNumber *> *webViewHeaderLocations;
@property (strong) NSArray<NSNumber *> *editorHeaderLocations;
// 预览尺寸和背景颜色由 WKWebView 异步返回。
@property CGFloat cachedPreviewContentHeight;
@property CGFloat cachedPreviewVisibleHeight;
@property (strong) NSColor *cachedPreviewBackgroundColor;

// Store file content in initializer until nib is loaded.
@property (copy) NSString *loadedString;
@property (copy) NSString *lastDiskText;
@property (copy) NSString *writingText;

- (void)scaleWebview;
- (void)syncScrollers;
- (void)invalidateScrollPositions;

@end


@implementation MPDocument

#pragma mark - Accessor

- (MPPreferences *)preferences
{
    return [MPPreferences sharedInstance];
}

- (NSString *)markdown
{
    return self.loadedString ?: self.editor.string;
}

- (void)setMarkdown:(NSString *)markdown
{
    self.loadedString = markdown ?: @"";
    [self reloadFromLoadedString];
}

- (NSString *)html
{
    return self.renderer.currentHtml;
}

- (BOOL)toolbarVisible
{
    return self.windowForSheet.toolbar.visible;
}

- (BOOL)previewVisible
{
    return (self.preview.frame.size.width != 0.0);
}

- (BOOL)editorVisible
{
    return (self.editorContainer.frame.size.width != 0.0);
}

- (BOOL)needsHtml
{
    if (self.preferences.markdownManualRender)
        return NO;
    return (self.previewVisible || (self.sidebar && !self.sidebar.collapsed) || self.preferences.editorShowWordCount);
}

- (void)setTotalWords:(NSUInteger)value
{
    _totalWords = value;
    NSString *key = NSLocalizedString(@"WORDS_PLURAL_STRING", @"");
    NSInteger rule = kJJPluralFormRule.integerValue;
    self.wordsMenuItem.title =
        [JJPluralForm pluralStringForNumber:value withPluralForms:key
                            usingPluralRule:rule localizeNumeral:NO];
}

- (void)setTotalCharacters:(NSUInteger)value
{
    _totalCharacters = value;
    NSString *key = NSLocalizedString(@"CHARACTERS_PLURAL_STRING", @"");
    NSInteger rule = kJJPluralFormRule.integerValue;
    self.charMenuItem.title =
        [JJPluralForm pluralStringForNumber:value withPluralForms:key
                            usingPluralRule:rule localizeNumeral:NO];
}

- (void)setTotalCharactersNoSpaces:(NSUInteger)value
{
    _totalCharactersNoSpaces = value;
    NSString *key = NSLocalizedString(@"CHARACTERS_NO_SPACES_PLURAL_STRING",
                                      @"");
    NSInteger rule = kJJPluralFormRule.integerValue;
    self.charNoSpacesMenuItem.title =
        [JJPluralForm pluralStringForNumber:value withPluralForms:key
                            usingPluralRule:rule localizeNumeral:NO];
}

- (void)setAutosaveName:(NSString *)autosaveName
{
    _autosaveName = autosaveName;
    self.splitView.autosaveName = autosaveName;
}


#pragma mark - Override

- (instancetype)init
{
    self = [super init];
    if (!self)
        return nil;

    self.isPreviewReady = NO;
    self.previousSplitRatio = -1.0;
    self.zoom = 1;
    
    return self;
}

- (NSString *)windowNibName
{
    return @"MPDocument";
}

- (void)windowControllerDidLoadNib:(NSWindowController *)controller
{
    [super windowControllerDidLoadNib:controller];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // All files use their absolute path to keep their window states.
    NSString *autosaveName = kMPDefaultAutosaveName;
    if (self.fileURL)
        autosaveName = self.fileURL.absoluteString;
    if ([defaults boolForKey:@"openInTabs"])
        controller.window.tabbingMode = NSWindowTabbingModePreferred;
    controller.window.frameAutosaveName = autosaveName;
    self.autosaveName = autosaveName;

    // Perform initial resizing manually because for some reason untitled
    // documents do not pick up the autosaved frame automatically in 10.10.
    NSString *rectString = MPRectStringForAutosaveName(autosaveName);
    if (!rectString)
        rectString = MPRectStringForAutosaveName(kMPDefaultAutosaveName);
    if (rectString)
        [controller.window setFrameFromString:rectString];

    self.highlighter =
        [[HGMarkdownHighlighter alloc] initWithTextView:self.editor
                                           waitInterval:0.0];
    self.renderer = [[MPRenderer alloc] init];
    self.renderer.dataSource = self;
    self.renderer.delegate = self;
    self.renderer.rendererFlags = self.documentRendererFlags;
    self.manualRender = self.preferences.markdownManualRender;

    for (NSString *key in MPEditorPreferencesToObserve())
    {
        [defaults addObserver:self forKeyPath:key
                      options:NSKeyValueObservingOptionNew context:NULL];
    }
    for (NSString *key in MPEditorKeysToObserve())
    {
        [self.editor addObserver:self forKeyPath:key
                         options:NSKeyValueObservingOptionNew context:NULL];
    }

    self.editor.postsFrameChangedNotifications = YES;

    WKWebViewConfiguration *configuration = [[WKWebViewConfiguration alloc] init];
    configuration.defaultWebpagePreferences.allowsContentJavaScript = NO;
    configuration.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    WKUserContentController *content = configuration.userContentController;
    [content addScriptMessageHandler:self contentWorld:WKContentWorld.defaultClientWorld
                                name:@"previewScroll"];

    NSView *placeholder = self.previewPlaceholder;
    WKWebView *preview = [[WKWebView alloc] initWithFrame:placeholder.frame
                                           configuration:configuration];
    preview.translatesAutoresizingMaskIntoConstraints =
        placeholder.translatesAutoresizingMaskIntoConstraints;
    preview.autoresizingMask = placeholder.autoresizingMask;
    preview.navigationDelegate = self;
    [self.splitView replaceSubview:placeholder with:preview];
    self.preview = preview;
    [self setupSidebarInWindow:controller.window];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(scheduleExternalReload:)
                   name:NSApplicationDidBecomeActiveNotification object:NSApp];
    [center addObserver:self selector:@selector(editorTextDidChange:)
                   name:NSTextDidChangeNotification object:self.editor];
    [center addObserver:self selector:@selector(userDefaultsDidChange:)
                   name:NSUserDefaultsDidChangeNotification
                 object:[NSUserDefaults standardUserDefaults]];
    [center addObserver:self selector:@selector(editorBoundsDidChange:)
                   name:NSViewBoundsDidChangeNotification
                 object:self.editor.enclosingScrollView.contentView];
    [center addObserver:self selector:@selector(editorFrameDidChange:)
                   name:NSViewFrameDidChangeNotification object:self.editor];
    [center addObserver:self selector:@selector(didRequestEditorReload:)
                   name:MPDidRequestEditorSetupNotification object:nil];
    [center addObserver:self selector:@selector(didRequestPreviewReload:)
                   name:MPDidRequestPreviewRenderNotification object:nil];
    [NSApp addObserver:self forKeyPath:@"effectiveAppearance" options:0 context:NULL];
    self.needsToUnregister = YES;

    self.wordsMenuItem = [[NSMenuItem alloc] initWithTitle:@"" action:NULL
                                             keyEquivalent:@""];
    self.charMenuItem = [[NSMenuItem alloc] initWithTitle:@"" action:NULL
                                            keyEquivalent:@""];
    self.charNoSpacesMenuItem = [[NSMenuItem alloc] initWithTitle:@""
                                                           action:NULL
                                                    keyEquivalent:@""];

    NSPopUpButton *wordCountWidget = self.wordCountWidget;
    [wordCountWidget removeAllItems];
    [wordCountWidget.menu addItem:self.wordsMenuItem];
    [wordCountWidget.menu addItem:self.charMenuItem];
    [wordCountWidget.menu addItem:self.charNoSpacesMenuItem];
    [wordCountWidget selectItemAtIndex:self.preferences.editorWordCountType];
    wordCountWidget.alphaValue = 0.9;
    wordCountWidget.hidden = !self.preferences.editorShowWordCount;
    wordCountWidget.enabled = NO;

    // These needs to be queued until after the window is shown, so that editor
    // can have the correct dimention for size-limiting and stuff. See
    // https://github.com/uranusjr/macdown/issues/236
    [[NSOperationQueue mainQueue] addOperationWithBlock:^{
        if (!self.needsToUnregister)
            return;
        [self setupEditor:nil];
        NSInteger layout = [defaults integerForKey:@"openLayout"];
        if (layout == 1 && (!self.previewVisible || !self.editorVisible))
            [self setSplitViewDividerLocation:0.5];
        if (layout == 2 && self.previewVisible) [self togglePreviewPane:nil];
        if (layout == 3) [self showPreviewOnly];
        [self redrawDivider];
        [self reloadFromLoadedString];
    }];
}

- (void)reloadFromLoadedString
{
    if (self.loadedString && self.editor && self.renderer && self.highlighter)
    {
        self.editor.string = self.loadedString;
        self.loadedString = nil;
        [self.renderer parseAndRenderNow];
        [self.highlighter parseAndHighlightNow];
    }
}

- (void)close
{
    if (self.needsToUnregister) 
    {
        // Close can be called multiple times, but this can only be done once.
        // http://www.cocoabuilder.com/archive/cocoa/240166-nsdocument-close-method-calls-itself.html
        self.needsToUnregister = NO;

        // Need to cleanup these so that callbacks won't crash the app.
        [NSObject cancelPreviousPerformRequestsWithTarget:self];
        if (self.searchBar.view.window) [self.searchBar hide];
        self.searchBar = nil;
        [self.sidebar removeObserver:self forKeyPath:@"collapsed"];
        self.navigator = nil;
        [NSApp removeObserver:self forKeyPath:@"effectiveAppearance"];
        [self.highlighter deactivate];
        self.highlighter.targetTextView = nil;
        self.highlighter = nil;
        self.renderer = nil;
        self.pendingHTML = nil;
        self.isPreviewReady = NO;
        [self finishPendingPrint];
        self.preview.navigationDelegate = nil;
        [self.preview stopLoading];
        self.previewNavigation = nil;
        [self.preview.configuration.userContentController removeAllScriptMessageHandlers];
        [[NSNotificationCenter defaultCenter] removeObserver:self];

        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

        for (NSString *key in MPEditorPreferencesToObserve())
            [defaults removeObserver:self forKeyPath:key];
        for (NSString *key in MPEditorKeysToObserve())
            [self.editor removeObserver:self forKeyPath:key];
    }

    [super close];
}

+ (BOOL)autosavesInPlace
{
    return YES;
}

+ (NSArray *)writableTypes
{
    return @[@"net.daringfireball.markdown"];
}

- (void)setFileURL:(NSURL *)url
{
    NSURL *oldURL = self.fileURL;
    [super setFileURL:url];
    if (self.renderer && ![oldURL isEqual:self.fileURL])
        [self.renderer render];
}

- (BOOL)isDocumentEdited
{
    // Prevent save dialog on an unnamed, empty document. The file will still
    // show as modified (because it is), but no save dialog will be presented
    // when the user closes it.
    if (!self.presentedItemURL && !self.editor.string.length)
        return NO;
    return [super isDocumentEdited];
}

- (BOOL)writeToURL:(NSURL *)url ofType:(NSString *)typeName
             error:(NSError *__autoreleasing *)outError
{
    if (self.preferences.editorEnsuresNewlineAtEndOfFile)
    {
        NSCharacterSet *newline = [NSCharacterSet newlineCharacterSet];
        NSString *text = self.editor.string;
        NSUInteger end = text.length;
        if (end && ![newline characterIsMember:[text characterAtIndex:end - 1]])
        {
            NSRange selection = self.editor.selectedRange;
            [self.editor insertText:@"\n" replacementRange:NSMakeRange(end, 0)];
            self.editor.selectedRange = selection;
        }
    }
    return [super writeToURL:url ofType:typeName error:outError];
}

- (BOOL)writeSafelyToURL:(NSURL *)url ofType:(NSString *)typeName
        forSaveOperation:(NSSaveOperationType)operation error:(NSError **)error
{
    // Only advance the baseline after AppKit commits the actual document.
    // Saving a copy or an autosave recovery file leaves the original unchanged.
    self.writingText = nil;
    BOOL saved = [super writeSafelyToURL:url ofType:typeName forSaveOperation:operation error:error];
    if (saved && (operation == NSSaveOperation || operation == NSSaveAsOperation ||
                  operation == NSAutosaveInPlaceOperation || operation == NSAutosaveAsOperation))
        self.lastDiskText = self.writingText;
    self.writingText = nil;
    return saved;
}

- (NSData *)dataOfType:(NSString *)typeName error:(NSError **)outError
{
    // Capture the exact text being serialized, including any final newline.
    NSString *text = self.markdown.copy;
    self.writingText = text;
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

- (BOOL)readFromURL:(NSURL *)url ofType:(NSString *)typeName error:(NSError **)outError
{
    if (![super readFromURL:url ofType:typeName error:outError])
        return NO;
    // 读取完成前 self.fileURL 可能尚未赋值。另存为由 AppKit 登记最终路径。
    [NSDocumentController.sharedDocumentController mp_noteNewRecentDocumentURL:url];
    return YES;
}

- (BOOL)readFromData:(NSData *)data ofType:(NSString *)typeName
               error:(NSError **)outError
{
    NSString *content = [[NSString alloc] initWithData:data
                                              encoding:NSUTF8StringEncoding];
    if (!content)
    {
        if (outError)
            *outError = [NSError errorWithDomain:NSCocoaErrorDomain
                                            code:NSFileReadInapplicableStringEncodingError
                                        userInfo:nil];
        return NO;
    }

    self.lastDiskText = content;
    self.markdown = content;
    return YES;
}

- (BOOL)prepareSavePanel:(NSSavePanel *)savePanel
{
    savePanel.extensionHidden = NO;
    if (self.fileURL && self.fileURL.isFileURL)
    {
        NSString *path = self.fileURL.path;

        // Use path of parent directory if this is a file. Otherwise this is it.
        BOOL isDir = NO;
        BOOL exists = [[NSFileManager defaultManager] fileExistsAtPath:path
                                                           isDirectory:&isDir];
        if (!exists || !isDir)
            path = [path stringByDeletingLastPathComponent];

        savePanel.directoryURL = [NSURL fileURLWithPath:path];
    }
    else
    {
        // Suggest a file name for new documents.
        NSString *fileName = self.presumedFileName;
        if (fileName.length)
            savePanel.nameFieldStringValue = [fileName hasExtension:@"md"] ? fileName :
                [fileName stringByAppendingPathExtension:@"md"];
    }
    
    NSMutableOrderedSet *types = [NSMutableOrderedSet orderedSet];
    for (NSDictionary *docType in NSBundle.mainBundle.infoDictionary[@"CFBundleDocumentTypes"])
    {
        for (NSString *extension in docType[@"CFBundleTypeExtensions"])
        {
            UTType *type = [UTType typeWithFilenameExtension:extension];
            if (type)
                [types addObject:type];
        }
    }
    savePanel.allowedContentTypes = types.array;
    savePanel.allowsOtherFileTypes = YES; // Allow all extensions.
    
    return [super prepareSavePanel:savePanel];
}

// 手动预览、隐藏预览或刚完成编辑时，先等待编辑器当前内容的解析结果。
- (void)withCurrentHTML:(dispatch_block_t)action
{
    if (self.renderer.hasCurrentHTML)
    {
        action();
        return;
    }
    if (!self.pendingHTML)
        self.pendingHTML = [NSMutableArray array];
    [self.pendingHTML addObject:action];
    [self.renderer parseAndRenderNow];
}

- (void)finishPendingPrint
{
    NSArray *actions = self.pendingPrint;
    self.pendingPrint = nil;
    for (dispatch_block_t action in actions)
        action();
}

- (void)printDocumentWithSettings:(NSDictionary *)settings
                   showPrintPanel:(BOOL)showPrintPanel delegate:(id)delegate
                 didPrintSelector:(SEL)selector contextInfo:(void *)context
{
    dispatch_block_t print = ^{
        if (self.isPreviewReady)
        {
            [super printDocumentWithSettings:settings showPrintPanel:showPrintPanel
                delegate:delegate didPrintSelector:selector contextInfo:context];
            return;
        }
        // 在 AppKit 接管打印前关闭文档或加载失败，也要完成调用方的请求。
        if (!selector || ![delegate respondsToSelector:selector])
            return;
        NSMethodSignature *signature = [delegate methodSignatureForSelector:selector];
        NSInvocation *completion = [NSInvocation invocationWithMethodSignature:signature];
        completion.selector = selector;
        NSDocument *document = self;
        BOOL printed = NO;
        void *info = context;
        [completion setArgument:&document atIndex:2];
        [completion setArgument:&printed atIndex:3];
        [completion setArgument:&info atIndex:4];
        [completion invokeWithTarget:delegate];
    };
    if (!self.preview || (self.isPreviewReady && self.renderer.hasCurrentHTML))
    {
        print();
        return;
    }

    if (!self.pendingPrint)
        self.pendingPrint = [NSMutableArray array];
    [self.pendingPrint addObject:print];
    if (!self.renderer.hasCurrentHTML || !self.previewNavigation)
        [self.renderer parseAndRenderNow];
}

- (NSPrintOperation *)printOperationWithSettings:(NSDictionary *)printSettings
                                           error:(NSError *__autoreleasing *)e
{
    if (!self.isPreviewReady)
    {
        if (e)
            *e = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError
                                userInfo:nil];
        return nil;
    }

    NSPrintInfo *info = [(self.printInfo ?: NSPrintInfo.sharedPrintInfo) copy];
    info.horizontallyCentered = NO;
    info.verticallyCentered = NO;
    [info.dictionary addEntriesFromDictionary:printSettings];

    // WebKit 的打印视图初始尺寸为零，需要先设置纸张尺寸。
    NSPrintOperation *op = [self.preview printOperationWithPrintInfo:info];
    op.view.frame = NSMakeRect(0, 0, info.paperSize.width, info.paperSize.height);
    op.canSpawnSeparateThread = YES;
    return op;
}

- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item
{
    BOOL result = [super validateUserInterfaceItem:item];
    SEL action = item.action;
    if (action == @selector(editTable:))
        return self.editorVisible && self.editor.isEditable;
    if (action == @selector(repeatExport:))
    {
        if ([(id)item isKindOfClass:NSMenuItem.class])
            ((NSMenuItem *)item).title = self.lastExportURL ? [NSString stringWithFormat:
                NSLocalizedString(@"Export Again to “%@”", nil), self.lastExportURL.lastPathComponent] :
                NSLocalizedString(@"Export Again", nil);
        return self.lastExportURL != nil;
    }
    if (action == @selector(previousHeading:) || action == @selector(nextHeading:))
        return self.headingOffsets.count > 0 && self.renderer.hasCurrentHTML;
    if (action == @selector(toggleLineNumbers:) || action == @selector(toggleInvisibles:))
    {
        BOOL checked = [NSUserDefaults.standardUserDefaults boolForKey:
                action == @selector(toggleLineNumbers:) ? @"editorLineNumbers" : @"showInvisibles"];
        if ([(id)item isKindOfClass:NSMenuItem.class])
            ((NSMenuItem *)item).state = checked ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    if (action == @selector(zoomDocumentIn:) || action == @selector(zoomDocumentOut:) ||
        action == @selector(zoomDocumentActual:) || action == @selector(goToSourceLine:) ||
        action == @selector(findInPreview:)) return YES;
    if (action == @selector(toggleToolbar:))
    {
        NSMenuItem *it = ((NSMenuItem *)item);
        it.title = self.toolbarVisible ?
            NSLocalizedString(@"Hide Toolbar",
                              @"Toggle reveal toolbar") :
            NSLocalizedString(@"Show Toolbar",
                              @"Toggle reveal toolbar");
    }
    else if (action == @selector(togglePreviewPane:))
    {
        NSMenuItem *it = ((NSMenuItem *)item);
        it.title = self.previewVisible ?
            NSLocalizedString(@"Hide Preview Pane",
                              @"Toggle preview pane menu item") :
            NSLocalizedString(@"Restore Preview Pane",
                              @"Toggle preview pane menu item");

    }
    else if (action == @selector(toggleEditorPane:))
    {
        NSMenuItem *it = (NSMenuItem*)item;
        it.title = self.editorVisible ?
        NSLocalizedString(@"Hide Editor Pane",
                          @"Toggle editor pane menu item") :
        NSLocalizedString(@"Restore Editor Pane",
                          @"Toggle editor pane menu item");
    }
    return result;
}


#pragma mark - NSSplitViewDelegate

- (void)splitViewDidResizeSubviews:(NSNotification *)notification
{
    [self redrawDivider];
    self.editor.editable = self.editorVisible;
    [self invalidateScrollPositions];
}


#pragma mark - NSTextViewDelegate

- (BOOL)textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector
{
    if (commandSelector == @selector(insertTab:))
        return ![self textViewShouldInsertTab:textView];
    else if (commandSelector == @selector(insertBacktab:))
        return ![self textViewShouldInsertBacktab:textView];
    else if (commandSelector == @selector(insertNewline:))
        return ![self textViewShouldInsertNewline:textView];
    else if (commandSelector == @selector(deleteBackward:))
        return ![self textViewShouldDeleteBackward:textView];
    else if (commandSelector == @selector(moveToLeftEndOfLine:))
        return ![self textViewShouldMoveToLeftEndOfLine:textView];
    return NO;
}

- (NSArray<NSTextCheckingResult *> *)textView:(NSTextView *)view
                          didCheckTextInRange:(NSRange)range
                                        types:(NSTextCheckingTypes)types
                                      options:(NSDictionary *)options
                                      results:(NSArray<NSTextCheckingResult *> *)results
                                  orthography:(NSOrthography *)orthography
                                    wordCount:(NSInteger)wordCount
{
    if (!(types & NSTextCheckingTypeDash) || !results.count)
        return results;
    return [MPTableEditor filterSubstitutions:results inText:view.string];
}

- (BOOL)textView:(NSTextView *)textView shouldChangeTextInRange:(NSRange)range
                                              replacementString:(NSString *)str
{
    // Ignore if this originates from an IM marked text commit event.
    if (NSIntersectionRange(textView.markedRange, range).length)
        return YES;

    if (self.preferences.editorCompleteMatchingCharacters)
    {
        BOOL strikethrough = self.preferences.extensionStrikethough;
        if ([textView completeMatchingCharactersForTextInRange:range
                                                    withString:str
                                          strikethroughEnabled:strikethrough])
            return NO;
    }
    
	// For every change, set the typing attributes
	if (range.location > 0) {
		NSRange prevRange = range;
		prevRange.location -= 1;
		prevRange.length = 1;

		NSDictionary *attr = [[textView attributedString] fontAttributesInRange:prevRange];
		[textView setTypingAttributes:attr];
	}

    return YES;
}

#pragma mark - Fake NSTextViewDelegate

- (BOOL)textViewShouldInsertTab:(NSTextView *)textView
{
    if (textView.selectedRange.length != 0)
    {
        [self indent:nil];
        return NO;
    }
    else if (self.preferences.editorConvertTabs)
    {
        [textView insertSpacesForTab];
        return NO;
    }
    return YES;
}

- (BOOL)textViewShouldInsertBacktab:(NSTextView *)textView
{
    [self unindent:nil];
    return NO;
}

- (BOOL)textViewShouldInsertNewline:(NSTextView *)textView
{
    if ([textView insertMappedContent])
        return NO;

    BOOL inserts = self.preferences.editorInsertPrefixInBlock;
    if (inserts && [textView completeNextListItem:
            self.preferences.editorAutoIncrementNumberedLists])
        return NO;
    if (inserts && [textView completeNextBlockquoteLine])
        return NO;
    if ([textView completeNextIndentedLine])
        return NO;
    return YES;
}

- (BOOL)textViewShouldDeleteBackward:(NSTextView *)textView
{
    NSRange selectedRange = textView.selectedRange;
    if (selectedRange.length || textView.hasMarkedText || !textView.isEditable)
        return YES;
    if (self.preferences.editorCompleteMatchingCharacters)
    {
        NSUInteger location = selectedRange.location;
        if ([textView deleteMatchingCharactersAround:location])
            return NO;
    }
    if (self.preferences.editorConvertTabs)
    {
        NSUInteger location = selectedRange.location;
        if ([textView unindentForSpacesBefore:location])
            return NO;
    }
    return YES;
}

- (BOOL)textViewShouldMoveToLeftEndOfLine:(NSTextView *)textView
{
    if (!self.preferences.editorSmartHome)
        return YES;
    NSUInteger cur = textView.selectedRange.location;
    NSUInteger location =
        [textView.string locationOfFirstNonWhitespaceCharacterInLineBefore:cur];
    if (location == cur || cur == 0)
        return YES;
    else if (cur >= textView.string.length)
        cur = textView.string.length - 1;

    // We don't want to jump rows when the line is wrapped. (#103)
    // If the line is wrapped, the target will be higher than the current glyph.
    NSLayoutManager *manager = textView.layoutManager;
    NSTextContainer *container = textView.textContainer;
    NSRange targetGlyphs = [manager glyphRangeForCharacterRange:NSMakeRange(location, 1)
                                           actualCharacterRange:NULL];
    NSRange currentGlyphs = [manager glyphRangeForCharacterRange:NSMakeRange(cur, 1)
                                            actualCharacterRange:NULL];
    NSRect targetRect = [manager boundingRectForGlyphRange:targetGlyphs inTextContainer:container];
    NSRect currentRect = [manager boundingRectForGlyphRange:currentGlyphs inTextContainer:container];
    if (targetRect.origin.y != currentRect.origin.y)
        return YES;

    textView.selectedRange = NSMakeRange(location, 0);
    return NO;
}


#pragma mark - WKNavigationDelegate

- (void)previewDidFinishLoadingContent
{
    [self updateOutline];
    [self scaleWebview];
    if (self.preferences.editorSyncScrolling)
        [self invalidateScrollPositions];
    else
    {
        NSString *js = [NSString stringWithFormat:
            @"window.scrollTo(0, %f);", self.lastPreviewScrollTop];
        [self.preview evaluateJavaScript:js completionHandler:nil];
    }
    [self updatePreviewBackgroundColorCache];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation
{
    if (navigation != self.previewNavigation)
        return;

    // 导航结束时本地图表和公式仍可能在排版，打印与滚动同步要使用最终尺寸。
    __weak typeof(self) weakSelf = self;
    NSString *ready = @"await Promise.allSettled([window.macDownDiagrams,"
                       @"window.MathJax?.startup?.promise]);";
    [webView callAsyncJavaScript:ready arguments:nil inFrame:nil
        inContentWorld:WKContentWorld.defaultClientWorld
        completionHandler:^(id result, NSError *error) {
            typeof(self) document = weakSelf;
            if (!document || navigation != document.previewNavigation)
                return;
            document.isPreviewReady = YES;
            [document previewDidFinishLoadingContent];
            if (document.preferences.editorShowWordCount)
                [document updateWordCount];
            if (document.pendingPrint.count && document.renderer.hasCurrentHTML)
                [document finishPendingPrint];
        }];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation
       withError:(NSError *)error
{
    if (navigation != self.previewNavigation)
        return;
    self.previewNavigation = nil;
    self.isPreviewReady = NO;
    [self finishPendingPrint];
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation
       withError:(NSError *)error
{
    [self webView:webView didFailNavigation:navigation withError:error];
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView
{
    if (self.isPreviewReady)
        [self.renderer render];
    else
    {
        self.previewNavigation = nil;
        [self finishPendingPrint];
    }
}

- (void)webView:(WKWebView *)webView
    decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction
                    decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler
{
    NSURL *url = navigationAction.request.URL;
    BOOL samePage = [self isCurrentBaseUrl:url];
    if (navigationAction.navigationType == WKNavigationTypeLinkActivated &&
        navigationAction.sourceFrame.isMainFrame)
    {
        BOOL anchor = samePage && url.fragment.length;
        decisionHandler(anchor ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
        if (anchor && self.preferences.editorSyncScrolling)
            [self navigateToFragment:[NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:YES].fragment];
        else if (!samePage && url)
            [self openOrCreateFileForUrl:url];
        return;
    }

    // 只加载应用提交的预览页面，文档中的表单和子页面不能替换预览。
    BOOL preview = navigationAction.targetFrame.isMainFrame &&
        navigationAction.navigationType == WKNavigationTypeOther &&
        (samePage || [url.absoluteString isEqualToString:@"about:blank"]);
    decisionHandler(preview ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}


#pragma mark - WKScriptMessageHandler

- (void)userContentController:(WKUserContentController *)userContentController
       didReceiveScriptMessage:(WKScriptMessage *)message
{
    if (!message.frameInfo.isMainFrame || !self.isPreviewReady)
        return;
    if ([message.name isEqualToString:@"previewScroll"] &&
        [message.body isKindOfClass:NSNumber.class])
        self.lastPreviewScrollTop = [message.body doubleValue];
}


#pragma mark - MPRendererDataSource

- (NSString *)rendererMarkdown:(MPRenderer *)renderer
{
    return self.editor.string;
}

- (NSString *)rendererHTMLTitle:(MPRenderer *)renderer
{
    NSString *n = self.fileURL.lastPathComponent.stringByDeletingPathExtension;
    return n ? n : @"";
}


#pragma mark - MPRendererDelegate

// The Help menu opens a private, editable copy. Keep the examples readable
// without changing how other documents (including a user's help.md) render.
- (BOOL)isUsageGuide
{
    NSURL *url = self.fileURL;
    return [url.lastPathComponent isEqualToString:@"help.md"] &&
        [url.URLByDeletingLastPathComponent.path isEqualToString:MPExampleDirectory().path];
}

- (int)documentRendererFlags
{
    return self.preferences.rendererFlags | (self.isUsageGuide ? HOEDOWN_HTML_USE_TASK_LIST : 0);
}

- (int)rendererExtensions:(MPRenderer *)renderer
{
    int flags = self.preferences.extensionFlags;
    if (self.isUsageGuide)
        flags |= HOEDOWN_EXT_MATH | HOEDOWN_EXT_TABLES | HOEDOWN_EXT_FENCED_CODE | HOEDOWN_EXT_FOOTNOTES;
    return flags;
}

- (BOOL)rendererHasSmartyPants:(MPRenderer *)renderer
{
    return self.preferences.extensionSmartyPants;
}

- (BOOL)rendererRendersTOC:(MPRenderer *)renderer
{
    return self.preferences.htmlRendersTOC;
}

- (NSString *)rendererStyleName:(MPRenderer *)renderer
{
    return [MPThemes current:1];
}

- (BOOL)rendererDetectsFrontMatter:(MPRenderer *)renderer
{
    return self.preferences.htmlDetectFrontMatter;
}

- (BOOL)rendererHasSyntaxHighlighting:(MPRenderer *)renderer
{
    return self.preferences.htmlSyntaxHighlighting || self.isUsageGuide;
}

- (BOOL)rendererHasMermaid:(MPRenderer *)renderer
{
    return self.preferences.htmlMermaid || self.isUsageGuide;
}

- (BOOL)rendererHasGraphviz:(MPRenderer *)renderer
{
    return self.preferences.htmlGraphviz || self.isUsageGuide;
}

- (MPCodeBlockAccessoryType)rendererCodeBlockAccesory:(MPRenderer *)renderer
{
    return self.preferences.htmlCodeBlockAccessory;
}

- (BOOL)rendererHasMathJax:(MPRenderer *)renderer
{
    return self.preferences.htmlMathJax || self.isUsageGuide;
}

- (NSString *)rendererHighlightingThemeName:(MPRenderer *)renderer
{
    return [MPThemes current:2];
}

- (void)updatePreviewScripts:(NSArray<NSURL *> *)urls
{
    BOOL dark = MPThemes.followsPalette && MPThemes.isDark;
    if (self.scriptDark == dark && [self.previewScriptURLs isEqualToArray:urls])
        return;
    self.scriptDark = dark;
    self.previewScriptURLs = urls;
    WKUserContentController *content = self.preview.configuration.userContentController;
    [content removeAllUserScripts];
    // 只注入应用资源，Markdown 提供的 HTML 和应用脚本不共享 JavaScript 环境。
    void (^addScript)(NSString *) = ^(NSString *source) {
        [content addUserScript:[[WKUserScript alloc] initWithSource:source
            injectionTime:WKUserScriptInjectionTimeAtDocumentEnd
            forMainFrameOnly:YES inContentWorld:WKContentWorld.defaultClientWorld]];
    };
    if (dark)
        addScript(@"window.macDownDark = true;");
    addScript(@"window.Prism = {manual: true};"
              @"window.addEventListener('scroll', () => {"
              @"window.webkit.messageHandlers.previewScroll.postMessage(window.scrollY);"
              @"}, {passive:true});");
    for (NSURL *url in urls)
        addScript(MPReadFileOfPath(url.path));
    addScript(@"if (window.Prism.highlightAll) window.Prism.highlightAll();");
}

- (void)renderer:(MPRenderer *)renderer didProduceHTMLOutput:(NSString *)html
{
    // 用目录作为基准地址，在只读目录和未保存的文档中也能解析相对路径。
    self.headingOffsets = nil;
    self.currentHeading = -1;
    self.currentBaseUrl = self.fileURL.URLByDeletingLastPathComponent
        ?: self.preferences.htmlDefaultDirectoryUrl;
    self.isPreviewReady = NO;
    [self updatePreviewScripts:renderer.previewScriptURLs];
    self.previewNavigation = [self.preview loadHTMLString:html baseURL:self.currentBaseUrl];
    if (self.pendingHTML.count && renderer.hasCurrentHTML)
    {
        NSArray *actions = self.pendingHTML;
        self.pendingHTML = nil;
        for (dispatch_block_t action in actions)
            action();
    }
}


#pragma mark - Notification handler

- (void)presentedItemDidChange
{
    [super presentedItemDidChange];
    dispatch_async(dispatch_get_main_queue(), ^{ [self scheduleExternalReload:nil]; });
}

- (void)scheduleExternalReload:(NSNotification *)notification
{
    if (!self.needsToUnregister || !self.fileURL.isFileURL ||
        ![NSUserDefaults.standardUserDefaults boolForKey:@"reloadExternal"]) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reloadExternalFile) object:nil];
    [self performSelector:@selector(reloadExternalFile) withObject:nil afterDelay:0.15];
}

- (void)reloadExternalFile
{
    NSURL *url = self.fileURL;
    if (!self.needsToUnregister || !url.isFileURL || !self.fileType ||
        ![NSUserDefaults.standardUserDefaults boolForKey:@"reloadExternal"]) return;
    NSDate *date = [NSFileManager.defaultManager attributesOfItemAtPath:url.path error:nil].fileModificationDate;
    if (!date || [date isEqual:self.fileModificationDate]) return;
    // Undo grouping can delay AppKit’s change count past the first keystroke.
    // Only reload if the editor still matches the last successful read or save.
    if (self.isDocumentEdited || self.hasUnautosavedChanges || self.editor.hasMarkedText ||
        ![self.lastDiskText isEqualToString:self.markdown]) return;
    NSRange selection = self.editor.selectedRange;
    NSClipView *clip = self.editor.enclosingScrollView.contentView;
    NSPoint origin = clip.bounds.origin;
    NSError *error = nil;
    if (![self revertToContentsOfURL:url ofType:self.fileType error:&error])
    {
        NSLog(@"Unable to reload document: %@",error.localizedDescription);
        return;
    }
    NSUInteger pos = MIN(selection.location,self.editor.string.length);
    self.editor.selectedRange = NSMakeRange(pos, MIN(selection.length,self.editor.string.length-pos));
    NSRect bounds = clip.bounds;
    bounds.origin = origin;
    [clip scrollToPoint:[clip constrainBoundsRect:bounds].origin];
}

- (void)renderAfterEditing
{
    if (self.needsHtml && !self.renderer.hasCurrentHTML)
        [self.renderer parseAndRenderNow];
}

- (void)editorTextDidChange:(NSNotification *)notification
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(renderAfterEditing) object:nil];
    if (self.pendingHTML.count || self.pendingPrint.count)
        [self.renderer parseAndRenderNow];
    else if (!self.needsHtml)
        [self invalidateScrollPositions];
    else if (self.editor.string.length >= 64 * 1024)
    {
        // Coalesce typing bursts before copying the entire source to the parser.
        [self.renderer cancelPendingParse];
        [self performSelector:@selector(renderAfterEditing) withObject:nil afterDelay:0.12];
    }
    else
        [self.renderer parseAndRenderNow];
}

- (void)refreshAppearance
{
    BOOL dark = MPThemes.followsPalette && MPThemes.isDark;
    if (self.adaptive == MPThemes.followsPalette && self.darkPalette == dark &&
        [self.activeEditorTheme isEqual:[MPThemes current:0]])
        return;
    BOOL changed = self.darkPalette != dark;
    [self setupEditor:@"editorStyleName"];
    [self redrawDivider];
    if (changed)
        [self.renderer render];
    else
        [self.renderer renderIfPreferencesChanged];
}

- (void)userDefaultsDidChange:(NSNotification *)notification
{
    if (self.needsToUnregister && self.highlighter.isActive)
        [self refreshAppearance];
    MPRenderer *renderer = self.renderer;

    // Force update if we're switching from manual to auto, or renderer settings
    // changed.
    BOOL wasManual = self.manualRender;
    self.manualRender = self.preferences.markdownManualRender;
    int rendererFlags = self.documentRendererFlags;
    if ((wasManual && !self.manualRender) || renderer.rendererFlags != rendererFlags)
    {
        renderer.rendererFlags = rendererFlags;
        [renderer parseAndRenderNow];
    }
    else if (!self.fileURL && self.currentBaseUrl &&
             ![self.currentBaseUrl isEqual:self.preferences.htmlDefaultDirectoryUrl])
    {
        [renderer render];
    }
    else
    {
        [renderer renderIfPreferencesChanged];
    }
}

- (void)editorFrameDidChange:(NSNotification *)notification
{
    if (self.preferences.editorWidthLimited)
        [self adjustEditorInsets];
    [self invalidateScrollPositions];
}

- (void)editorBoundsDidChange:(NSNotification *)notification
{
    if (self.editor.enclosingScrollView.hasVerticalRuler)
        self.editor.enclosingScrollView.verticalRulerView.needsDisplay = YES;
    [self syncScrollers];
}

- (void)didRequestEditorReload:(NSNotification *)notification
{
    NSString *key =
        notification.userInfo[MPDidRequestEditorSetupNotificationKeyName];
    [self setupEditor:key];
}

- (void)didRequestPreviewReload:(NSNotification *)notification
{
    [self render:nil];
}

#pragma mark - KVO

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object
                        change:(NSDictionary *)change context:(void *)context
{
    if (object == self.sidebar)
    {
        if (!self.sidebar.collapsed)
        {
            if (self.renderer.hasCurrentHTML) [self updateOutline];
            else [self.renderer parseAndRenderNow];
        }
        return;
    }
    if (object == NSApp)
    {
        if (self.needsToUnregister && MPThemes.followsPalette)
            [self refreshAppearance];
        return;
    }
    if (object == self.editor)
    {
        if (!self.highlighter.isActive)
            return;
        id value = change[NSKeyValueChangeNewKey];
        NSString *preferenceKey = MPEditorPreferenceKeyWithValueKey(keyPath);
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults setObject:value forKey:preferenceKey];
    }
    else if (object == [NSUserDefaults standardUserDefaults])
    {
        if ([keyPath isEqualToString:@"editorSyncScrolling"])
            [self invalidateScrollPositions];
        else if (self.highlighter.isActive)
            [self setupEditor:keyPath];
        [self redrawDivider];
    }
}


#pragma mark - Editing and navigation

- (void)toggleLineNumbers:(id)sender
{
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setBool:![defaults boolForKey:@"editorLineNumbers"] forKey:@"editorLineNumbers"];
}

- (void)toggleInvisibles:(id)sender
{
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setBool:![defaults boolForKey:@"showInvisibles"] forKey:@"showInvisibles"];
}

- (void)goToSourceLine:(id)sender
{
    [self.editor.sourceLines presentInWindow:self.windowForSheet
                                    position:self.editor.selectedRange.location
                                        jump:^(NSInteger number) {
        if (!self.editorVisible) [self toggleEditorPane:nil];
        if (![self.editor goToLine:number]) NSBeep();
    }];
}

- (void)changeZoom:(CGFloat)factor
{
    self.zoom = MIN(4,MAX(0.5,factor));
    [self setupEditor:@"editorBaseFontInfo"];
}

- (void)zoomDocumentIn:(id)sender { [self changeZoom:self.zoom + 0.1]; }
- (void)zoomDocumentOut:(id)sender { [self changeZoom:self.zoom - 0.1]; }
- (void)zoomDocumentActual:(id)sender { [self changeZoom:1]; }

- (void)findInPreview:(id)sender
{
    if (!self.previewVisible) [self togglePreviewPane:nil];
    if (!self.searchBar) self.searchBar = [MPPreviewSearch new];
    [self.searchBar show:self.preview];
}

- (void)performFindPanelAction:(NSMenuItem *)item
{
    if (!self.previewVisible || [self.windowForSheet.firstResponder isEqual:self.editor])
    {
        [self.editor performFindPanelAction:item];
        return;
    }
    if (!self.searchBar.view.window)
        [self findInPreview:nil];
    else if (item.tag == NSTextFinderActionNextMatch || item.tag == NSTextFinderActionPreviousMatch)
        [self.searchBar find:item.tag == NSTextFinderActionPreviousMatch];
    else
        [self findInPreview:nil];
}

- (void)jumpToHeading:(NSInteger)index
{
    if (index < 0 || (NSUInteger)index >= self.headingOffsets.count || !self.renderer.hasCurrentHTML)
        return;
    self.currentHeading = index;
    NSNumber *offset = self.headingOffsets[index];
    if (self.editorVisible && offset.unsignedIntegerValue < self.editor.string.length)
    {
        self.editor.selectedRange = NSMakeRange(offset.unsignedIntegerValue,0);
        [self.editor scrollRangeToVisible:self.editor.selectedRange];
    }
    NSString *js = [NSString stringWithFormat:
        @"document.querySelectorAll('h1,h2,h3,h4,h5,h6')[%ld]?.scrollIntoView()", (long)index];
    [self.preview evaluateJavaScript:js completionHandler:nil];
}

- (void)navigateToFragment:(NSString *)fragment
{
    if (!fragment.length) return;
    if (!self.headingOffsets || !self.isPreviewReady || !self.renderer.hasCurrentHTML)
    {
        self.pendingFragment = fragment;
        if (self.renderer && (!self.previewNavigation || !self.renderer.hasCurrentHTML))
            [self.renderer parseAndRenderNow];
        return;
    }
    self.pendingFragment = nil;
    WKNavigation *navigation = self.previewNavigation;
    NSString *script = @"const el = document.getElementById(fragment);"
        @"if (!el) return -1;"
        @"const h = el.closest('h1,h2,h3,h4,h5,h6');"
        @"if (!h) { el.scrollIntoView(); return -1; }"
        @"return Array.from(document.querySelectorAll('h1,h2,h3,h4,h5,h6')).indexOf(h);";
    __weak typeof(self) weakSelf = self;
    [self.preview callAsyncJavaScript:script arguments:@{@"fragment":fragment.precomposedStringWithCanonicalMapping}
        inFrame:nil inContentWorld:WKContentWorld.defaultClientWorld completionHandler:^(id index, NSError *error) {
            typeof(self) doc = weakSelf;
            if (navigation == doc.previewNavigation && [index isKindOfClass:NSNumber.class])
                [doc jumpToHeading:[index integerValue]];
        }];
}

- (void)moveByHeading:(NSInteger)step
{
    NSInteger count = self.headingOffsets.count;
    NSInteger next = self.currentHeading + step;
    if (self.editorVisible)
    {
        NSUInteger cursor = self.editor.selectedRange.location;
        next = step > 0 ? 0 : count - 1;
        while (next >= 0 && next < count)
        {
            NSUInteger location = self.headingOffsets[next].unsignedIntegerValue;
            if (location == NSNotFound) { next = self.currentHeading + step; break; }
            if (step > 0 ? location > cursor : location < cursor) break;
            next += step;
        }
    }
    if (next < 0 || next >= count) { NSBeep(); return; }
    [self jumpToHeading:next];
}

- (IBAction)previousHeading:(id)sender { [self moveByHeading:-1]; }
- (IBAction)nextHeading:(id)sender { [self moveByHeading:1]; }

- (void)updateOutline
{
    if (!self.isPreviewReady || !self.renderer.hasCurrentHTML) return;
    WKNavigation *navigation = self.previewNavigation;
    NSString *js = @"Array.from(document.querySelectorAll('h1,h2,h3,h4,h5,h6'),"
        @"e=>({title:e.textContent.trim(),level:Number(e.tagName[1])}))";
    __weak typeof(self) weakSelf = self;
    [self.preview evaluateJavaScript:js completionHandler:^(NSArray *rows,NSError *error) {
        typeof(self) doc = weakSelf;
        if (!doc || navigation != doc.previewNavigation || ![rows isKindOfClass:NSArray.class]) return;
        if (!doc.renderer.hasCurrentHTML) return;
        // WebKit supplies the final labels after inline Markdown and HTML rendering.
        // Do not move the insertion point if raw HTML changed the heading structure.
        if ([doc.renderer.headingLevels isEqualToArray:[rows valueForKey:@"level"]])
            doc.headingOffsets = doc.renderer.headingOffsets;
        else
        {
            NSMutableArray *unmapped = [NSMutableArray arrayWithCapacity:rows.count];
            for (NSUInteger i = 0; i < rows.count; ++i) [unmapped addObject:@(NSNotFound)];
            doc.headingOffsets = unmapped;
        }
        if (!doc.sidebar.collapsed) [doc.navigator update:rows];
        if (doc.pendingFragment.length) [doc navigateToFragment:doc.pendingFragment];
    }];
}

- (void)setupSidebarInWindow:(NSWindow *)window
{
    __weak typeof(self) weakSelf = self;
    self.navigator = [[MPNavigator alloc] initWithJump:^(NSInteger index) {
        [weakSelf jumpToHeading:index];
    } open:^(NSURL *url, NSURL *root) {
        [NSDocumentController.sharedDocumentController openDocumentWithContentsOfURL:url display:YES
            completionHandler:^(NSDocument *document, BOOL wasOpen, NSError *error) {
                if (error) [NSApp presentError:error];
                else if ([document isKindOfClass:MPDocument.class])
                    [(MPDocument *)document showNavigatorForFolder:root];
            }];
    }];

    // Keep the editor/preview split independent of the system sidebar divider.
    NSViewController *content = [NSViewController new];
    NSRect frame = window.frame;
    NSView *documentView = window.contentView;
    window.contentView = nil;
    content.view = documentView;
    window.styleMask |= NSWindowStyleMaskFullSizeContentView;
    NSSplitViewController *container = [NSSplitViewController new];
    container.splitView.vertical = YES;
    NSSplitViewItem *sidebar = [NSSplitViewItem sidebarWithViewController:
        [self.navigator makeViewController]];
    sidebar.minimumThickness = 210;
    sidebar.collapsed = YES;
    [container addSplitViewItem:sidebar];
    [container addSplitViewItem:[NSSplitViewItem splitViewItemWithViewController:content]];
    window.contentViewController = container;
    [window setFrame:frame display:NO];
    // Moving the text view out of the nib's window clears its registered drag types.
    [self.editor updateDragTypeRegistration];
    self.sidebar = sidebar;
    [sidebar addObserver:self forKeyPath:@"collapsed" options:0 context:NULL];
}

- (void)showNavigatorForFolder:(NSURL *)folder
{
    if (folder) [self.navigator setRoot:folder];
    else [self.navigator outline];
    self.sidebar.collapsed = NO;
}


#pragma mark - IBAction

- (IBAction)copyHtml:(id)sender
{
    [self.preview evaluateJavaScript:@"window.getSelection().removeAllRanges();"
                    completionHandler:nil];

    [self withCurrentHTML:^{
        NSPasteboard *pasteboard = NSPasteboard.generalPasteboard;
        [pasteboard clearContents];
        [pasteboard writeObjects:@[self.renderer.currentHtml]];
    }];
}

// Remember only successful, interactive exports for the lifetime of this document.
static NSDictionary *MPExportAttributes(NSURL *url)
{
    NSURL *file = [NSURL fileURLWithPath:url.path];
    return [file resourceValuesForKeys:@[NSURLFileResourceIdentifierKey,
        NSURLContentModificationDateKey, NSURLFileSizeKey] error:NULL];
}

- (void)exportToURL:(NSURL *)url pdf:(BOOL)pdf styles:(BOOL)styles
       highlighting:(BOOL)highlighting completion:(void (^)(NSError *))completion
{
    void (^finished)(NSError *) = ^(NSError *error) {
        if (!error)
        {
            self.lastExportURL = url;
            self.lastExportAttributes = MPExportAttributes(url);
            self.lastExportPDF = pdf;
            self.lastExportStyles = styles;
            self.lastExportHighlighting = highlighting;
        }
        completion(error);
    };
    if (pdf)
    {
        [self exportPDFToURL:url replaceExisting:YES completion:finished];
        return;
    }
    [self withCurrentHTML:^{
        NSString *html = [self.renderer HTMLForExportWithStyles:styles highlighting:highlighting];
        NSError *error = nil;
        if (![html writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:&error] && !error)
            error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil];
        finished(error);
    }];
}

- (BOOL)canRepeatExport
{
    return self.lastExportURL && ![self.lastExportURL.URLByStandardizingPath isEqual:self.fileURL.URLByStandardizingPath]
        && [self.lastExportAttributes isEqual:MPExportAttributes(self.lastExportURL)];
}

- (IBAction)repeatExport:(id)sender
{
    if (!self.lastExportURL) return;
    // Another app may have replaced the previous output. Ask through the normal save panel.
    if (!self.canRepeatExport)
    {
        if (self.lastExportPDF) [self exportPdf:sender];
        else [self exportHtml:sender];
        return;
    }
    [self exportToURL:self.lastExportURL pdf:self.lastExportPDF styles:self.lastExportStyles
        highlighting:self.lastExportHighlighting completion:^(NSError *error) {
            if (error) [self presentError:error];
        }];
}

- (IBAction)exportHtml:(id)sender
{
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.allowedContentTypes = @[UTTypeHTML];
    if (self.presumedFileName)
        panel.nameFieldStringValue = self.presumedFileName;

    MPExportPanelAccessoryViewController *controller =
        [[MPExportPanelAccessoryViewController alloc] init];
    controller.stylesIncluded = [MPThemes current:1].length > 0;
    controller.highlightingIncluded = self.preferences.htmlSyntaxHighlighting;
    panel.accessoryView = controller.view;

    NSWindow *w = self.windowForSheet;
    [panel beginSheetModalForWindow:w completionHandler:^(NSInteger result) {
        if (result != NSModalResponseOK)
            return;
        [self exportToURL:panel.URL pdf:NO styles:controller.stylesIncluded
            highlighting:controller.highlightingIncluded completion:^(NSError *error) {
                if (error) [self presentError:error];
            }];
    }];
}

- (IBAction)exportPdf:(id)sender
{
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.allowedContentTypes = @[UTTypePDF];
    if (self.presumedFileName)
        panel.nameFieldStringValue = self.presumedFileName;
    
    NSWindow *w = self.windowForSheet;

    [panel beginSheetModalForWindow:w completionHandler:^(NSInteger result) {
        if (result != NSModalResponseOK)
            return;

        [self exportToURL:panel.URL pdf:YES styles:NO highlighting:NO completion:^(NSError *error) {
            if (error) [self presentError:error];
        }];
    }];
}

- (IBAction)editTable:(id)sender
{
    if (self.editorVisible && self.editor.isEditable)
        [[[MPTableEditor alloc] initWithEditor:self.editor] present];
}

- (IBAction)convertToH1:(id)sender
{
    [self.editor makeHeaderForSelectedLinesWithLevel:1];
}

- (IBAction)convertToH2:(id)sender
{
    [self.editor makeHeaderForSelectedLinesWithLevel:2];
}

- (IBAction)convertToH3:(id)sender
{
    [self.editor makeHeaderForSelectedLinesWithLevel:3];
}

- (IBAction)convertToH4:(id)sender
{
    [self.editor makeHeaderForSelectedLinesWithLevel:4];
}

- (IBAction)convertToH5:(id)sender
{
    [self.editor makeHeaderForSelectedLinesWithLevel:5];
}

- (IBAction)convertToH6:(id)sender
{
    [self.editor makeHeaderForSelectedLinesWithLevel:6];
}

- (IBAction)convertToParagraph:(id)sender
{
    [self.editor makeHeaderForSelectedLinesWithLevel:0];
}

- (IBAction)toggleStrong:(id)sender
{
    [self.editor toggleForMarkupPrefix:@"**" suffix:@"**"];
}

- (IBAction)toggleEmphasis:(id)sender
{
    [self.editor toggleForMarkupPrefix:@"*" suffix:@"*"];
}

- (IBAction)toggleInlineCode:(id)sender
{
    [self.editor toggleForMarkupPrefix:@"`" suffix:@"`"];
}

- (IBAction)toggleStrikethrough:(id)sender
{
    [self.editor toggleForMarkupPrefix:@"~~" suffix:@"~~"];
}

- (IBAction)toggleUnderline:(id)sender
{
    [self.editor toggleForMarkupPrefix:@"_" suffix:@"_"];
}

- (IBAction)toggleHighlight:(id)sender
{
    [self.editor toggleForMarkupPrefix:@"==" suffix:@"=="];
}

- (IBAction)toggleComment:(id)sender
{
    [self.editor toggleForMarkupPrefix:@"<!--" suffix:@"-->"];
}

- (IBAction)toggleLink:(id)sender
{
    BOOL inserted = [self.editor toggleForMarkupPrefix:@"[" suffix:@"]()"];
    if (!inserted)
        return;

    NSRange selectedRange = self.editor.selectedRange;
    NSUInteger location = selectedRange.location + selectedRange.length + 2;
    selectedRange = NSMakeRange(location, 0);

    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    NSString *url = [pb URLForType:NSPasteboardTypeString].absoluteString;
    if (url)
    {
        [self.editor insertText:url replacementRange:selectedRange];
        selectedRange.length = url.length;
    }
    self.editor.selectedRange = selectedRange;
}

- (IBAction)toggleImage:(id)sender
{
    BOOL inserted = [self.editor toggleForMarkupPrefix:@"![" suffix:@"]()"];
    if (!inserted)
        return;

    NSRange selectedRange = self.editor.selectedRange;
    NSUInteger location = selectedRange.location + selectedRange.length + 2;
    selectedRange = NSMakeRange(location, 0);

    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    NSString *url = [pb URLForType:NSPasteboardTypeString].absoluteString;
    if (url)
    {
        [self.editor insertText:url replacementRange:selectedRange];
        selectedRange.length = url.length;
    }
    self.editor.selectedRange = selectedRange;
}

- (IBAction)toggleOrderedList:(id)sender
{
    [self.editor toggleBlockWithPattern:@"^[0-9]+ \\S" prefix:@"1. "];
}

- (IBAction)toggleUnorderedList:(id)sender
{
    NSString *marker = self.preferences.editorUnorderedListMarker;
    [self.editor toggleBlockWithPattern:@"^[\\*\\+-] \\S" prefix:marker];
}

- (IBAction)toggleBlockquote:(id)sender
{
    [self.editor toggleBlockWithPattern:@"^> \\S" prefix:@"> "];
}

- (IBAction)indent:(id)sender
{
    NSString *padding = @"\t";
    if (self.preferences.editorConvertTabs)
        padding = @"    ";
    [self.editor indentSelectedLinesWithPadding:padding];
}

- (IBAction)unindent:(id)sender
{
    [self.editor unindentSelectedLines];
}

- (IBAction)insertNewParagraph:(id)sender
{
    NSRange range = self.editor.selectedRange;
    NSUInteger location = range.location;
    NSUInteger length = range.length;
    NSString *content = self.editor.string;
    NSInteger newlineBefore = [content locationOfFirstNewlineBefore:location];
    NSUInteger newlineAfter =
        [content locationOfFirstNewlineAfter:location + length - 1];

    // If we are on an empty line, treat as normal return key; otherwise insert
    // two newlines.
    if (location == newlineBefore + 1 && location == newlineAfter)
        [self.editor insertNewline:self];
    else
        [self.editor insertText:@"\n\n" replacementRange:range];
}

- (IBAction)setEditorOneQuarter:(id)sender
{
    [self setSplitViewDividerLocation:0.25];
}

- (IBAction)setEditorThreeQuarters:(id)sender
{
    [self setSplitViewDividerLocation:0.75];
}

- (IBAction)setEqualSplit:(id)sender
{
    [self setSplitViewDividerLocation:0.5];
}

- (IBAction)toggleToolbar:(id)sender
{
    [self.windowForSheet toggleToolbarShown:sender];
}

- (IBAction)togglePreviewPane:(id)sender
{
    [self toggleSplitterCollapsingEditorPane:NO];
}

- (IBAction)toggleEditorPane:(id)sender
{
    [self toggleSplitterCollapsingEditorPane:YES];
}

- (void)showPreviewOnly
{
    if (self.editorVisible) [self toggleEditorPane:nil];
}

- (IBAction)render:(id)sender
{
    [self.renderer parseAndRenderNow];
}


#pragma mark - Private

- (void)toggleSplitterCollapsingEditorPane:(BOOL)forEditorPane
{
    BOOL isVisible = forEditorPane ? self.editorVisible : self.previewVisible;
    BOOL editorOnRight = self.preferences.editorOnRight;

    float targetRatio = ((forEditorPane == editorOnRight) ? 1.0 : 0.0);

    if (isVisible)
    {
        CGFloat oldRatio = self.splitView.dividerLocation;
        if (oldRatio != 0.0 && oldRatio != 1.0)
        {
            // We don't want to save these values, since they are meaningless.
            // The user should be able to switch between 100% editor and 100%
            // preview without losing the old ratio.
            self.previousSplitRatio = oldRatio;
        }
        [self setSplitViewDividerLocation:targetRatio];
    }
    else
    {
        // We have an inconsistency here, let's just go back to 0.5,
        // otherwise nothing will happen
        if (self.previousSplitRatio < 0.0)
            self.previousSplitRatio = 0.5;

        [self setSplitViewDividerLocation:self.previousSplitRatio];
    }
}

- (void)setupEditor:(NSString *)changedKey
{
    BOOL markers = [changedKey isEqualToString:@"editorLineNumbers"] ||
        [changedKey isEqualToString:@"showInvisibles"];
    if (!changedKey || markers)
        [self.editor updateMarkers];
    if (markers) return;
    [self.highlighter deactivate];

    if (!changedKey || [changedKey isEqualToString:@"extensionFootnotes"])
    {
        int extensions = pmh_EXT_NOTES;
        if (self.preferences.extensionFootnotes)
            extensions = pmh_EXT_NONE;
        self.highlighter.extensions = extensions;
    }

    if (!changedKey || [changedKey isEqualToString:@"editorHorizontalInset"]
            || [changedKey isEqualToString:@"editorVerticalInset"]
            || [changedKey isEqualToString:@"editorWidthLimited"]
            || [changedKey isEqualToString:@"editorMaximumWidth"])
    {
        [self adjustEditorInsets];
    }

    if (!changedKey || [changedKey isEqualToString:@"editorBaseFontInfo"]
            || [changedKey isEqualToString:@"editorStyleName"]
            || [changedKey isEqualToString:@"editorLineSpacing"])
    {
        NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
        style.lineSpacing = self.preferences.editorLineSpacing;
        self.editor.defaultParagraphStyle = [style copy];
        NSFont *font = [self.preferences.editorBaseFont copy];
        if (font && self.zoom != 1)
            font = [NSFont fontWithName:font.fontName size:font.pointSize * self.zoom];
        if (font)
            self.editor.font = font;
        self.editor.textColor = nil;
        self.editor.backgroundColor = [NSColor clearColor];
        self.highlighter.styles = nil;
        [self.highlighter readClearTextStylesFromTextView];

        self.adaptive = MPThemes.followsPalette;
        self.darkPalette = self.adaptive && MPThemes.isDark;
        NSString *themeName = self.activeEditorTheme = [MPThemes current:0];
        if (themeName.length)
        {
            NSString *path = MPThemePathForName(themeName);
            NSString *themeString = MPReadFileOfPath(path);
            [self.highlighter applyStylesFromStylesheet:themeString
                                       withErrorHandler:
                ^(NSArray *errorMessages) {
                    if (!self.adaptive)
                        self.preferences.editorStyleName = nil;
                }];
        }

        CALayer *layer = [CALayer layer];
        CGColorRef backgroundCGColor = self.editor.backgroundColor.CGColor;
        if (backgroundCGColor)
            layer.backgroundColor = backgroundCGColor;
        self.editorContainer.layer = layer;

        // 深色编辑器使用深色窗口控件，浅色或透明主题恢复系统外观。
        NSColor *background = [self.editor.backgroundColor
            colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        BOOL dark = background.alphaComponent > 0 && background.brightnessComponent <= 0.5;
        self.windowForSheet.appearance = !self.adaptive && dark
            ? [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua] : nil;
    }
    
    if ([changedKey isEqualToString:@"editorBaseFontInfo"]
            || [changedKey isEqualToString:@"previewZoomRelativeToBaseFontSize"])
    {
        [self scaleWebview];
    }

    if (!changedKey || [changedKey isEqualToString:@"editorShowWordCount"])
    {
        if (self.preferences.editorShowWordCount)
        {
            self.wordCountWidget.hidden = NO;
            self.editorPaddingBottom.constant = 35.0;
            [self updateWordCount];
        }
        else
        {
            self.wordCountWidget.hidden = YES;
            self.editorPaddingBottom.constant = 0.0;
        }
    }

    if (!changedKey || [changedKey isEqualToString:@"editorScrollsPastEnd"])
        self.editor.scrollsPastEnd = self.preferences.editorScrollsPastEnd;

    if (!changedKey)
    {
        NSClipView *contentView = self.editor.enclosingScrollView.contentView;
        contentView.postsBoundsChangedNotifications = YES;

        NSDictionary *keysAndDefaults = MPEditorKeysToObserve();
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        for (NSString *key in keysAndDefaults)
        {
            NSString *preferenceKey = MPEditorPreferenceKeyWithValueKey(key);
            id value = [defaults objectForKey:preferenceKey];
            value = value ? value : keysAndDefaults[key];
            [self.editor setValue:value forKey:key];
        }
    }

    if (!changedKey || [changedKey isEqualToString:@"editorOnRight"])
    {
        BOOL editorOnRight = self.preferences.editorOnRight;
        NSArray *subviews = self.splitView.subviews;
        if ((!editorOnRight && subviews[0] == self.preview)
            || (editorOnRight && subviews[1] == self.preview))
        {
            // 初次载入时恢复的是物理左右比例。用户主动换边时保留各面板宽度。
            CGFloat savedPosition = self.splitView.dividerLocation;
            [self.splitView swapViews];
            if (!changedKey)
                self.splitView.dividerLocation = savedPosition;
            else if (self.previousSplitRatio >= 0.0)
                self.previousSplitRatio = 1.0 - self.previousSplitRatio;
            self.splitView.needsLayout = YES;
        }
    }

    [self.highlighter activate];
    self.editor.automaticLinkDetectionEnabled = NO;
    [self.editor updateContentGeometry];
    [self invalidateScrollPositions];
}

- (void)adjustEditorInsets
{
    CGFloat x = self.preferences.editorHorizontalInset;
    CGFloat y = self.preferences.editorVerticalInset;
    if (self.preferences.editorWidthLimited)
    {
        CGFloat editorWidth = self.editor.frame.size.width;
        CGFloat maxWidth = self.preferences.editorMaximumWidth;
        if (editorWidth > 2 * x + maxWidth)
            x = (editorWidth - maxWidth) * 0.45;
        // We tend to expect things in an editor to shift to left a bit.
        // Hence the 0.45 instead of 0.5 (which whould feel a bit too much).
    }
    self.editor.textContainerInset = NSMakeSize(x, y);
}

- (void)redrawDivider
{
    if (!self.editorVisible)
    {
        // Preview background color is fetched asynchronously (see
        // -updatePreviewBackgroundColorCache) and cached, since WKWebView
        // has no synchronous DOM access. Until the first fetch completes
        // this falls back to nil (transparent divider).
        self.splitView.dividerColor = self.cachedPreviewBackgroundColor;
    }
    else if (!self.previewVisible)
    {
        // If the editor is visible, match its background color.
        self.splitView.dividerColor = self.editor.backgroundColor;
    }
    else
    {
        // If both sides are visible, draw a default "transparent" divider.
        // This works around the possibile problem of divider's color being too
        // similar to both the editor and preview and being obscured.
        self.splitView.dividerColor = nil;
    }
}

// Fetches the preview's rendered body background color asynchronously and
// caches it for -redrawDivider to read synchronously. Called after every
// successful preview load (see -previewDidFinishLoadingContent).
- (void)updatePreviewBackgroundColorCache
{
    NSString *js = @"getComputedStyle(document.body).backgroundColor";
    WKNavigation *navigation = self.previewNavigation;
    __weak typeof(self) weakSelf = self;
    [self.preview evaluateJavaScript:js completionHandler:^(id result, NSError *error) {
        if (![result isKindOfClass:[NSString class]])
            return;
        NSColor *color = [NSColor colorWithHTMLName:(NSString *)result];
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || navigation != strongSelf.previewNavigation)
            return;
        strongSelf.preview.underPageBackgroundColor = color.alphaComponent > 0 ? color : nil;
        strongSelf.cachedPreviewBackgroundColor = color;
        if (!strongSelf.editorVisible)
            [strongSelf redrawDivider];
    }];
}

- (void)scaleWebview
{
    if (!self.preferences.previewZoomRelativeToBaseFontSize)
    {
        self.preview.pageZoom = self.zoom;
        return;
    }

    CGFloat fontSize = self.preferences.editorBaseFontSize;
    if (fontSize <= 0.0)
        return;

    static const CGFloat defaultSize = 14.0;
    CGFloat scale = fontSize / defaultSize;

    self.preview.pageZoom = scale * self.zoom;
}

- (void)invalidateScrollPositions
{
    self.webViewHeaderLocations = nil;
    self.editorHeaderLocations = nil;
    if (self.scrollRefreshScheduled || !self.isPreviewReady ||
        !self.preferences.editorSyncScrolling || !self.previewVisible || !self.editorVisible)
        return;

    // 一次布局会连续触发多条通知。在布局稳定后读取两侧的位置。
    self.scrollRefreshScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        weakSelf.scrollRefreshScheduled = NO;
        [weakSelf updateScrollPositions];
    });
}

- (void)updateScrollPositions
{
    if (!self.isPreviewReady || !self.preferences.editorSyncScrolling ||
        !self.previewVisible || !self.editorVisible)
        return;
    // 手动预览可能落后于编辑内容，此时不能拿旧的字符位置去访问新文本。
    NSMutableArray *locations = [NSMutableArray array];
    if (self.renderer.hasCurrentHTML)
    {
        NSLayoutManager *manager = self.editor.layoutManager;
        NSTextContainer *container = self.editor.textContainer;
        CGFloat origin = self.editor.textContainerOrigin.y;
        [self.renderer.scrollReferenceOffsets enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
            NSRange glyphs = [manager glyphRangeForCharacterRange:NSMakeRange(index, 1)
                                               actualCharacterRange:NULL];
            NSRect rect = [manager boundingRectForGlyphRange:glyphs inTextContainer:container];
            [locations addObject:@(origin + NSMinY(rect))];
        }];
    }
    self.editorHeaderLocations = locations;

    // :only-child 只计算元素，仍需排除图片前后的行内文本和自动生成的图表。
    NSString *js =
        @"(() => { const nodes = document.querySelectorAll("
        @"  'h1,h2,h3,h4,h5,h6,p > img:only-child:not(.macdown-diagram)');"
        @"const headers = Array.from(nodes)"
        @"  .filter(n => n.tagName !== 'IMG' || !n.parentElement.textContent.trim())"
        @"  .map(n => n.getBoundingClientRect().top + window.scrollY);"
        @"return {headers, scrollHeight:document.documentElement.scrollHeight, height:innerHeight};"
        @"})()";
    __weak typeof(self) weakSelf = self;
    WKNavigation *navigation = self.previewNavigation;
    [self.preview evaluateJavaScript:js completionHandler:^(id result, NSError *error) {
        typeof(self) document = weakSelf;
        if (navigation != document.previewNavigation || locations != document.editorHeaderLocations ||
            ![result isKindOfClass:NSDictionary.class])
            return;
        document.webViewHeaderLocations = result[@"headers"];
        document.cachedPreviewContentHeight = [result[@"scrollHeight"] doubleValue];
        document.cachedPreviewVisibleHeight = [result[@"height"] doubleValue];
        // A layout pass can finish after Find has scrolled to the first result.
        // Keep the new metrics for the next deliberate scroll in the editor.
        if (!document.searchBar.isSearching)
            [document syncScrollers];
    }];
}

- (void)syncScrollers
{
    if (!self.webViewHeaderLocations || !self.isPreviewReady ||
        !self.preferences.editorSyncScrolling || !self.previewVisible || !self.editorVisible)
        return;
    NSRect clip = self.editor.enclosingScrollView.contentView.bounds;
    CGFloat height = NSHeight(clip);
    CGFloat previewHeight = self.cachedPreviewVisibleHeight;
    CGFloat editorMax = MAX(0, NSHeight(self.editor.bounds) - height);
    CGFloat previewMax = MAX(0, self.cachedPreviewContentHeight - previewHeight);
    CGFloat y = MIN(editorMax, MAX(0, NSMinY(clip)));
    CGFloat start = 0, end = editorMax;
    CGFloat previewStart = 0, previewEnd = previewMax;

    // 以两侧窗口中心为参考，首尾固定。只在定位点能对应时插值，避免跳到别的章节。
    if (self.editorHeaderLocations.count == self.webViewHeaderLocations.count)
    {
        for (NSUInteger i = 0; i < self.editorHeaderLocations.count; i++)
        {
            CGFloat a = self.editorHeaderLocations[i].doubleValue - height / 2;
            CGFloat b = self.webViewHeaderLocations[i].doubleValue - previewHeight / 2;
            if (a <= start || b <= previewStart || a >= editorMax || b >= previewMax)
                continue;
            if (a > y)
            {
                end = a;
                previewEnd = b;
                break;
            }
            start = a;
            previewStart = b;
        }
    }
    CGFloat fraction = end > start ? (y - start) / (end - start) : 0;
    CGFloat previewY = previewStart + (previewEnd - previewStart) * fraction;
    NSString *js = [NSString stringWithFormat:@"window.scrollTo(0, %f);", previewY];
    [self.preview evaluateJavaScript:js completionHandler:nil];
}

- (void)setSplitViewDividerLocation:(CGFloat)ratio
{
    BOOL wasVisible = self.previewVisible;
    [self.splitView setDividerLocation:ratio];
    if (!wasVisible && self.previewVisible
            && !self.preferences.markdownManualRender)
        [self.renderer parseAndRenderNow];
    [self setupEditor:NSStringFromSelector(@selector(editorHorizontalInset))];
}

- (NSString *)presumedFileName
{
    if (self.fileURL)
        return self.fileURL.lastPathComponent.stringByDeletingPathExtension;

    NSString *title = nil;
    NSString *string = self.editor.string;
    NSUInteger offset = 0;
    if (self.preferences.htmlDetectFrontMatter)
    {
        id metadata = [string frontMatter:&offset];
        // YAML mappings can also be M13OrderedDictionary instances.
        if ([metadata respondsToSelector:@selector(objectForKey:)])
        {
            id value = [metadata objectForKey:@"title"];
            if ([value isKindOfClass:NSString.class]) title = value;
        }
    }
    if (!title.length)
        title = [[string substringFromIndex:offset] titleStringWithFencedCode:self.preferences.extensionFencedCode];
    if (!title.length)
        return NSLocalizedString(@"Untitled", @"default filename if no title can be determined");

    static NSRegularExpression *regex = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        regex = [NSRegularExpression regularExpressionWithPattern:@"[/|:]"
                                                          options:0 error:NULL];
    });

    NSRange range = NSMakeRange(0, title.length);
    title = [regex stringByReplacingMatchesInString:title options:0 range:range
                                       withTemplate:@"-"];
    return title;
}

// 行内代码按一个词计，代码块、脚本和样式不参与统计。
static NSString * const kMPWordCountScript =
    @"(() => {"
    @" const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);"
    @" const text = [], words = [];"
    @" let node;"
    @" while ((node = walker.nextNode())) {"
    @"   const element = node.parentElement;"
    @"   if (element.closest('script,style,pre code')) continue;"
    @"   text.push(node.data);"
    @"   if (!element.closest('code')) words.push(node.data);"
    @" }"
    @" const inline = [...document.querySelectorAll('code')].filter(n =>"
    @"   !n.closest('pre') && n.textContent.trim()).length;"
    @" const all = text.join('');"
    @" return {words: words.join(' '), inline,"
    @"   characters: all.replace(/[\\r\\n]/g,'').length,"
    @"   charactersWithoutSpaces: all.replace(/\\s/g,'').length};"
    @"})();";

- (void)updateWordCount
{
    __weak typeof(self) weakSelf = self;
    if (!self.isPreviewReady)
        return;
    WKNavigation *navigation = self.previewNavigation;
    [self.preview evaluateJavaScript:kMPWordCountScript
                    completionHandler:^(id result, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || navigation != strongSelf.previewNavigation || ![result isKindOfClass:[NSDictionary class]])
            return;
        NSDictionary *count = (NSDictionary *)result;
        NSString *text = count[@"words"];
        __block NSUInteger words = [count[@"inline"] unsignedIntegerValue];
        [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
            options:NSStringEnumerationByWords | NSStringEnumerationSubstringNotRequired
            usingBlock:^(NSString *word, NSRange range, NSRange enclosingRange, BOOL *stop) {
                words++;
            }];
        strongSelf.totalWords = words;
        strongSelf.totalCharacters = [count[@"characters"] unsignedIntegerValue];
        strongSelf.totalCharactersNoSpaces =
            [count[@"charactersWithoutSpaces"] unsignedIntegerValue];

        if (strongSelf.isPreviewReady)
            strongSelf.wordCountWidget.enabled = YES;
    }];
}

- (BOOL)isCurrentBaseUrl:(NSURL *)another
{
    NSString *mine = self.currentBaseUrl.absoluteBaseURLString;
    NSString *theirs = another.absoluteBaseURLString;
    return mine == theirs || [mine isEqualToString:theirs];
}


#define OPEN_FAIL_ALERT_INFORMATIVE NSLocalizedString( \
@"Please check the path of your link is correct. Turn on \
“Automatically create link targets” If you want MacDown+ to \
create nonexistent link targets for you.", \
@"preview navigation error information")

#define AUTO_CREATE_FAIL_ALERT_INFORMATIVE NSLocalizedString( \
@"MacDown+ can’t create a file for the clicked link because \
the current file is not saved anywhere yet. Save the \
current file somewhere to enable this feature.", \
@"preview navigation error information")


- (BOOL)canOpenPreviewURL:(NSURL *)url
{
    if (!url.isFileURL)
        return [@[@"https", @"http", @"mailto"] containsObject:url.scheme.lowercaseString];

    NSURL *target = url.URLByResolvingSymlinksInPath;
    UTType *type;
    if (![target getResourceValue:&type forKey:NSURLContentTypeKey error:NULL] || !type)
        return NO;
    if ([type conformsToType:UTTypeApplication] ||
        [type conformsToType:UTTypeExecutable] ||
        [type conformsToType:UTTypeScript])
        return NO;
    return [type conformsToType:UTTypeDirectory] ||
        ![NSFileManager.defaultManager isExecutableFileAtPath:target.path];
}

- (BOOL)canCreatePreviewFileAtURL:(NSURL *)url
{
    if (!url.isFileURL || !self.fileURL.isFileURL)
        return NO;
    NSURL *folder = self.fileURL.URLByDeletingLastPathComponent.URLByResolvingSymlinksInPath;
    NSURL *parent = url.URLByDeletingLastPathComponent.URLByResolvingSymlinksInPath;
    NSURLRelationship relationship;
    return [NSFileManager.defaultManager getRelationship:&relationship ofDirectoryAtURL:folder
        toItemAtURL:parent error:NULL] && (relationship == NSURLRelationshipSame ||
        relationship == NSURLRelationshipContains);
}

- (void)openOrCreateFileForUrl:(NSURL *)url
{
    BOOL file = url.isFileURL;
    NSURLComponents *parts = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:YES];
    NSString *fragment = parts.fragment;
    if (file && fragment.length)
    {
        parts.fragment = nil;
        url = parts.URL;
    }
    BOOL reachable = !file || [url checkResourceIsReachableAndReturnError:NULL];
    
    // If the file is local but doesn't exist, check if a file with
    // the .md extension exists.
    if (file && !reachable && [url.pathExtension isEqualToString:@""])
    {
        NSURL *markdownURL = [url URLByAppendingPathExtension:@"md"];
        if ([markdownURL checkResourceIsReachableAndReturnError:NULL])
        {
            reachable = YES;
            url = markdownURL;
        }
    }
    
    if (reachable)
    {
        if ([self canOpenPreviewURL:url])
        {
            if (file && fragment.length &&
                [@[@"md", @"markdown"] containsObject:url.pathExtension.lowercaseString])
            {
                if ([self.fileURL.URLByStandardizingPath isEqual:url.URLByStandardizingPath])
                    [self navigateToFragment:fragment];
                else
                    [NSDocumentController.sharedDocumentController openDocumentWithContentsOfURL:url
                        display:YES completionHandler:^(NSDocument *document, BOOL wasOpen, NSError *error) {
                            if (error) [self presentError:error];
                            if ([document isKindOfClass:MPDocument.class])
                                [(MPDocument *)document navigateToFragment:fragment];
                        }];
                return;
            }
            if (file && fragment.length)
            {
                parts.fragment = fragment;
                url = parts.URL;
            }
            [[NSWorkspace sharedWorkspace] openURL:url];
            return;
        }
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = NSLocalizedString(@"This link can’t be opened in the preview.",
                                              @"preview navigation error message");
        alert.informativeText = url.isFileURL ? url.path : url.absoluteString;
        [alert beginSheetModalForWindow:self.windowForSheet completionHandler:nil];
        return;
    }

    // Show an error if the user doesn't want us to create it automatically.
    if (!self.preferences.createFileForLinkTarget)
    {
        NSAlert *alert = [[NSAlert alloc] init];
        NSString *template = NSLocalizedString(
            @"File not found at path:\n%@",
            @"preview navigation error message");
        alert.messageText = [NSString stringWithFormat:template, url.path];
        alert.informativeText = OPEN_FAIL_ALERT_INFORMATIVE;
        [alert runModal];
        return;
    }

    if (![self canCreatePreviewFileAtURL:url])
    {
        NSAlert *alert = [[NSAlert alloc] init];
        NSString *template = NSLocalizedString(
            @"Can’t create file:\n%@", @"preview navigation error message");
        alert.messageText = [NSString stringWithFormat:template,
                             url.lastPathComponent];
        alert.informativeText = self.fileURL ? NSLocalizedString(
            @"MacDown+ can only create files inside the current document’s folder.",
            @"preview navigation error information") : AUTO_CREATE_FAIL_ALERT_INFORMATIVE;
        [alert beginSheetModalForWindow:self.windowForSheet completionHandler:nil];
        return;
    }

    NSDocumentController *controller =
        [NSDocumentController sharedDocumentController];

    [controller createNewEmptyDocumentForURL:url display:YES
        completionHandler:^(NSDocument *doc, BOOL alreadyOpen, NSError *error) {
        if (doc)
            return;
        NSAlert *alert = [[NSAlert alloc] init];
        NSString *template = NSLocalizedString(
            @"Can’t create file:\n%@",
            @"preview navigation error message");
        alert.messageText =
            [NSString stringWithFormat:template, url.lastPathComponent];
        template = NSLocalizedString(
            @"An error occurred while creating the file:\n%@",
            @"preview navigation error information");
        alert.informativeText =
            [NSString stringWithFormat:template, error.localizedDescription];
        [alert beginSheetModalForWindow:self.windowForSheet completionHandler:nil];
    }];
}

@end
