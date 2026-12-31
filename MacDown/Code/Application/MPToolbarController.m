//
//  MPToolbarController.m
//  MacDown
//
//  Created by Niklas Berglund on 2017-02-12.
//  Copyright © 2017 Tzu-ping Chung . All rights reserved.
//

#import "MPToolbarController.h"

// Because we're creating selectors for methods which aren't in this class
#pragma GCC diagnostic ignored "-Wundeclared-selector"
#pragma clang diagnostic ignored "-Wundeclared-selector"


@implementation MPToolbarController
{
    NSArray<NSToolbarItem *> *toolbarItems;
    NSArray<NSToolbarItemIdentifier> *toolbarItemIdentifiers;
}

- (instancetype)init
{
    self = [super init];
    if (self)
        [self setupToolbarItems];
    return self;
}

- (void)setupToolbarItems
{
    NSToolbarItem *sidebar = [self toolbarItemWithIdentifier:@"sidebar"
        label:NSLocalizedString(@"Toggle Sidebar", @"")
        icon:@"sidebar.left" action:@selector(toggleNavigator:)];
    sidebar.toolTip = NSLocalizedString(@"Show or hide the outline and file browser", @"");
    sidebar.visibilityPriority = NSToolbarItemVisibilityPriorityHigh;

    NSMenuToolbarItem *layout = [[NSMenuToolbarItem alloc] initWithItemIdentifier:@"layout"];
    layout.label = NSLocalizedString(@"Layout", @"Layout toolbar button");
    layout.paletteLabel = layout.label;
    layout.toolTip = layout.label;
    layout.image = [NSImage imageWithSystemSymbolName:@"rectangle.split.2x1"
                           accessibilityDescription:layout.label];
    // Populate the menu before assigning it. AppKit can hide the first item
    // added to an already attached empty pull-down as the button title.
    NSMenu *menu = [[NSMenu alloc] initWithTitle:layout.label];
    [menu addItemWithTitle:NSLocalizedString(@"Hide Editor Pane", @"")
        action:@selector(toggleEditorPane:) keyEquivalent:@""];
    [menu addItemWithTitle:NSLocalizedString(@"Hide Preview Pane", @"")
        action:@selector(togglePreviewPane:) keyEquivalent:@""];
    layout.menu = menu;

    toolbarItems = @[
        sidebar,
        [self toolbarItemGroupWithIdentifier:@"indent-group" label:NSLocalizedString(@"Shift Left/Right", @"") items:@[
            [self toolbarItemWithIdentifier:@"shift-left" label:NSLocalizedString(@"Shift Left", @"Shift text to the left toolbar button") icon:@"decrease.indent" action:@selector(unindent:)],
            [self toolbarItemWithIdentifier:@"shift-right" label:NSLocalizedString(@"Shift Right", @"Shift text to the right toolbar button") icon:@"increase.indent" action:@selector(indent:)]
            ]
        ],
        [self toolbarItemGroupWithIdentifier:@"text-formatting-group" label:NSLocalizedString(@"Text Styles", @"") items:@[
            [self toolbarItemWithIdentifier:@"bold" label:NSLocalizedString(@"Strong", @"Strong toolbar button") icon:@"bold" action:@selector(toggleStrong:)],
            [self toolbarItemWithIdentifier:@"italic" label:NSLocalizedString(@"Emphasize", @"Emphasize toolbar button") icon:@"italic" action:@selector(toggleEmphasis:)],
            [self toolbarItemWithIdentifier:@"underline" label:NSLocalizedString(@"Underline", @"Underline toolbar button") icon:@"underline" action:@selector(toggleUnderline:)]
            ]
         ],
        [self toolbarItemGroupWithIdentifier:@"heading-group" label:NSLocalizedString(@"Headings", @"") items:@[
            [self toolbarItemWithIdentifier:@"heading1" label:NSLocalizedString(@"Heading 1", @"Heading 1 toolbar button") icon:@"ToolbarIconHeading1" action:@selector(convertToH1:)],
            [self toolbarItemWithIdentifier:@"heading2" label:NSLocalizedString(@"Heading 2", @"Heading 2 toolbar button") icon:@"ToolbarIconHeading2" action:@selector(convertToH2:)],
            [self toolbarItemWithIdentifier:@"heading3" label:NSLocalizedString(@"Heading 3", @"Heading 3 toolbar button") icon:@"ToolbarIconHeading3" action:@selector(convertToH3:)]
            ]
         ],
        [self toolbarItemGroupWithIdentifier:@"list-group" label:NSLocalizedString(@"Ordered/Unordered List", @"") items:@[
            [self toolbarItemWithIdentifier:@"unordered-list" label:NSLocalizedString(@"Unordered List", @"Unordered list toolbar button") icon:@"list.bullet" action:@selector(toggleUnorderedList:)],
            [self toolbarItemWithIdentifier:@"ordered-list" label:NSLocalizedString(@"Ordered List", @"Ordered list toolbar button") icon:@"list.number" action:@selector(toggleOrderedList:)]
            ]
         ],
        [self toolbarItemWithIdentifier:@"blockquote" label:NSLocalizedString(@"Blockquote", @"Blockquote toolbar button") icon:@"text.quote" action:@selector(toggleBlockquote:)],
        [self toolbarItemWithIdentifier:@"code" label:NSLocalizedString(@"Inline Code", @"Inline code toolbar button") icon:@"chevron.left.forwardslash.chevron.right" action:@selector(toggleInlineCode:)],
        [self toolbarItemWithIdentifier:@"link" label:NSLocalizedString(@"Link", @"Link toolbar button") icon:@"link" action:@selector(toggleLink:)],
        [self toolbarItemWithIdentifier:@"image" label:NSLocalizedString(@"Image", @"Image toolbar button") icon:@"photo" action:@selector(toggleImage:)],
        [self toolbarItemWithIdentifier:@"copy-html" label:NSLocalizedString(@"Copy HTML", @"Copy HTML toolbar button") icon:@"doc.on.doc" action:@selector(copyHtml:)],
        [self toolbarItemWithIdentifier:@"comment" label:NSLocalizedString(@"Comment", @"Comment toolbar button") icon:@"text.bubble" action:@selector(toggleComment:)],
        [self toolbarItemWithIdentifier:@"highlight" label:NSLocalizedString(@"Highlight", @"Highlight toolbar button") icon:@"highlighter" action:@selector(toggleHighlight:)],
        [self toolbarItemWithIdentifier:@"strikethrough" label:NSLocalizedString(@"Strikethrough", @"Strikethrough toolbar button") icon:@"strikethrough" action:@selector(toggleStrikethrough:)],
        layout,
    ];
    toolbarItemIdentifiers = [toolbarItems valueForKey:@"itemIdentifier"];
}

#pragma mark - NSToolbarDelegate
- (NSArray<NSString *> *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar
{
    NSMutableArray *identifiers = [NSMutableArray new];
    NSArray *spaceAfter = @[@"heading-group", @"list-group", @"code",
                            @"image", @"copy-html"];
    for (NSString *identifier in toolbarItemIdentifiers)
    {
        if ([identifier isEqualToString:@"comment"]
            || [identifier isEqualToString:@"highlight"]
            || [identifier isEqualToString:@"strikethrough"])
            continue;

        [identifiers addObject:identifier];
        if ([spaceAfter containsObject:identifier])
            [identifiers addObject:NSToolbarFlexibleSpaceItemIdentifier];
    }
    return [identifiers copy];
}

- (NSArray<NSString *> *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar
{
    return toolbarItemIdentifiers;
}

- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar
      itemForItemIdentifier:(NSToolbarItemIdentifier)identifier
  willBeInsertedIntoToolbar:(BOOL)flag
{
    NSUInteger index = [toolbarItemIdentifiers indexOfObject:identifier];
    if (index == NSNotFound)
        return nil;

    // The document outlet is connected after the toolbar controller is created.
    NSToolbarItem *item = toolbarItems[index];
    if ([item isKindOfClass:NSToolbarItemGroup.class])
    {
        for (NSToolbarItem *button in ((NSToolbarItemGroup *)item).subitems)
            button.target = self.document;
    }
    else if ([item isKindOfClass:NSMenuToolbarItem.class])
    {
        for (NSMenuItem *entry in ((NSMenuToolbarItem *)item).menu.itemArray)
            entry.target = self.document;
    }
    else
        item.target = self.document;
    return item;
}

#pragma mark - Toolbar item factory methods

- (NSToolbarItemGroup *)toolbarItemGroupWithIdentifier:(NSToolbarItemIdentifier)identifier
                                                label:(NSString *)label
                                                items:(NSArray<NSToolbarItem *> *)items
{
    NSToolbarItemGroup *group = [[NSToolbarItemGroup alloc] initWithItemIdentifier:identifier];
    group.subitems = items;
    group.label = label;
    group.paletteLabel = label;
    return group;
}

- (NSToolbarItem *)toolbarItemWithIdentifier:(NSToolbarItemIdentifier)identifier
                                      label:(NSString *)label
                                       icon:(NSString *)name
                                     action:(SEL)action
{
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:identifier];
    item.label = label;
    item.paletteLabel = label;
    item.toolTip = label;
    NSImage *image = [NSImage imageWithSystemSymbolName:name accessibilityDescription:label];
    if (!image)
    {
        // The heading levels use the app's H1, H2 and H3 template artwork.
        image = [[NSImage imageNamed:name] copy];
        image.template = YES;
        image.accessibilityDescription = label;
        image.size = NSMakeSize(22, 22);
    }
    item.image = image;
    item.action = action;
    return item;
}

@end
