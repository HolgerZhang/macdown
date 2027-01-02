//
//  NSString+Lookup.h
//  MacDown
//
//  Created by Tzu-ping Chung  on 11/06/2014.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import <Foundation/Foundation.h>

// Headings and standalone images share scroll markers. Only headings enter the outline.
typedef void (^MPReferenceHandler)(NSUInteger location, NSUInteger level);

@interface NSString (Lookup)

- (NSInteger)locationOfFirstNewlineBefore:(NSUInteger)location;
- (NSUInteger)locationOfFirstNewlineAfter:(NSUInteger)location;
- (NSUInteger)locationOfFirstNonWhitespaceCharacterInLineBefore:(NSUInteger)loc;

- (NSArray *)matchesForPattern:(NSString *)pattern;

- (id)frontMatter:(NSUInteger *)contentOffset;
- (void)enumerateMarkdownReferencesWithUTF8:(NSData *)utf8
                                    fenced:(BOOL)fenced
                                usingBlock:(MPReferenceHandler)emit;
- (NSString *)titleStringWithFencedCode:(BOOL)fenced;
- (NSString *)titleString;

- (BOOL)hasExtension:(NSString *)extension;

@end
