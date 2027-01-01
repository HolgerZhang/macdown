#import "MPEditing.h"
#import "MacDownPlus-Swift.h"
#import "MPEditorView.h"

@implementation MPLineRuler

- (instancetype)initWithEditor:(MPEditorView *)editor
{
    self = [super initWithScrollView:editor.enclosingScrollView orientation:NSVerticalRuler];
    if (self)
    {
        self.clientView = editor;
        self.ruleThickness = 54;
    }
    return self;
}

- (void)drawHashMarksAndLabelsInRect:(NSRect)dirty
{
    MPEditorView *editor = (MPEditorView *)self.clientView;
    if (!editor)
        return;
    NSLayoutManager *layout = editor.layoutManager;
    NSRect visible = editor.visibleRect;
    NSPoint origin = editor.textContainerOrigin;
    NSRange glyphs = [layout glyphRangeForBoundingRect:NSOffsetRect(visible,-origin.x,-origin.y)
                                       inTextContainer:editor.textContainer];
    NSRange chars = [layout characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
    MPLineIndex *lines = editor.sourceLines;
    NSInteger first = [lines lineContaining:chars.location];
    NSColor *ink = editor.textColor ?: NSColor.labelColor;
    NSDictionary *attributes = @{
        NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightRegular],
        NSForegroundColorAttributeName:[ink colorWithAlphaComponent:0.65]
    };
    [(editor.backgroundColor.alphaComponent ? editor.backgroundColor : NSColor.textBackgroundColor) setFill];
    // AppKit may invalidate the entire scroll view when the ruler is tiled.
    // Keep the ruler background inside the gutter even when views do not clip.
    NSRectFill(NSIntersectionRect(dirty, self.bounds));
    for (NSInteger line = first; line < lines.count; line++)
    {
        NSUInteger index = [lines offsetAt:line];
        if (index > NSMaxRange(chars))
            break;
        NSRect rect = layout.extraLineFragmentRect;
        if (index < editor.string.length)
            rect = [layout lineFragmentRectForGlyphAtIndex:[layout glyphIndexForCharacterAtIndex:index]
                                            effectiveRange:NULL];
        NSString *label = @(line + 1).stringValue;
        NSSize size = [label sizeWithAttributes:attributes];
        NSPoint point = [self convertPoint:NSMakePoint(0,origin.y + NSMidY(rect)) fromView:editor];
        [label drawAtPoint:NSMakePoint(NSWidth(self.bounds)-size.width-8,round(point.y-size.height/2))
            withAttributes:attributes];
    }
}
@end
