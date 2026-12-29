//
//  NSDocumentController+Document.m
//  MacDown
//
//  Created by Tzu-ping Chung on 25/1.
//  Copyright (c) 2015 Tzu-ping Chung . All rights reserved.
//

#import "NSDocumentController+Document.h"

@implementation NSDocumentController (Document)

+ (BOOL)mp_shouldNoteRecentDocumentURL:(NSURL *)url
{
    if (!url.isFileURL || !url.path.length)
        return NO;

    // 帮助文档等由应用复制到临时目录，排除路径的符号链接写法。
    NSURL *temporary = NSFileManager.defaultManager.temporaryDirectory;
    NSString *path = url.URLByResolvingSymlinksInPath.path;
    NSString *prefix = [temporary.URLByResolvingSymlinksInPath.path
        stringByAppendingString:@"/"];
    return ![path hasPrefix:prefix];
}

- (void)mp_noteNewRecentDocumentURL:(NSURL *)url
{
    if (![NSDocumentController mp_shouldNoteRecentDocumentURL:url])
        return;

    if (NSThread.isMainThread)
        [self noteNewRecentDocumentURL:url];
    else
        dispatch_async(dispatch_get_main_queue(), ^{
            [self noteNewRecentDocumentURL:url];
        });
}

- (__kindof NSDocument *)createNewEmptyDocumentForURL:(NSURL *)url
        display:(BOOL)display error:(NSError * __autoreleasing *)error
{
    if (![[NSData data] writeToURL:url options:NSDataWritingWithoutOverwriting error:error])
        return nil;

    NSDocument *doc = [self openUntitledDocumentAndDisplay:display
                                                     error:error];
    if (!doc)
        return doc;

    doc.draft = YES;
    doc.fileURL = url;
    [self mp_noteNewRecentDocumentURL:url];
    return doc;
}

@end
