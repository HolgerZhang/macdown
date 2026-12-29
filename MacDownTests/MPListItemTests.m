#import <XCTest/XCTest.h>
#import "NSTextView+Autocomplete.h"

@interface MPListItemTests : XCTestCase
@end

@implementation MPListItemTests

- (void)checkLine:(NSString *)line result:(NSString *)expected increment:(BOOL)increment
{
    NSTextView *view = [NSTextView new];
    NSRange cursor = [line rangeOfString:@"|"];
    view.string = [line stringByReplacingOccurrencesOfString:@"|" withString:@""];
    view.selectedRange = NSMakeRange(cursor.location, 0);
    XCTAssertEqual([view completeNextListItem:increment], expected != nil, @"%@", line);
    NSString *result = expected ?: line;
    XCTAssertEqualObjects(view.string, [result stringByReplacingOccurrencesOfString:@"|" withString:@""],
                          @"%@", line);
    XCTAssertEqual(view.selectedRange.location, [result rangeOfString:@"|"].location, @"%@", line);
    XCTAssertEqual(view.selectedRange.length, 0u);
}

- (void)testCheckboxesAlwaysContinueUnchecked
{
    [self checkLine:@"- [ ] 待办|" result:@"- [ ] 待办\n- [ ] |" increment:YES];
    [self checkLine:@"+ [x] done|" result:@"+ [x] done\n+ [ ] |" increment:YES];
    [self checkLine:@"  * [X] 已完成|" result:@"  * [X] 已完成\n  * [ ] |" increment:YES];
    [self checkLine:@"\t- [x] one|" result:@"\t- [x] one\n\t- [ ] |" increment:YES];
    [self checkLine:@"9. [X] done|" result:@"9. [X] done\n10. [ ] |" increment:YES];
    [self checkLine:@"7. [ ] todo|" result:@"7. [ ] todo\n7. [ ] |" increment:NO];
}

- (void)testReturnOnEmptyItemExitsList
{
    [self checkLine:@"- [x] first\n- [ ] |" result:@"- [x] first\n\n|" increment:YES];
    [self checkLine:@"  - [ ]|" result:@"\n  |" increment:YES];
    [self checkLine:@"  2. [x]   |" result:@"\n  |" increment:YES];
    [self checkLine:@"- |" result:@"\n|" increment:YES];
}

- (void)testOrdinaryListsAndSplitLines
{
    [self checkLine:@"- normal|" result:@"- normal\n- |" increment:YES];
    [self checkLine:@"2. normal|" result:@"2. normal\n3. |" increment:YES];
    [self checkLine:@"- [x](url)|" result:@"- [x](url)\n- |" increment:YES];
    [self checkLine:@"- [x]foo|" result:@"- [x]foo\n- |" increment:YES];
    [self checkLine:@"- [ ] first|second" result:@"- [ ] first\n- [ ] |second" increment:YES];
    [self checkLine:@"- [x] one|- [ ] next" result:@"- [x] one\n|- [ ] next" increment:YES];
    [self checkLine:@"- [ ] one|- [x] next" result:@"- [ ] one\n|- [x] next" increment:YES];
    [self checkLine:@"  - abc|- def" result:@"  - abc\n  |- def" increment:YES];
}

- (void)testUnrelatedTextAndSelectionsAreUntouched
{
    [self checkLine:@"[x] text|" result:nil increment:YES];
    [self checkLine:@"  [ ] text|" result:nil increment:YES];
    [self checkLine:@"|plain" result:nil increment:YES];
    [self checkLine:@"|" result:nil increment:YES];
    [self checkLine:@"-not a list|" result:nil increment:YES];
    NSTextView *view = [NSTextView new];
    view.string = @"- [x] abc";
    view.selectedRange = NSMakeRange(6, 2);
    XCTAssertFalse([view completeNextListItem:YES]);
    XCTAssertEqualObjects(view.string, @"- [x] abc");
    XCTAssertTrue(NSEqualRanges(view.selectedRange, NSMakeRange(6, 2)));
}

@end
