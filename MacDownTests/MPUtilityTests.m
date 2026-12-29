//
//  MPUtilityTests.m
//  MacDown
//
//  Created by Tzu-ping Chung  on 23/8.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import <XCTest/XCTest.h>
#import "MPUtilities.h"

@interface MPUtilityTests : XCTestCase
@end


@implementation MPUtilityTests

- (void)testBundledDataMaps
{
    NSDictionary *images = MPGetDataMap(@"data");
    XCTAssertGreaterThan(images.count, 0u);
    NSDictionary *treats = MPGetDataMap(@"treats");
    XCTAssertTrue([treats[@"name"] isKindOfClass:NSString.class]);
    XCTAssertGreaterThan([treats[@"name"] length], 0u);
    NSDictionary *entries = treats[@"data"];
    XCTAssertGreaterThan(entries.count, 0u);
    for (NSDictionary *contents in @[images ?: @{}, entries ?: @{}])
    {
        for (NSString *key in contents)
        {
            XCTAssertTrue([key isKindOfClass:NSString.class]);
            XCTAssertTrue([contents[key] isKindOfClass:NSData.class]);
            XCTAssertGreaterThan([contents[key] length], 0u);
        }
    }
}

- (void)testMissingDataMap
{
    XCTAssertNil(MPGetDataMap(nil));
    XCTAssertNil(MPGetDataMap(@""));
    XCTAssertNil(MPGetDataMap(@"missing-resource"));
}

@end
