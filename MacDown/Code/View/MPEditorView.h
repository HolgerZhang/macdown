//
//  MPEditorView.h
//  MacDown
//
//  Created by Tzu-ping Chung  on 30/8.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import <Cocoa/Cocoa.h>

@class MPLineIndex;

@interface MPEditorView : NSTextView

@property BOOL scrollsPastEnd;
- (NSRect)contentRect;
- (void)updateContentGeometry;

@property (nonatomic, readonly) MPLineIndex *sourceLines;
- (void)updateMarkers;
- (BOOL)goToLine:(NSInteger)number;
- (BOOL)pasteImageFromPasteboard:(NSPasteboard *)board;
@end
