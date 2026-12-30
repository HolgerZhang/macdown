#import <XCTest/XCTest.h>
#import "MPToolbarController.h"


@interface MPToolbarControllerTests : XCTestCase
@end


@implementation MPToolbarControllerTests

- (void)testDefaultLayout
{
    MPToolbarController *controller = [MPToolbarController new];
    NSString *space = NSToolbarFlexibleSpaceItemIdentifier;
    NSArray *expected = @[
        @"sidebar", @"indent-group", @"text-formatting-group", @"heading-group", space,
        @"list-group", space, @"blockquote", @"code", space, @"link",
        @"image", space, @"copy-html", space, @"layout"
    ];
    NSToolbar *toolbar = [NSToolbar new];
    NSArray *layout = [controller toolbarDefaultItemIdentifiers:toolbar];
    XCTAssertEqualObjects(layout, expected);
}

- (void)testFormattingInDocumentWindow
{
    MPDocument *document = [MPDocument new];
    [document makeWindowControllers];
    NSWindow *window = document.windowControllers.firstObject.window;
    NSToolbar *toolbar = window.toolbar;
    NSToolbarItem *item = [toolbar.delegate toolbar:toolbar
        itemForItemIdentifier:@"text-formatting-group"
        willBeInsertedIntoToolbar:NO];
    NSSegmentedControl *control = (NSSegmentedControl *)item.view;
    XCTAssertEqual(control.segmentCount, 3);
    XCTAssertNotNil(control.target);
    XCTAssertEqual([(MPToolbarController *)toolbar.delegate document], document);

    // Wait for the document's queued editor setup and initial render.
    NSString *text = @"MacDown";
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    XCTAssertTrue([document readFromData:data ofType:document.fileType
                                   error:NULL]);
    NSPredicate *rendered = [NSPredicate predicateWithFormat:
        @"html CONTAINS %@", @"<p>MacDown</p>"];
    [self expectationForPredicate:rendered evaluatedWithObject:document
                          handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];

    NSTextView *editor = [document valueForKey:@"editor"];
    editor.selectedRange = NSMakeRange(0, text.length);
    NSArray *formatted = @[@"**MacDown**", @"*MacDown*", @"_MacDown_"];
    NSArray *buttons = [control.cell accessibilityChildren];
    XCTAssertEqual(buttons.count, formatted.count);
    for (NSUInteger i = 0; i < MIN(buttons.count, formatted.count); i++)
    {
        [buttons[i] accessibilityPerformPress];
        XCTAssertEqualObjects(document.markdown, formatted[i]);
        [buttons[i] accessibilityPerformPress];
        XCTAssertEqualObjects(document.markdown, text);
    }

    XCTAssertEqual(control.selectedSegment, -1);
    XCTAssertTrue([NSApp sendAction:control.action to:control.target
                                 from:control]);
    XCTAssertEqualObjects(document.markdown, text);
    XCTAssertEqualObjects([document dataOfType:document.fileType error:NULL],
                          data);
    [document close];
}

@end
