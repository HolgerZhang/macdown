//
//  NSDocumentController+Document.h
//  MacDown
//
//  Created by Tzu-ping Chung on 25/1.
//  Copyright (c) 2015 Tzu-ping Chung . All rights reserved.
//

#import <Cocoa/Cocoa.h>

@interface NSDocumentController (Document)

- (void)createNewEmptyDocumentForURL:(NSURL *)url display:(BOOL)display
    completionHandler:(void (^)(NSDocument *document, BOOL alreadyOpen, NSError *error))handler;

+ (BOOL)mp_shouldNoteRecentDocumentURL:(NSURL *)url;
- (void)mp_noteNewRecentDocumentURL:(NSURL *)url;

@end
