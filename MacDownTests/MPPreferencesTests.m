//
//  MPPreferencesTests.m
//  MPPreferencesTests
//
//  Created by Tzu-ping Chung  on 6/06/2014.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import <XCTest/XCTest.h>
#import "MPPreferences.h"

@interface MPPreferencesTests : XCTestCase
@property MPPreferences *preferences;
@property NSDictionary *oldFontInfo;
@end


@implementation MPPreferencesTests

- (void)setUp
{
    [super setUp];
    self.preferences = [MPPreferences sharedInstance];
    self.oldFontInfo = [self.preferences.editorBaseFontInfo copy];

}

- (void)tearDown
{
    self.preferences.editorBaseFontInfo = self.oldFontInfo;
    [self.preferences synchronize];
    [super tearDown];
}

- (void)testFont
{
    NSFont *font = [NSFont systemFontOfSize:[NSFont systemFontSize]];
    self.preferences.editorBaseFont = font;

    XCTAssertTrue([self.preferences synchronize],
                  @"Failed to synchronize user defaults.");

    NSFont *result = [self.preferences.editorBaseFont copy];
    XCTAssertEqualObjects(font, result,
                          @"Preferences not preserving font info correctly.");
}

- (void)testSparkleFeedSelection
{
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    NSDictionary *transport = info[@"NSAppTransportSecurity"];
    XCTAssertFalse([transport[@"NSAllowsArbitraryLoads"] boolValue]);
    XCTAssertNil(transport[@"NSExceptionDomains"]);
    XCTAssertTrue([info[@"SUPublicEDKey"] length] > 0);
    NSMenu *menu = NSApp.mainMenu.itemArray.firstObject.submenu;
    NSMenuItem *item = nil;
    for (NSMenuItem *candidate in menu.itemArray)
    {
        if (candidate.action == NSSelectorFromString(@"checkForUpdates:"))
            item = candidate;
    }
    XCTAssertNotNil(item);
    id controller = item.target;
    XCTAssertEqualObjects(NSStringFromClass([controller class]), @"SPUStandardUpdaterController");
    id updater = [controller valueForKey:@"updater"];
    BOOL previous = self.preferences.updateIncludesPreReleases;
    @try
    {
        for (NSString *channel in @[@"stable", @"testing"])
        {
            self.preferences.updateIncludesPreReleases = [channel isEqual:@"testing"];
            NSURL *feed = [updater valueForKey:@"feedURL"];
            NSString *expected = [NSString stringWithFormat:
                @"https://raw.githubusercontent.com/HolgerZhang/macdown/refs/heads/modernize/arm64/Updates/%@.xml", channel];
            XCTAssertEqualObjects(feed.absoluteString, expected);
        }
    }
    @finally
    {
        self.preferences.updateIncludesPreReleases = previous;
    }
}

@end
