#import <Cocoa/Cocoa.h>
@class MPEditorView;

@interface MPLineRuler : NSRulerView
- (instancetype)initWithEditor:(MPEditorView *)editor;
@end
