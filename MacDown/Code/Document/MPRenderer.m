//
//  MPRenderer.m
//  MacDown
//
//  Created by Tzu-ping Chung  on 26/6.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import "MPRenderer.h"
#import <limits.h>
#import <fcntl.h>
#import <sys/stat.h>
#import <unistd.h>
#import <HBHandlebars/HBHandlebars.h>
#import "MPMarkdownHTML.h"
#import "NSJSONSerialization+File.h"
#import "NSObject+HTMLTabularize.h"
#import "NSString+Lookup.h"
#import "MPUtilities.h"
#import "MPAsset.h"
#import "MPPreferences.h"

static NSString * const kMPPrismScriptDirectory = @"Prism/components";
static NSString * const kMPPrismPluginDirectory = @"Prism/plugins";


NS_INLINE BOOL MPIsGraphvizLanguage(NSString *name)
{
    return [@[@"dot", @"circo", @"fdp", @"neato", @"osage", @"patchwork", @"sfdp", @"twopi"]
        containsObject:name];
}

NS_INLINE NSURL *MPExtensionURL(NSString *name, NSString *extension)
{
    NSBundle *bundle = [NSBundle mainBundle];
    NSURL *url = [bundle URLForResource:name withExtension:extension
                           subdirectory:@"Extensions"];
    return url;
}

NS_INLINE NSURL *MPPrismPluginURL(NSString *name, NSString *extension)
{
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *dirPath =
        [NSString stringWithFormat:@"%@/%@", kMPPrismPluginDirectory, name];

    NSString *filename = [NSString stringWithFormat:@"prism-%@.min", name];
    NSURL *url = [bundle URLForResource:filename withExtension:extension
                           subdirectory:dirPath];
    if (url)
        return url;

    filename = [NSString stringWithFormat:@"prism-%@", name];
    url = [bundle URLForResource:filename withExtension:extension
                    subdirectory:dirPath];
    return url;
}

NS_INLINE NSArray *MPPrismScriptURLsForLanguage(NSString *language)
{
    NSURL *baseUrl = nil;
    NSURL *extraUrl = nil;
    NSBundle *bundle = [NSBundle mainBundle];

    language = [language lowercaseString];
    NSString *baseFileName =
        [NSString stringWithFormat:@"prism-%@", language];
    NSString *extraFileName =
        [NSString stringWithFormat:@"prism-%@-extras", language];

    for (NSString *ext in @[@"min.js", @"js"])
    {
        if (!baseUrl)
        {
            baseUrl = [bundle URLForResource:baseFileName withExtension:ext
                                subdirectory:kMPPrismScriptDirectory];
        }
        if (!extraUrl)
        {
            extraUrl = [bundle URLForResource:extraFileName withExtension:ext
                                 subdirectory:kMPPrismScriptDirectory];
        }
    }

    NSMutableArray *urls = [NSMutableArray array];
    if (baseUrl)
        [urls addObject:baseUrl];
    if (extraUrl)
        [urls addObject:extraUrl];
    return urls;
}

NS_INLINE NSString *MPGetHTML(
    NSString *title, NSString *body, NSArray *styles, MPAssetOption styleopt,
    NSArray *scripts, MPAssetOption scriptopt)
{
    NSMutableArray *styleTags = [NSMutableArray array];
    NSMutableArray *scriptTags = [NSMutableArray array];
    // Only adjust the bundled dark defaults on paper. Respect other print palettes.
    BOOL darkBody = NO, darkCode = NO;
    for (MPStyleSheet *style in styles)
    {
        NSString *name = style.url.lastPathComponent;
        darkBody |= [name isEqualToString:@"Clearness Dark.css"];
        darkCode |= [name isEqualToString:@"prism-one-dark.css"];
        NSString *s = [style htmlForOption:styleopt];
        if (s)
            [styleTags addObject:s];
    }
    for (MPScript *script in scripts)
    {
        NSString *s = [script htmlForOption:scriptopt];
        if (s)
            [scriptTags addObject:s];
    }

    MPPreferences *preferences = [MPPreferences sharedInstance];

    static NSString *f = nil;
    static dispatch_once_t token;
    dispatch_once(&token, ^{
        NSBundle *bundle = [NSBundle mainBundle];
        NSURL *url = [bundle URLForResource:preferences.htmlTemplateName
                              withExtension:@".handlebars"
                               subdirectory:@"Templates"];
        f = [NSString stringWithContentsOfURL:url
                                     encoding:NSUTF8StringEncoding error:NULL];
    });
    NSCAssert(f.length, @"Could not read template");

    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSDictionary *context = @{
        @"darkBody": @(darkBody),
        @"darkCode": @(darkCode),
        @"wrapCode": @([defaults boolForKey:@"wrapCode"]),
        @"pageBreaks": @([defaults boolForKey:@"pdfPageBreaks"]),
        @"title": title ? title : @"",
        @"styleTags": styleTags ? styleTags : @[],
        @"body": body ? body : @"",
        @"scriptTags": scriptTags ? scriptTags : @[],
    };
    NSString *html = [HBHandlebars renderTemplateString:f withContext:context
                                                  error:NULL];
    return html;
}

NS_INLINE BOOL MPAreNilableStringsEqual(NSString *s1, NSString *s2)
{
    // The == part takes care of cases where s1 and s2 are both nil.
    return ([s1 isEqualToString:s2] || s1 == s2);
}


// Headings and standalone images share scroll markers. Only headings enter the outline.
typedef void (^MPReferenceHandler)(NSUInteger location, NSUInteger level);

#if MP_RUST_INDEX
#import "../Rust/line_index.h"
static void MPEmitReference(void *context, size_t location, uint8_t level)
{
    MPReferenceHandler emit = (__bridge MPReferenceHandler)context;
    emit(location, level);
}
#else
static void MPFoundationReferences(NSString *markdown, BOOL fenced, MPReferenceHandler emit)
{
    static NSRegularExpression *pattern;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 围栏、下划线式标题、井号式标题和独占一行的图片。
        pattern = [NSRegularExpression regularExpressionWithPattern:
            @"^(?:( {0,3}(?:`{3,}|~{3,}))(.*)|((?:=+|-+)[ \\t]*)$|"
            @"(#{1,6})[ \\t]*[^# \\t\\r\\n]|!\\[[^\\]\\r\\n]*\\]\\(.+\\)[ \\t]*$)"
            options:NSRegularExpressionAnchorsMatchLines error:NULL];
    });
    // A rule after a closing fence or a heading cannot turn that marker into a Setext title.
    __block NSUInteger lastBlock = NSNotFound;
    __block NSString *fence = nil;
    [pattern enumerateMatchesInString:markdown options:0 range:NSMakeRange(0, markdown.length)
        usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
            NSRange marker = [match rangeAtIndex:1];
            if (marker.length)
            {
                if (!fenced)
                    return;
                lastBlock = match.range.location;
                NSString *prefix = [markdown substringWithRange:marker];
                NSString *tail = [markdown substringWithRange:[match rangeAtIndex:2]];
                if (fence)
                {
                    if ([prefix isEqualToString:fence] &&
                        ![tail stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].length)
                        fence = nil;
                }
                else if (![tail containsString:[prefix substringFromIndex:prefix.length - 3]])
                    fence = prefix;
                return;
            }
            if (fence)
                return;
            NSUInteger start = match.range.location;
            NSUInteger level = [match rangeAtIndex:4].length;
            NSUInteger previousBlock = lastBlock;
            if (level || [match rangeAtIndex:3].length)
                lastBlock = start;
            if ([match rangeAtIndex:3].length)
            {
                level = [markdown characterAtIndex:start] == '=' ? 1 : 2;
                // 标题在分隔线的上一行。单独的水平线没有对应的标题。
                if (!start)
                    return;
                NSUInteger end;
                [markdown getLineStart:&start end:NULL contentsEnd:&end
                              forRange:NSMakeRange(start - 1, 1)];
                if (end <= start || start == previousBlock)
                    return;
                NSString *title = [markdown substringWithRange:NSMakeRange(start, end - start)];
                if (![title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].length)
                    return;
            }
            emit(start, level);
        }];
}
#endif


// Keep the original file links in Markdown and exported HTML. Only the preview
// needs an inline copy because WebKit has no read access to the app cache.
static NSString *MPPreviewBody(NSString *html)
{
    if (![html containsString:@"<img src=\"file:///"]) return html;
    NSString *pattern = [NSString stringWithFormat:@"<img src=\"(%@(image-[0-9a-fA-F-]{36}\\.png))\"",
                         [NSRegularExpression escapedPatternForString:MPPastedImageCachePrefix()]];
    NSRegularExpression *images = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
    NSArray *matches = [images matchesInString:html options:0 range:NSMakeRange(0,html.length)];
    if (!matches.count) return html;
    int dir = open(MPPastedImageCacheDirectory().path.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (dir < 0) return html;
    NSMutableString *body = [html mutableCopy];
    for (NSTextCheckingResult *match in matches.reverseObjectEnumerator)
    {
        NSString *name = [html substringWithRange:[match rangeAtIndex:2]];
        int fd = openat(dir, name.fileSystemRepresentation, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
        if (fd < 0) continue;
        NSFileHandle *handle = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
        struct stat st;
        if (fstat(fd, &st) == 0 && S_ISREG(st.st_mode))
        {
            NSData *data = [handle readDataToEndOfFileAndReturnError:NULL];
            if (data.length >= 8 && !memcmp(data.bytes, "\x89PNG\r\n\x1a\n", 8))
                [body replaceCharactersInRange:[match rangeAtIndex:1] withString:MPEmbeddedPNG(data)];
        }
        [handle closeAndReturnError:NULL];
    }
    close(dir);
    return body;
}

@interface MPRenderer ()

@property (copy) NSIndexSet *scrollReferenceOffsets;
@property (copy) NSArray<NSNumber *> *headingOffsets;
@property (copy) NSArray<NSNumber *> *headingLevels;

@property (copy) NSArray<NSString *> *currentLanguages;
@property NSUInteger parseRevision;
@property BOOL foldFrontMatter;
@property BOOL wrapCode;
@property BOOL pageBreaks;
@property (readonly) NSArray *baseStylesheets;
@property (readonly) NSArray *prismStylesheets;
@property (readonly) NSArray *prismScripts;
@property (readonly) NSArray *mathjaxScripts;
@property (readonly) NSArray *stylesheets;
@property (copy) NSString *currentHtml;
@property (copy) NSString *previewBody;
@property (copy) NSString *renderedMarkdown;
@property (strong) NSOperationQueue *parseQueue;
@property int extensions;
@property BOOL smartypants;
@property BOOL TOC;
@property (copy) NSString *styleName;
@property BOOL frontMatter;
@property BOOL syntaxHighlighting;
@property BOOL mermaid;
@property BOOL graphviz;
@property MPCodeBlockAccessoryType codeBlockAccesory;
@property BOOL lineNumbers;

@property (copy) NSString *highlightingThemeName;

@end


NS_INLINE void add_to_languages(
    NSString *lang, NSMutableArray *languages, NSDictionary *languageMap)
{
    if ([languages containsObject:lang])
        return;
    id dependencies = languageMap[lang][@"require"];
    if ([dependencies isKindOfClass:NSString.class])
        dependencies = @[dependencies];
    for (NSString *required in dependencies)
        add_to_languages(required, languages, languageMap);
    [languages addObject:lang];
}


NS_INLINE hoedown_buffer *language_addition(
    const hoedown_buffer *language, void *owner)
{
    NSMutableArray *languages = (__bridge NSMutableArray *)owner;
    NSString *lang = [[NSString alloc] initWithBytes:language->data
                                              length:language->size
                                            encoding:NSUTF8StringEncoding];

    static NSDictionary *aliasMap = nil;
    static NSDictionary *languageMap = nil;
    static dispatch_once_t token;
    dispatch_once(&token, ^{
        NSBundle *bundle = [NSBundle mainBundle];
        NSURL *url = [bundle URLForResource:@"syntax_highlighting"
                              withExtension:@"json"];
        NSDictionary *info =
            [NSJSONSerialization JSONObjectWithFileAtURL:url options:0
                                                   error:NULL];

        NSMutableDictionary *aliases = [info[@"aliases"] mutableCopy];
        url = [bundle URLForResource:@"components" withExtension:@"json"
                        subdirectory:@"Prism"];
        NSDictionary *components = [NSJSONSerialization JSONObjectWithFileAtURL:url
            options:0 error:NULL];
        NSMutableDictionary *names = [components[@"languages"] mutableCopy];
        [names removeObjectForKey:@"meta"];
        for (NSString *name in names)
        {
            id keys = names[name][@"alias"];
            if ([keys isKindOfClass:NSString.class])
                keys = @[keys];
            for (NSString *key in keys)
                aliases[key] = name;
        }
        aliasMap = [aliases copy];
        languageMap = [names copy];
    });

    if (!lang.length)
        return NULL;
    NSString *lowercase = lang.lowercaseString;
    NSString *canonical = aliasMap[lowercase] ?: lowercase;
    // 只接受内置语法和图表名，围栏中的内容不直接作为脚本路径。
    if (!languageMap[canonical] && !MPIsGraphvizLanguage(canonical))
        return NULL;
    add_to_languages(canonical, languages, languageMap);
    if ([lang isEqualToString:canonical])
        return NULL;
    NSData *data = [canonical dataUsingEncoding:NSUTF8StringEncoding];
    hoedown_buffer *mapped = hoedown_buffer_new(64);
    hoedown_buffer_put(mapped, data.bytes, data.length);
    return mapped;
}

@implementation MPRenderer

- (instancetype)init
{
    self = [super init];
    if (!self)
        return nil;

    self.currentHtml = @"";
    self.currentLanguages = @[];
    self.parseQueue = [[NSOperationQueue alloc] init];
    self.parseQueue.maxConcurrentOperationCount = 1; // Serial queue

    return self;
}

#pragma mark - Accessor

- (NSArray *)baseStylesheets
{
    NSString *defaultStyleName =
        MPStylePathForName([self.delegate rendererStyleName:self]);
    if (!defaultStyleName)
        return @[];
    NSURL *defaultStyle = [NSURL fileURLWithPath:defaultStyleName];
    NSMutableArray *stylesheets = [NSMutableArray array];
    [stylesheets addObject:[MPStyleSheet CSSWithURL:defaultStyle]];
    return stylesheets;
}

- (NSArray *)prismStylesheets
{
    NSString *name = [self.delegate rendererHighlightingThemeName:self];
    MPAsset *stylesheet =
        [MPStyleSheet CSSWithURL:MPHighlightingThemeURLForName(name)];

    NSMutableArray *stylesheets = [NSMutableArray arrayWithObject:stylesheet];

    if (self.rendererFlags & HOEDOWN_HTML_BLOCKCODE_LINE_NUMBERS)
    {
        NSURL *url = MPPrismPluginURL(@"line-numbers", @"css");
        [stylesheets addObject:[MPStyleSheet CSSWithURL:url]];
    }
    if ([self.delegate rendererCodeBlockAccesory:self]
        == MPCodeBlockAccessoryLanguageName)
    {
        NSURL *url = MPPrismPluginURL(@"toolbar", @"css");
        [stylesheets addObject:[MPStyleSheet CSSWithURL:url]];
    }

    return stylesheets;
}

- (NSArray *)prismScripts
{
    NSBundle *bundle = [NSBundle mainBundle];
    NSURL *url = [bundle URLForResource:@"prism-core.min" withExtension:@"js"
                           subdirectory:kMPPrismScriptDirectory];
    MPAsset *script = [MPScript javaScriptWithURL:url];
    NSMutableArray *scripts = [NSMutableArray arrayWithObject:script];
    for (NSString *language in self.currentLanguages)
    {
        for (NSURL *url in MPPrismScriptURLsForLanguage(language))
            [scripts addObject:[MPScript javaScriptWithURL:url]];
    }

    if (self.rendererFlags & HOEDOWN_HTML_BLOCKCODE_LINE_NUMBERS)
    {
        NSURL *url = MPPrismPluginURL(@"line-numbers", @"js");
        [scripts addObject:[MPScript javaScriptWithURL:url]];
    }
    if ([self.delegate rendererCodeBlockAccesory:self]
        == MPCodeBlockAccessoryLanguageName)
    {
        NSURL *toolbar = MPPrismPluginURL(@"toolbar", @"js");
        [scripts addObject:[MPScript javaScriptWithURL:toolbar]];
        NSURL *url = MPPrismPluginURL(@"show-language", @"js");
        [scripts addObject:[MPScript javaScriptWithURL:url]];
    }
    return scripts;
}

- (NSArray *)mathjaxScripts
{
    NSBundle *bundle = NSBundle.mainBundle;
    NSURL *setup = [bundle URLForResource:@"init" withExtension:@"js"
                             subdirectory:@"MathJax"];
    NSURL *library = [bundle URLForResource:@"tex-mml-svg" withExtension:@"js"
                               subdirectory:@"MathJax"];
    return @[[MPScript javaScriptWithURL:setup], [MPScript javaScriptWithURL:library]];
}

- (NSArray *)stylesheets
{
    NSMutableArray *stylesheets = [self.baseStylesheets mutableCopy];
    if ([self.delegate rendererHasSyntaxHighlighting:self])
        [stylesheets addObjectsFromArray:self.prismStylesheets];
    if ([self.delegate rendererCodeBlockAccesory:self] == MPCodeBlockAccessoryCustom)
        [stylesheets addObject:[MPStyleSheet CSSWithURL:MPExtensionURL(@"show-information", @"css")]];
    return stylesheets;
}

// 预览和导出共享相同的资源选择逻辑，普通文档无需加载图表引擎。
- (NSArray<MPScript *> *)scriptsWithHighlighting:(BOOL)highlighting
{
    id<MPRendererDelegate> delegate = self.delegate;
    NSMutableArray *scripts = [NSMutableArray array];
    if (highlighting)
        [scripts addObjectsFromArray:self.prismScripts];
    BOOL mermaid = [delegate rendererHasMermaid:self] &&
        [self.currentLanguages containsObject:@"mermaid"];
    BOOL viz = NO;
    if ([delegate rendererHasGraphviz:self])
    {
        for (NSString *language in self.currentLanguages)
        {
            if (MPIsGraphvizLanguage(language))
            {
                viz = YES;
                break;
            }
        }
    }
    if (mermaid)
        [scripts addObject:[MPScript javaScriptWithURL:MPExtensionURL(@"mermaid.min", @"js")]];
    if (viz)
        [scripts addObject:[MPScript javaScriptWithURL:MPExtensionURL(@"viz", @"js")]];
    if (mermaid || viz)
        [scripts addObject:[MPScript javaScriptWithURL:MPExtensionURL(@"diagrams", @"js")]];
    // Hoedown 将公式转为 \( 或 \[。保留原始 TeX、MathML 和实体编码的入口，
    // 让普通文档的预览与独立 HTML 省去整套 MathJax。
    NSString *html = self.currentHtml;
    if ([delegate rendererHasMathJax:self] &&
        ([html containsString:@"\\"] || [html containsString:@"$$"] ||
         [html localizedCaseInsensitiveContainsString:@"<math"] ||
         [html containsString:@"&#"]))
        [scripts addObjectsFromArray:self.mathjaxScripts];
    return scripts;
}

#pragma mark - Public
    
- (void)cancelPendingParse
{
    ++self.parseRevision;
    [self.parseQueue cancelAllOperations];
}

- (void)parseAndRenderNow
{
    // 在主线程取得一次完整快照，后台解析时不读编辑器和偏好设置。
    id<MPRendererDelegate> delegate = self.delegate;
    NSString *source = [[self.dataSource rendererMarkdown:self] copy] ?: @"";
    int flags = self.rendererFlags;
    int extensions = self.extensions = [delegate rendererExtensions:self];
    BOOL smartypants = self.smartypants = [delegate rendererHasSmartyPants:self];
    BOOL frontMatter = self.frontMatter = [delegate rendererDetectsFrontMatter:self];
    BOOL fold = self.foldFrontMatter = [NSUserDefaults.standardUserDefaults boolForKey:@"foldFrontMatter"];
    BOOL toc = self.TOC = [delegate rendererRendersTOC:self];
    [self cancelPendingParse];
    NSUInteger revision = self.parseRevision;
    __weak typeof(self) weakSelf = self;
    [self.parseQueue addOperationWithBlock:^{
        NSString *markdown = source;
        NSString *front = nil;
        NSUInteger offset = 0;
        if (frontMatter)
        {
            front = [[markdown frontMatter:&offset] HTMLTable];
            if (fold && front.length)
            {
                NSString *title = NSLocalizedString(@"YAML front matter", @"Collapsible YAML metadata");
                front = [NSString stringWithFormat:@"<details class=\"front-matter\"><summary>%@</summary>%@</details>",title,front];
            }
            markdown = [markdown substringFromIndex:offset];
        }
        NSMutableArray *languages = [NSMutableArray array];
        hoedown_renderer *renderer = hoedown_html_renderer_new(flags, MPHeadingLevels);
        renderer->blockcode = hoedown_patch_render_blockcode;
        hoedown_html_renderer_state_extra extra = {
            .heading_anchors = YES,
            .language_addition = language_addition, .owner = (__bridge void *)languages,
        };
        BOOL outline = toc && [markdown rangeOfString:@"[toc]"
                                               options:NSCaseInsensitiveSearch].location != NSNotFound;
        NSData *utf8 = [markdown dataUsingEncoding:NSUTF8StringEncoding];
        NSString *html = MPHTMLFromMarkdown(utf8,
            renderer, extensions, SIZE_MAX, smartypants, outline, extra);
        hoedown_html_renderer_free(renderer);
        if (front)
            html = [NSString stringWithFormat:@"%@\n%@", front, html ?: @""];
        NSString *previewBody = MPPreviewBody(html);
        NSMutableIndexSet *references = [NSMutableIndexSet indexSet];
        NSMutableArray *headings = [NSMutableArray array];
        NSMutableArray *levels = [NSMutableArray array];
        MPReferenceHandler collect = ^(NSUInteger location, NSUInteger level) {
            [references addIndex:offset + location];
            if (level && (!headings.count || [headings.lastObject unsignedIntegerValue] != offset + location))
            {
                [headings addObject:@(offset + location)];
                [levels addObject:@(level)];
            }
        };
        BOOL fenced = (extensions & HOEDOWN_EXT_FENCED_CODE) != 0;
#if MP_RUST_INDEX
        mp_markdown_references(utf8.bytes, utf8.length, fenced, (__bridge void *)collect, MPEmitReference);
#else
        MPFoundationReferences(markdown, fenced, collect);
#endif
        // 已经在执行的任务无法取消，只将最后一次编辑的结果交给预览。
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf || revision != strongSelf.parseRevision)
                return;
            strongSelf.renderedMarkdown = source;
            strongSelf.headingOffsets = headings;
            strongSelf.headingLevels = levels;
            strongSelf.scrollReferenceOffsets = references;
            strongSelf.currentHtml = html;
            strongSelf.previewBody = previewBody;
            strongSelf.currentLanguages = languages;
            [strongSelf render];
        });
    }];
}

- (BOOL)hasCurrentHTML
{
    return [self.renderedMarkdown isEqualToString:[self.dataSource rendererMarkdown:self]];
}

- (void)renderIfPreferencesChanged
{
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    BOOL changed = self.wrapCode != [defaults boolForKey:@"wrapCode"] ||
                   self.pageBreaks != [defaults boolForKey:@"pdfPageBreaks"];
    id<MPRendererDelegate> d = self.delegate;
    if (self.foldFrontMatter != [defaults boolForKey:@"foldFrontMatter"] ||
        [d rendererExtensions:self] != self.extensions
            || [d rendererHasSmartyPants:self] != self.smartypants
            || [d rendererRendersTOC:self] != self.TOC
            || [d rendererDetectsFrontMatter:self] != self.frontMatter)
    {
        [self parseAndRenderNow];
        return;
    }
    if ([d rendererHasSyntaxHighlighting:self] != self.syntaxHighlighting)
        changed = YES;
    else if ([d rendererHasMermaid:self] != self.mermaid)
        changed = YES;
    else if ([d rendererHasGraphviz:self] != self.graphviz)
        changed = YES;
    else if (!MPAreNilableStringsEqual(
            [d rendererHighlightingThemeName:self], self.highlightingThemeName))
        changed = YES;
    else if (!MPAreNilableStringsEqual(
            [d rendererStyleName:self], self.styleName))
        changed = YES;
    else if ([d rendererCodeBlockAccesory:self] != self.codeBlockAccesory)
        changed = YES;

    if (changed)
        [self render];
}

- (NSArray<NSURL *> *)previewScriptURLs
{
    NSMutableArray *urls = [NSMutableArray array];
    BOOL highlighting = [self.delegate rendererHasSyntaxHighlighting:self];
    for (MPScript *script in [self scriptsWithHighlighting:highlighting])
        if (script.url.isFileURL)
            [urls addObject:script.url];
    return urls;
}

- (void)render
{
    id<MPRendererDelegate> delegate = self.delegate;

    NSString *title = [self.dataSource rendererHTMLTitle:self];
    NSString *html = MPGetHTML(
        title, self.previewBody, self.stylesheets, MPAssetEmbedded,
        @[], MPAssetNone);
    self.wrapCode = [NSUserDefaults.standardUserDefaults boolForKey:@"wrapCode"];
    self.pageBreaks = [NSUserDefaults.standardUserDefaults boolForKey:@"pdfPageBreaks"];
    [delegate renderer:self didProduceHTMLOutput:html];

    self.styleName = [delegate rendererStyleName:self];
    self.syntaxHighlighting = [delegate rendererHasSyntaxHighlighting:self];
    self.mermaid = [delegate rendererHasMermaid:self];
    self.graphviz = [delegate rendererHasGraphviz:self];
    self.highlightingThemeName = [delegate rendererHighlightingThemeName:self];
    self.codeBlockAccesory = [delegate rendererCodeBlockAccesory:self];
}

- (NSString *)HTMLForExportWithStyles:(BOOL)withStyles
                         highlighting:(BOOL)withHighlighting
{
    NSMutableArray *styles = [NSMutableArray array];
    if (withStyles)
        [styles addObjectsFromArray:self.baseStylesheets];
    if (withHighlighting)
        [styles addObjectsFromArray:self.prismStylesheets];
    return MPGetHTML([self.dataSource rendererHTMLTitle:self], self.currentHtml,
        styles, MPAssetEmbedded, [self scriptsWithHighlighting:withHighlighting], MPAssetEmbedded);
}

@end
