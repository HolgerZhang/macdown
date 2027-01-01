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
        space, NSToolbarToggleSidebarItemIdentifier, NSToolbarSidebarTrackingSeparatorItemIdentifier,
        @"indent-group", @"text-formatting-group", @"heading-group", space,
        @"list-group", space, @"blockquote", @"code", space, @"link",
        @"table", @"image", space, @"copy-html", space, @"layout"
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
    NSToolbarItemGroup *group = (NSToolbarItemGroup *)[toolbar.delegate toolbar:toolbar
        itemForItemIdentifier:@"text-formatting-group" willBeInsertedIntoToolbar:NO];
    [window setFrameAutosaveName:@""];
    [window setFrame:NSMakeRect(50, 80, 1080, 620) display:YES];
    toolbar.visible = YES;
    [window orderBack:nil];
    [toolbar validateVisibleItems];
    XCTAssertEqual(group.subitems.count, 3);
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
    // Use the actual AppKit buttons, including the document's target/action wiring.
    NSMutableDictionary *buttonsByLabel = [NSMutableDictionary dictionary];
    for (id bar in window.accessibilityChildren)
    {
        if (![bar respondsToSelector:@selector(accessibilityRole)] ||
            ![[bar accessibilityRole] isEqual:NSAccessibilityToolbarRole])
            continue;
        for (id item in [bar accessibilityChildren])
        {
            if (![[item accessibilityRole] isEqual:NSAccessibilityGroupRole])
                continue;
            for (id button in [item accessibilityChildren])
            {
                if ([button accessibilityLabel])
                    buttonsByLabel[[button accessibilityLabel]] = button;
            }
        }
    }
    for (NSUInteger i = 0; i < formatted.count; i++)
    {
        id button = buttonsByLabel[[group.subitems[i] label]];
        XCTAssertNotNil(button);
        [button accessibilityPerformPress];
        XCTAssertEqualObjects(document.markdown, formatted[i]);
        [button accessibilityPerformPress];
        XCTAssertEqualObjects(document.markdown, text);
    }

    XCTAssertEqualObjects([document dataOfType:document.fileType error:NULL],
                          data);
    [document close];
}

- (void)testWideWindowLayoutRestoresEditorFromPreviewOnly
{
    MPDocument *document = [MPDocument new];
    [document makeWindowControllers];
    NSWindow *window = document.windowControllers.firstObject.window;
    [window setFrameAutosaveName:@""];
    [window setFrame:NSMakeRect(50, 80, 1600, 450) display:YES];
    NSToolbar *toolbar = window.toolbar;
    toolbar.visible = YES;
    [window orderBack:nil];
    [document showPreviewOnly];
    [toolbar validateVisibleItems];

    NSMenuToolbarItem *layout = (NSMenuToolbarItem *)toolbar.items.lastObject;
    XCTAssertEqualObjects(layout.itemIdentifier, @"layout");
    XCTAssertTrue([toolbar.visibleItems containsObject:layout]);
    NSMenu *menu = layout.menu;
    [menu update];
    XCTAssertEqual(menu.numberOfItems, 2);
    NSMenuItem *restore = menu.itemArray.firstObject;
    XCTAssertFalse(restore.hidden);
    XCTAssertTrue(restore.enabled);
    XCTAssertEqualObjects(restore.title, NSLocalizedString(@"Restore Editor Pane", @""));
    XCTAssertFalse(document.editorVisible);
    XCTAssertTrue(document.previewVisible);

    [menu performActionForItemAtIndex:0];
    XCTAssertTrue(document.editorVisible);
    XCTAssertTrue(document.previewVisible);
    [menu update];
    XCTAssertFalse(restore.hidden);
    XCTAssertEqualObjects(restore.title, NSLocalizedString(@"Hide Editor Pane", @""));
    XCTAssertFalse(menu.itemArray.lastObject.hidden);
    [document close];
}

- (void)testNativeItemsAndLayoutInOverflowMenu
{
    MPDocument *document = [MPDocument new];
    [document makeWindowControllers];
    NSWindow *window = document.windowControllers.firstObject.window;
    [window setFrameAutosaveName:@""];
    NSToolbar *toolbar = window.toolbar;
    toolbar.visible = YES;
    [window setFrame:NSMakeRect(50, 80, 610, 450) display:YES];
    [window orderBack:nil];
    [toolbar validateVisibleItems];

    for (NSString *identifier in [toolbar.delegate toolbarAllowedItemIdentifiers:toolbar])
    {
        NSToolbarItem *item = [toolbar.delegate toolbar:toolbar
            itemForItemIdentifier:identifier willBeInsertedIntoToolbar:NO];
        if ([identifier isEqual:NSToolbarToggleSidebarItemIdentifier] ||
            [identifier isEqual:NSToolbarSidebarTrackingSeparatorItemIdentifier])
            continue;
        XCTAssertNotNil(item);
        XCTAssertNil(item.view);
        if ([item isKindOfClass:NSMenuToolbarItem.class])
            continue;
        NSArray *buttons = [item isKindOfClass:NSToolbarItemGroup.class]
            ? ((NSToolbarItemGroup *)item).subitems : @[item];
        for (NSToolbarItem *button in buttons)
        {
            XCTAssertNil(button.view);
            XCTAssertNotNil(button.image, @"%@", button.itemIdentifier);
            XCTAssertEqual(button.target, document);
            XCTAssertTrue([document respondsToSelector:button.action]);
        }
    }

    NSMenuToolbarItem *layout = (NSMenuToolbarItem *)toolbar.items.lastObject;
    XCTAssertEqualObjects(layout.itemIdentifier, @"layout");
    XCTAssertTrue([layout isKindOfClass:NSMenuToolbarItem.class]);
    XCTAssertNotNil(layout.image);
    XCTAssertFalse([toolbar.visibleItems containsObject:layout]);
    NSMenu *menu = layout.menuFormRepresentation.submenu;
    XCTAssertEqual(menu.numberOfItems, 2);
    for (NSMenuItem *entry in menu.itemArray)
    {
        [menu update];
        XCTAssertFalse(entry.hidden);
        XCTAssertTrue(entry.enabled);
        NSString *title = entry.title;
        XCTAssertTrue([NSApp sendAction:entry.action to:entry.target from:entry]);
        [menu update];
        XCTAssertFalse(entry.hidden);
        XCTAssertNotEqualObjects(title, entry.title);
        XCTAssertTrue([NSApp sendAction:entry.action to:entry.target from:entry]);
        [menu update];
        XCTAssertEqualObjects(title, entry.title);
    }
    [document close];
}

@end
