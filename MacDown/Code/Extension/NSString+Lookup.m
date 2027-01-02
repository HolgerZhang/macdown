//
//  NSString+Lookup.m
//  MacDown
//
//  Created by Tzu-ping Chung  on 11/06/2014.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import "NSString+Lookup.h"
#import "YAMLSerialization.h"
#import "MPUtilities.h"


#if MP_RUST_INDEX
#import "../Rust/line_index.h"
static void MPEmitReference(void *context, size_t location, uint8_t level)
{
    MPReferenceHandler emit = (__bridge MPReferenceHandler)context;
    emit(location, level);
}
#else
static void MPFoundationReferences(NSString *markdown, BOOL fenced, MPReferenceHandler emit)
{
    static NSRegularExpression *pattern;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 围栏、下划线式标题、井号式标题和独占一行的图片。
        pattern = [NSRegularExpression regularExpressionWithPattern:
            @"^(?:( {0,3}(?:`{3,}|~{3,}))(.*)|((?:=+|-+)[ \\t]*)$|"
            @"(#{1,6})[ \\t]*[^# \\t\\r\\n]|!\\[[^\\]\\r\\n]*\\]\\(.+\\)[ \\t]*$)"
            options:NSRegularExpressionAnchorsMatchLines error:NULL];
    });
    // A rule after a closing fence or a heading cannot turn that marker into a Setext title.
    __block NSUInteger lastBlock = NSNotFound;
    __block NSString *fence = nil;
    [pattern enumerateMatchesInString:markdown options:0 range:NSMakeRange(0, markdown.length)
        usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
            NSRange marker = [match rangeAtIndex:1];
            if (marker.length)
            {
                if (!fenced)
                    return;
                lastBlock = match.range.location;
                NSString *prefix = [markdown substringWithRange:marker];
                NSString *tail = [markdown substringWithRange:[match rangeAtIndex:2]];
                if (fence)
                {
                    if ([prefix isEqualToString:fence] &&
                        ![tail stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].length)
                        fence = nil;
                }
                else if (![tail containsString:[prefix substringFromIndex:prefix.length - 3]])
                    fence = prefix;
                return;
            }
            if (fence)
                return;
            NSUInteger start = match.range.location;
            NSUInteger level = [match rangeAtIndex:4].length;
            NSUInteger previousBlock = lastBlock;
            if (level || [match rangeAtIndex:3].length)
                lastBlock = start;
            if ([match rangeAtIndex:3].length)
            {
                level = [markdown characterAtIndex:start] == '=' ? 1 : 2;
                // 标题在分隔线的上一行。单独的水平线没有对应的标题。
                if (!start)
                    return;
                NSUInteger end;
                [markdown getLineStart:&start end:NULL contentsEnd:&end
                              forRange:NSMakeRange(start - 1, 1)];
                if (end <= start || start == previousBlock)
                    return;
                NSString *title = [markdown substringWithRange:NSMakeRange(start, end - start)];
                if (![title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].length)
                    return;
            }
            emit(start, level);
        }];
}
#endif


@implementation NSString (Lookup)

- (NSInteger)locationOfFirstNewlineBefore:(NSUInteger)location
{
    if (location > self.length)
        location = self.length;
    NSUInteger start;
    [self getLineStart:&start end:NULL contentsEnd:NULL
              forRange:NSMakeRange(location, 0)];
    return start - 1;
}

- (NSUInteger)locationOfFirstNewlineAfter:(NSUInteger)location
{
    location++;
    if (location > self.length)
        location = self.length;
    NSUInteger end;
    [self getLineStart:NULL end:NULL contentsEnd:&end
              forRange:NSMakeRange(location, 0)];
    return end;
}

- (NSUInteger)locationOfFirstNonWhitespaceCharacterInLineBefore:(NSUInteger)loc
{
    NSInteger p = [self locationOfFirstNewlineBefore:loc] + 1;
    NSUInteger length = self.length;
    if (loc > length)
        loc = length;
    while (p < loc && MPCharacterIsWhitespace([self characterAtIndex:p]))
        p++;
    return p;
}

- (NSArray *)matchesForPattern:(NSString *)p
{
    NSRegularExpression *e =
        [[NSRegularExpression alloc] initWithPattern:p options:0 error:NULL];
    return [e matchesInString:self options:0 range:NSMakeRange(0, self.length)];
}

- (id)frontMatter:(NSUInteger *)contentOffset
{
    static NSString *pattern =
        @"^-{3}[\r\n]+(.*?[\r\n]+)((?:-{3})|(?:\\.{3}))";
    NSRegularExpressionOptions op = NSRegularExpressionDotMatchesLineSeparators;
    NSRegularExpression *regex =
        [NSRegularExpression regularExpressionWithPattern:pattern
                                                  options:op error:NULL];
    NSTextCheckingResult *result =
        [regex firstMatchInString:self options:0
                            range:NSMakeRange(0, self.length)];
    if (!result)    // No front matter match. Do nothing.
    {
        if (contentOffset)
            *contentOffset = 0;
        return nil;
    }

    NSString *frontMatter = [self substringWithRange:[result rangeAtIndex:1]];
    NSArray *objects =
        [YAMLSerialization objectsWithYAMLString:frontMatter
                                         options:kYAMLReadOptionStringScalars
                                           error:NULL];
    if (!objects.count)
    {
        if (contentOffset)
            *contentOffset = 0;
        return nil;
    }
    if (contentOffset)
        *contentOffset = [result rangeAtIndex:0].length;
    return objects[0];
}

- (void)enumerateMarkdownReferencesWithUTF8:(NSData *)utf8
                                    fenced:(BOOL)fenced
                                usingBlock:(MPReferenceHandler)emit
{
#if MP_RUST_INDEX
    if (!utf8)
        utf8 = [self dataUsingEncoding:NSUTF8StringEncoding];
    mp_markdown_references(utf8.bytes, utf8.length, fenced, (__bridge void *)emit, MPEmitReference);
#else
    MPFoundationReferences(self, fenced, emit);
#endif
}

- (NSString *)titleString
{
    return [self titleStringWithFencedCode:YES];
}

- (NSString *)titleStringWithFencedCode:(BOOL)fenced
{
    // Keep the first highest-ranked heading. For a suggested file name,
    // require whitespace after ATX markers so a hashtag is not a title.
    __block NSUInteger rank = 7;
    __block NSString *title = nil;
    [self enumerateMarkdownReferencesWithUTF8:nil fenced:fenced usingBlock:^(NSUInteger start, NSUInteger level) {
        if (!level || level >= rank)
            return;
        NSUInteger end;
        [self getLineStart:NULL end:NULL contentsEnd:&end forRange:NSMakeRange(start, 0)];
        NSCharacterSet *spaces = NSCharacterSet.whitespaceCharacterSet;
        if ([self characterAtIndex:start] == '#')
        {
            start += level;
            if (start >= end || ![spaces characterIsMember:[self characterAtIndex:start]])
                return;
        }
        NSString *line = [self substringWithRange:NSMakeRange(start, end - start)];
        title = [line stringByTrimmingCharactersInSet:spaces];
        rank = level;
    }];
    return title;
}

- (BOOL)hasExtension:(NSString *)extension
{
    return [self.pathExtension isEqualToString:extension];
}

@end
