//
//  MPEditorView.m
//  MacDown
//
//  Created by Tzu-ping Chung  on 30/8.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//
//  Portions Copyright (c) 2026 Roberto Bissanti.
//

#import "MPEditorView.h"
#import "MPEditing.h"
#import "MPPreferences.h"
#import "MPUtilities.h"
#import <fcntl.h>
#import <sys/stat.h>
#import <unistd.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>


@interface MPEditorView ()

@property NSRect contentRect;
@property (nonatomic, strong) NSIndexSet *cachedLines;
@property BOOL showWhitespace;
@property CGFloat trailingHeight;
@property BOOL performingFileDrop;

@end


@implementation MPEditorView

#pragma mark - Accessors

@synthesize contentRect = _contentRect;
@synthesize scrollsPastEnd = _scrollsPastEnd;

- (BOOL)scrollsPastEnd
{
    @synchronized(self) {
        return _scrollsPastEnd;
    }
}

- (NSArray<NSPasteboardType> *)acceptableDragTypes
{
    return [@[NSPasteboardTypeFileURL] arrayByAddingObjectsFromArray:super.acceptableDragTypes];
}

- (NSArray<NSPasteboardType> *)readablePasteboardTypes
{
    NSArray *types = super.readablePasteboardTypes;
    return self.performingFileDrop
        ? [@[NSPasteboardTypeFileURL] arrayByAddingObjectsFromArray:types] : types;
}

static NSDictionary *MPImageFileReadingOptions(void)
{
    return @{
        NSPasteboardURLReadingFileURLsOnlyKey: @YES,
        NSPasteboardURLReadingContentsConformToTypesKey: @[UTTypeImage.identifier],
    };
}

- (NSDragOperation)dragOperationForDraggingInfo:(id<NSDraggingInfo>)sender
                                          type:(NSPasteboardType)type
{
    // 让 NSTextView 负责光标定位和普通文本拖动。
    NSDragOperation operation = [super dragOperationForDraggingInfo:sender type:type];
    if (![type isEqualToString:NSPasteboardTypeFileURL])
        return operation;
    if (!self.editable || ![sender.draggingPasteboard canReadObjectForClasses:@[NSURL.class]
                                                                      options:MPImageFileReadingOptions()])
        return NSDragOperationNone;
    NSDragOperation mask = sender.draggingSourceOperationMask;
    return (mask & NSDragOperationCopy) ? NSDragOperationCopy : (mask & NSDragOperationLink);
}

static NSString *MPDroppedImageReference(NSURL *url, NSURL *folder)
{
    NSNumber *regular = nil;
    if (![url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:NULL] || !regular.boolValue)
        return nil;

    // 文档目录中使用可搬移的相对路径，无需把原图写入 Markdown。
    if (folder.isFileURL)
    {
        NSString *prefix = [folder.URLByResolvingSymlinksInPath.path stringByAppendingString:@"/"];
        NSString *path = url.URLByResolvingSymlinksInPath.path;
        NSRange base = [path rangeOfString:prefix options:NSAnchoredSearch];
        if (base.location != NSNotFound)
        {
            NSMutableCharacterSet *allowed = [NSCharacterSet.URLPathAllowedCharacterSet mutableCopy];
            [allowed removeCharactersInString:@"():%"];
            return [[path substringFromIndex:NSMaxRange(base)]
                stringByAddingPercentEncodingWithAllowedCharacters:allowed];
        }
    }

    // 未保存或目录外的图片保留原有内嵌方式。只处理本次拖入的图片，
    // 按文件内容确定格式，不向网页添加读取本地文件的接口。
    NSData *data = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:NULL];
    if (!data.length)
        return nil;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!source)
        return nil;
    NSString *identifier = (__bridge NSString *)CGImageSourceGetType(source);
    UTType *type = identifier ? [UTType typeWithIdentifier:identifier] : nil;
    BOOL valid = CGImageSourceGetCount(source) && [type conformsToType:UTTypeImage];
    CFRelease(source);
    NSString *mime = type.preferredMIMEType;
    if (!valid || !mime.length)
        return nil;
    return [NSString stringWithFormat:@"data:%@;base64,%@", mime,
            [data base64EncodedStringWithOptions:0]];
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender
{
    // 只在这次拖放中优先读文件 URL，普通粘贴保留系统原有的类型顺序。
    self.performingFileDrop = YES;
    @try
    {
        return [super performDragOperation:sender];
    }
    @finally
    {
        self.performingFileDrop = NO;
    }
}

- (BOOL)readSelectionFromPasteboard:(NSPasteboard *)board type:(NSPasteboardType)type
{
    if (!self.performingFileDrop || ![type isEqualToString:NSPasteboardTypeFileURL])
        return [super readSelectionFromPasteboard:board type:type];
    return [self insertDroppedImagesFromPasteboard:board];
}

- (BOOL)insertDroppedImagesFromPasteboard:(NSPasteboard *)board
{
    if (!self.editable)
        return NO;
    NSArray<NSURL *> *urls = [board readObjectsForClasses:@[NSURL.class]
                                                   options:MPImageFileReadingOptions()];
    if (!urls.count || urls.count != board.pasteboardItems.count)
        return NO;

    NSDocument *document = self.window.windowController.document;
    NSURL *folder = document.fileURL.URLByDeletingLastPathComponent;
    NSMutableArray<NSString *> *images = [NSMutableArray arrayWithCapacity:urls.count];
    for (NSURL *url in urls)
    {
        NSString *reference = MPDroppedImageReference(url, folder);
        if (!reference)
            return NO;
        [images addObject:[NSString stringWithFormat:@"![](%@)", reference]];
    }
    [self insertText:[images componentsJoinedByString:@"\n"] replacementRange:self.selectedRange];
    return YES;
}


- (NSIndexSet *)sourceLines
{
    if (!self.cachedLines)
    {
        NSMutableIndexSet *starts = [NSMutableIndexSet indexSetWithIndex:0];
        NSString *text = self.string;
        NSUInteger start = 0, end = 0;
        while (start < text.length)
        {
            [text getLineStart:NULL end:&start contentsEnd:&end forRange:NSMakeRange(start,0)];
            if (start > end)
                [starts addIndex:start];
        }
        self.cachedLines = starts;
    }
    return self.cachedLines;
}

- (BOOL)goToLine:(NSInteger)number
{
    if (number < 1 || (NSUInteger)number > self.sourceLines.count)
        return NO;
    __block NSUInteger current = 0;
    [self.sourceLines enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
        if (++current == (NSUInteger)number)
        {
            *stop = YES;
            self.selectedRange = NSMakeRange(index,0);
            [self scrollRangeToVisible:self.selectedRange];
            [self.window makeFirstResponder:self];
        }
    }];
    return YES;
}

- (void)updateMarkers
{
    NSScrollView *scroll = self.enclosingScrollView;
    BOOL numbers = [NSUserDefaults.standardUserDefaults boolForKey:@"editorLineNumbers"];
    if (numbers && ![scroll.verticalRulerView isKindOfClass:MPLineRuler.class])
        scroll.verticalRulerView = [[MPLineRuler alloc] initWithEditor:self];
    scroll.hasHorizontalRuler = NO;
    scroll.hasVerticalRuler = numbers;
    scroll.rulersVisible = numbers;
    if (!numbers)
        self.cachedLines = nil;
    self.showWhitespace = [NSUserDefaults.standardUserDefaults boolForKey:@"showInvisibles"];
    self.needsDisplay = YES;
}

- (void)drawRect:(NSRect)dirty
{
    [super drawRect:dirty];
    if (!self.showWhitespace || !self.string.length)
        return;
    // Draw only visible glyphs. Never replace the editor's layout manager or mutate text.
    NSPoint origin = self.textContainerOrigin;
    NSLayoutManager *layout = self.layoutManager;
    NSRange glyphs = [layout glyphRangeForBoundingRect:NSOffsetRect(dirty,-origin.x,-origin.y)
                                       inTextContainer:self.textContainer];
    NSDictionary *attrs = @{ NSForegroundColorAttributeName:
        [(self.textColor ?: NSColor.labelColor) colorWithAlphaComponent:0.4],
        NSFontAttributeName:[NSFont systemFontOfSize:11] };
    NSString *text = self.string;
    for (NSUInteger g = glyphs.location; g < NSMaxRange(glyphs); g++)
    {
        NSUInteger c = [layout characterIndexForGlyphAtIndex:g];
        if (c >= text.length) break;
        unichar ch = [text characterAtIndex:c];
        NSString *mark = ch == ' ' ? @"·" : ch == '\t' ? @"→" : ch == '\n' ? @"↵" : nil;
        if (!mark) continue;
        NSRect line = [layout lineFragmentRectForGlyphAtIndex:g effectiveRange:NULL];
        CGFloat x = NSMinX(line) + [layout locationForGlyphAtIndex:g].x;
        [mark drawAtPoint:NSMakePoint(origin.x+x,origin.y+NSMidY(line)-7) withAttributes:attrs];
    }
}

- (NSString *)savePastedPNG:(NSData *)png inFolder:(NSURL *)folder error:(NSError **)error
{
    MPPastedImageLocation location = MPPreferences.sharedInstance.pastedImageLocation;
    NSFileManager *files = NSFileManager.defaultManager;
    NSURL *destination = folder;
    if (location == MPPastedImageLocationCache)
    {
        destination = MPPastedImageCacheDirectory();
        if (![files createDirectoryAtURL:destination withIntermediateDirectories:YES attributes:nil error:error])
            return nil;
    }
    else if (!folder.isFileURL)
        return MPEmbeddedPNG(png);
    else if (location == MPPastedImageLocationAssets)
    {
        destination = [folder URLByAppendingPathComponent:@".assets" isDirectory:YES];
        if (mkdir(destination.fileSystemRepresentation, 0755) < 0 && errno != EEXIST)
        {
            if (error) *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:@{NSURLErrorKey:destination}];
            return nil;
        }
    }

    // Open the directory itself so a substituted .assets symlink cannot redirect the write.
    NSString *name = [NSString stringWithFormat:@"image-%@.png", NSUUID.UUID.UUIDString];
    int flags = O_RDONLY | O_DIRECTORY | O_CLOEXEC;
    if (location != MPPastedImageLocationDocument) flags |= O_NOFOLLOW;
    int dir = open(destination.path.fileSystemRepresentation, flags);
    int fd = dir < 0 ? -1 : openat(dir, name.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
    if (fd < 0)
    {
        if (error) *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:@{NSURLErrorKey:destination}];
        if (dir >= 0) close(dir);
        return nil;
    }
    NSFileHandle *handle = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
    BOOL saved = [handle writeData:png error:error] && [handle closeAndReturnError:error];
    if (!saved) unlinkat(dir, name.fileSystemRepresentation, 0);
    close(dir);
    if (!saved) return nil;
    if (location == MPPastedImageLocationCache)
        return [MPPastedImageCachePrefix() stringByAppendingString:name];
    return location == MPPastedImageLocationAssets ? [@".assets" stringByAppendingPathComponent:name] : name;
}

- (BOOL)pasteImageFromPasteboard:(NSPasteboard *)board
{
    if (!self.editable || [board stringForType:NSPasteboardTypeString] ||
        [board availableTypeFromArray:@[NSPasteboardTypeFileURL]])
        return NO;
    NSData *data = [board dataForType:NSPasteboardTypePNG] ?: [board dataForType:NSPasteboardTypeTIFF];
    if (!data.length) return NO;
    NSBitmapImageRep *image = [NSBitmapImageRep imageRepWithData:data];
    if (![image isKindOfClass:NSBitmapImageRep.class]) return NO;
    NSData *png = [image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    if (!png.length) return NO;
    NSDocument *document = self.window.windowController.document;
    NSURL *folder = document.fileURL.URLByDeletingLastPathComponent;
    NSError *error = nil;
    NSString *reference = [self savePastedPNG:png inFolder:folder error:&error];
    if (!reference)
    {
        [self presentError:error];
        return YES;
    }
    [self insertText:[NSString stringWithFormat:@"![](%@)",reference] replacementRange:self.selectedRange];
    return YES;
}

- (NSArray<NSPasteboardType> *)writablePasteboardTypes
{
    return [[super writablePasteboardTypes] arrayByAddingObject:@"net.daringfireball.markdown"];
}

- (BOOL)writeSelectionToPasteboard:(NSPasteboard *)board type:(NSPasteboardType)type
{
    if ([type isEqualToString:@"net.daringfireball.markdown"])
    {
        NSRange range = self.selectedRange;
        return range.length && [board setString:[self.string substringWithRange:range] forType:type];
    }
    return [super writeSelectionToPasteboard:board type:type];
}

- (void)paste:(id)sender
{
    if (![self pasteImageFromPasteboard:NSPasteboard.generalPasteboard])
        [super paste:sender];
}

- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item
{
    if (item.action == @selector(paste:) && self.editable &&
        [NSPasteboard.generalPasteboard availableTypeFromArray:@[NSPasteboardTypePNG,NSPasteboardTypeTIFF]])
        return YES;
    return [super validateUserInterfaceItem:item];
}

- (void)setScrollsPastEnd:(BOOL)scrollsPastEnd
{
    @synchronized(self) {
        if (_scrollsPastEnd == scrollsPastEnd)
            return;
        _scrollsPastEnd = scrollsPastEnd;
        if (scrollsPastEnd)
        {
            [[NSOperationQueue mainQueue] addOperationWithBlock:^{
                [self updateContentGeometry];
            }];
        }
        else
        {
            NSSize size = self.frame.size;
            size.height = MAX(NSHeight(self.contentRect), self.enclosingScrollView.contentSize.height);
            self.contentRect = NSZeroRect;
            [super setFrameSize:size];
        }
    }
}

- (NSRect)contentRect
{
    @synchronized(self) {
        if (NSEqualRects(_contentRect, NSZeroRect))
            return self.frame;
        return _contentRect;
    }
}

- (void)setContentRect:(NSRect)rect
{
    @synchronized(self) {
        _contentRect = rect;
    }
}

// NSTextView can recenter an offscreen caret when changing the sidebar width
// or finishing its animation. Keep the current reading position in both cases.
- (void)preserveScrollPositionDuringResize:(void (^)(void))resize
{
    NSClipView *clip = self.enclosingScrollView.contentView;
    NSPoint origin = clip.bounds.origin;
    resize();
    NSRect bounds = clip.bounds;
    if (NSEqualPoints(bounds.origin, origin)) return;
    bounds.origin = origin;
    [clip scrollToPoint:[clip constrainBoundsRect:bounds].origin];
}

- (void)viewDidEndLiveResize
{
    [self preserveScrollPositionDuringResize:^{ [super viewDidEndLiveResize]; }];
}

- (void)setFrameSize:(NSSize)newSize
{
    BOOL widthChanged = newSize.width != NSWidth(self.frame);
    if (self.scrollsPastEnd && !NSEqualRects(_contentRect, NSZeroRect))
    {
        CGFloat contentHeight = NSHeight(self.contentRect);
        CGFloat offset = MIN(contentHeight, self.enclosingScrollView.contentSize.height);
        offset -= self.trailingHeight + 2 * self.textContainerInset.height;
        // AppKit 也会用当前 frame 再次安排布局。留白只加在正文高度上。
        newSize.height = MAX(newSize.height, ceil(contentHeight + MAX(0, offset)));
    }
    if (widthChanged)
        [self preserveScrollPositionDuringResize:^{ [super setFrameSize:newSize]; }];
    else
        [super setFrameSize:newSize];
    if (widthChanged && self.scrollsPastEnd)
        [self updateContentGeometry];
}

/** Overriden to perform extra operation on initial text setup.
 *
 * When we first launch the editor, -didChangeText will *not* be called, so we
 * override this to perform required resizing. The -updateContentGeometry is wrapped
 * inside an NSOperation to be invoked later since the layout manager will not
 * be invoked when the text is first set.
 *
 * @see didChangeText
 * @see updateContentGeometry
 */
- (void)setString:(NSString *)string
{
    self.cachedLines = nil;
    [super setString:string];
    if (self.enclosingScrollView.rulersVisible)
        self.enclosingScrollView.verticalRulerView.needsDisplay = YES;
    if (self.scrollsPastEnd)
    {
        [[NSOperationQueue mainQueue] addOperationWithBlock:^{
            [self updateContentGeometry];
        }];
    }
}


#pragma mark - Overrides

/** Overriden to perform extra operation on text change.
 *
 * Updates content height, and invoke the resizing method to apply it.
 *
 * @see updateContentGeometry
 */
- (void)didChangeText
{
    self.cachedLines = nil;
    [super didChangeText];
    if (self.enclosingScrollView.rulersVisible)
        self.enclosingScrollView.verticalRulerView.needsDisplay = YES;
    if (self.scrollsPastEnd)
        [self updateContentGeometry];
}


#pragma mark - Layout

- (void)updateContentGeometry
{
    if (!self.scrollsPastEnd)
        return;
    static NSCharacterSet *visibleCharacterSet = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
        visibleCharacterSet = ws.invertedSet;
    });

    NSString *content = self.string;
    NSLayoutManager *manager = self.layoutManager;
    NSTextContainer *container = self.textContainer;
    [manager ensureLayoutForTextContainer:container];
    NSRect r = [manager usedRectForTextContainer:container];

    NSRange lastRange = [content rangeOfCharacterFromSet:visibleCharacterSet
                                                 options:NSBackwardsSearch];
    NSRect junkRect = r;
    if (lastRange.location != NSNotFound)
    {
        NSUInteger contentLength = content.length;
        NSUInteger firstJunkLocation = lastRange.location + lastRange.length;
        NSRange junkRange = NSMakeRange(firstJunkLocation,
                                        contentLength - firstJunkLocation);
        NSRange glyphs = [manager glyphRangeForCharacterRange:junkRange
                                          actualCharacterRange:NULL];
        junkRect = [manager boundingRectForGlyphRange:glyphs inTextContainer:container];
    }
    self.trailingHeight = junkRect.size.height;

    NSSize inset = self.textContainerInset;
    r.size.width += 2 * inset.width;
    r.size.height += 2 * inset.height;
    self.contentRect = r;

    NSSize size = self.frame.size;
    size.height = MAX(ceil(NSHeight(r)), self.enclosingScrollView.contentSize.height);
    [self setFrameSize:size];
}

@end
