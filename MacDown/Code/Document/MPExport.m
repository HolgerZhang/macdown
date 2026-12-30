#import "MPExport.h"
#import "MPMainController.h"
#import "MPRenderer.h"
@import PDFKit;

@interface MPDocument (ExportSource)
@property (nonatomic, readonly) MPRenderer *renderer;
- (void)withCurrentHTML:(dispatch_block_t)action;
@end

static NSData *MPNumberedPDF(NSURL *url)
{
    PDFDocument *pdf = [[PDFDocument alloc] initWithURL:url];
    if (!pdf.pageCount) return nil;
    for (NSUInteger i = 0; i < pdf.pageCount; i++)
    {
        PDFPage *page = [pdf pageAtIndex:i];
        NSRect box = [page boundsForBox:kPDFDisplayBoxMediaBox];
        NSRect footer = NSMakeRect(NSMidX(box)-60,NSMinY(box)+9,120,16);
        PDFAnnotation *label = [[PDFAnnotation alloc] initWithBounds:footer
            forType:PDFAnnotationSubtypeFreeText withProperties:nil];
        label.contents = [NSString stringWithFormat:@"%lu / %lu",
            (unsigned long)i+1,(unsigned long)pdf.pageCount];
        label.font = [NSFont systemFontOfSize:10];
        label.fontColor = NSColor.darkGrayColor;
        label.alignment = NSTextAlignmentCenter;
        label.color = NSColor.clearColor;
        label.border = [PDFBorder new];
        label.border.lineWidth = 0;
        label.shouldPrint = YES;
        [page addAnnotation:label];
    }
    return pdf.dataRepresentation;
}

@implementation MPDocument (MPExport)

- (void)exportPDFToURL:(NSURL *)url replaceExisting:(BOOL)replace
            completion:(void (^)(NSError *))completion
{
    // Print to a unique temporary file. A failed operation leaves the destination intact.
    NSURL *file = [[NSFileManager.defaultManager.temporaryDirectory
        URLByAppendingPathComponent:NSUUID.UUID.UUIDString] URLByAppendingPathExtension:@"pdf"];
    BOOL number = [NSUserDefaults.standardUserDefaults boolForKey:@"pdfPageNumbers"];
    NSMutableDictionary *settings = [@{NSPrintJobDisposition:NSPrintSaveJob,
                                       NSPrintJobSavingURL:file} mutableCopy];
    if (number) settings[NSPrintBottomMargin] = @(MAX(self.printInfo.bottomMargin,32));
    void (^finish)(BOOL) = ^(BOOL printed) {
        NSError *error = nil;
        NSData *data = nil;
        if (printed)
            data = number ? MPNumberedPDF(file) : [NSData dataWithContentsOfURL:file options:0 error:&error];
        if (data.length)
            [data writeToURL:url options:replace ? NSDataWritingAtomic : NSDataWritingWithoutOverwriting error:&error];
        else if (!error)
            error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil];
        [NSFileManager.defaultManager removeItemAtURL:file error:nil];
        completion(error);
    };
    [self printDocumentWithSettings:settings showPrintPanel:NO delegate:self
        didPrintSelector:@selector(exportDocument:didPrint:contextInfo:)
        contextInfo:(__bridge_retained void *)[finish copy]];
}

- (void)exportDocument:(NSDocument *)document didPrint:(BOOL)printed contextInfo:(void *)context
{
    void (^finish)(BOOL) = CFBridgingRelease(context);
    finish(printed);
}
@end

int MPExportCommand(const char *destination, const char *source)
{
    NSURL *input = [NSURL fileURLWithFileSystemRepresentation:source isDirectory:NO relativeToURL:nil];
    NSURL *output = [NSURL fileURLWithFileSystemRepresentation:destination isDirectory:NO relativeToURL:nil];
    BOOL pdf = [output.pathExtension.lowercaseString isEqualToString:@"pdf"];
    if (!pdf && ![output.pathExtension.lowercaseString isEqualToString:@"html"])
    {
        fprintf(stderr,"macdown: expected an .html or .pdf output path.\n");
        return EXIT_FAILURE;
    }
    if ([NSFileManager.defaultManager fileExistsAtPath:output.path])
    {
        fprintf(stderr,"macdown: output already exists.\n");
        return EXIT_FAILURE;
    }
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyProhibited];
    [NSApp finishLaunching];
    [MPMainController copyFiles];
    MPDocument *document = [MPDocument new];
    __block NSError *error = nil;
    NSData *data = [NSData dataWithContentsOfURL:input options:0 error:&error];
    document.fileType = @"net.daringfireball.markdown";
    if (data && [document readFromData:data ofType:document.fileType error:&error])
    {
        document.fileURL = input;
        [document makeWindowControllers];
        (void)document.windowControllers.firstObject.window;
        __block BOOL done = NO;
        [NSOperationQueue.mainQueue addOperationWithBlock:^{
            if (pdf)
            {
                [document exportPDFToURL:output replaceExisting:NO completion:^(NSError *failure) {
                    error = failure;
                    done = YES;
                }];
                return;
            }
            [document withCurrentHTML:^{
                NSString *html = [document.renderer HTMLForExportWithStyles:YES highlighting:YES];
                if (html)
                    [[html dataUsingEncoding:NSUTF8StringEncoding] writeToURL:output
                        options:NSDataWritingWithoutOverwriting error:&error];
                else
                    error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil];
                done = YES;
            }];
        }];
        while (!done)
            @autoreleasepool {
                [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
            }
        [document close];
    }
    if (!error) return EXIT_SUCCESS;
    fprintf(stderr,"macdown: %s\n",error.localizedDescription.UTF8String);
    return EXIT_FAILURE;
}
