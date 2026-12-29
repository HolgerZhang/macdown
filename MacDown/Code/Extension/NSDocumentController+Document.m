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

- (void)createNewEmptyDocumentForURL:(NSURL *)url display:(BOOL)display
    completionHandler:(void (^)(NSDocument *document, BOOL alreadyOpen, NSError *error))handler
{
    NSError *error = nil;
    if (![[NSData data] writeToURL:url options:NSDataWritingWithoutOverwriting error:&error])
    {
        handler(nil, NO, error);
        return;
    }

    // 文件已经落盘，由 AppKit 读取并登记，保留文件协调和正常的关闭行为。
    [self openDocumentWithContentsOfURL:url display:display completionHandler:handler];
}

@end
