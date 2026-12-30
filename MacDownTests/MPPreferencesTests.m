//
//  MPPreferencesTests.m
//  MPPreferencesTests
//
//  Created by Tzu-ping Chung  on 6/06/2014.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import <XCTest/XCTest.h>
#import <Sparkle/SUStandardVersionComparator.h>
#import "MPPreferences.h"
#import "MPUtilities.h"
#import "MPGlobals.h"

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

- (void)testProductIdentityKeepsExistingSettingsAndDocuments
{
    NSBundle *app = NSBundle.mainBundle;
    XCTAssertEqualObjects(app.infoDictionary[@"CFBundleDisplayName"], @"MacDown+");
    XCTAssertEqualObjects(app.infoDictionary[@"CFBundleName"], kMPApplicationName);
    XCTAssertEqualObjects(app.bundleIdentifier, kMPApplicationBundleIdentifier);
    XCTAssertTrue([NSApp.mainMenu.itemArray.firstObject.submenu.itemArray.firstObject.title
        containsString:kMPApplicationName]);
    NSString *support = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,
        NSUserDomainMask, YES).firstObject;
    XCTAssertEqualObjects(MPDataDirectory(nil),
                          [support stringByAppendingPathComponent:@"MacDown"]);
    XCTAssertTrue([NSFileManager.defaultManager fileExistsAtPath:MPThemePathForName(@"Writer")]);
    XCTAssertTrue([NSFileManager.defaultManager fileExistsAtPath:MPStylePathForName(@"GitHub2")]);
    NSBundle *quickLook = [NSBundle bundleWithURL:[app.builtInPlugInsURL
        URLByAppendingPathComponent:@"MacDownQuickLook.appex"]];
    XCTAssertEqualObjects(quickLook.infoDictionary[@"CFBundleDisplayName"], kMPApplicationName);
    XCTAssertEqualObjects(quickLook.bundleIdentifier,
                          [app.bundleIdentifier stringByAppendingString:@".quicklook"]);
    for (NSString *key in @[@"CFBundleVersion", @"MPDisplayVersion"])
        XCTAssertEqualObjects(quickLook.infoDictionary[key], app.infoDictionary[key]);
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

- (void)testSparkleRecognizesTheTransitionToIntegerBuilds
{
    NSString *build = NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"];
    XCTAssertEqualObjects(build, [NSString stringWithUTF8String:kMPApplicationBundleVersion]);
    XCTAssertEqualObjects(build, (@(build.integerValue).stringValue));
    SUStandardVersionComparator *comparator = SUStandardVersionComparator.defaultComparator;
    XCTAssertEqual([comparator compareVersion:@"1111.11" toVersion:build], NSOrderedAscending);
    XCTAssertEqual([comparator compareVersion:build toVersion:@"1111.11"], NSOrderedDescending);
    XCTAssertEqual([comparator compareVersion:build toVersion:build], NSOrderedSame);
    NSString *next = [NSString stringWithFormat:@"%ld", (long)build.integerValue + 1];
    XCTAssertEqual([comparator compareVersion:build toVersion:next], NSOrderedAscending);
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
    XCTAssertEqual(controller, [(id)NSApp.delegate valueForKey:@"updaterController"]);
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
