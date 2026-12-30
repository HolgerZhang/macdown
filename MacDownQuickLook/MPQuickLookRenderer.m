#import "MPQuickLookRenderer.h"
#import <hoedown/escape.h>
#import "MPMarkdownHTML.h"


// An extension can outlive its original .app during an update.
static NSString *MPPreviewTemplate(void)
{
    static const unsigned char bytes[] = {
#include "MPQuickLookTemplate.inc"
    };
    static NSString *page;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        page = [[NSString alloc] initWithBytes:bytes length:sizeof(bytes)
                                      encoding:NSUTF8StringEncoding];
    });
    return page;
}


// Keep Quick Look self-contained. Link labels are already rendered HTML,
// whereas image descriptions arrive as unescaped Markdown text.
static int MPPreviewLink(hoedown_buffer *output, const hoedown_buffer *content,
                         const hoedown_buffer *link, const hoedown_buffer *title,
                         const hoedown_renderer_data *data)
{
    HOEDOWN_BUFPUTSL(output, "<span class=\"link\">");
    if (content)
        hoedown_buffer_put(output, content->data, content->size);
    HOEDOWN_BUFPUTSL(output, "</span>");
    return 1;
}

static int MPPreviewImage(hoedown_buffer *output, const hoedown_buffer *link,
                          const hoedown_buffer *title, const hoedown_buffer *alt,
                          const hoedown_renderer_data *data)
{
    if (alt && alt->size)
    {
        HOEDOWN_BUFPUTSL(output, "<span class=\"image\">");
        hoedown_escape_html(output, alt->data, alt->size, 0);
        HOEDOWN_BUFPUTSL(output, "</span>");
    }
    return 1;
}


@implementation MPQuickLookRenderer

+ (NSData *)previewForFileAtURL:(NSURL *)url error:(NSError **)error
{
    // Bound both file I/O and parser recursion for previews triggered by Finder.
    const NSUInteger limit = 4 * 1024 * 1024;
    NSNumber *regularFile = nil;
    if (url.isFileURL && ![url getResourceValue:&regularFile forKey:NSURLIsRegularFileKey
                                          error:error])
        return nil;
    if (!regularFile.boolValue)
    {
        if (error)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                         code:url.isFileURL ? NSFileReadUnknownError
                                                            : NSFileReadUnsupportedSchemeError
                                     userInfo:nil];
        return nil;
    }
    NSFileHandle *file = [NSFileHandle fileHandleForReadingFromURL:url error:error];
    NSData *input = [file readDataUpToLength:limit + 1 error:error];
    [file closeAndReturnError:NULL];
    if (!input)
        return nil;
    if (input.length > limit)
    {
        if (error)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                         code:NSFileReadTooLargeError userInfo:nil];
        return nil;
    }

    NSString *source = [[NSString alloc] initWithData:input encoding:NSUTF8StringEncoding];
    if (!source)
    {
        if (error)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                         code:NSFileReadInapplicableStringEncodingError
                                     userInfo:nil];
        return nil;
    }
    NSRange token = [source rangeOfString:@"[toc]" options:NSCaseInsensitiveSearch];
    BOOL hasTOC = token.location != NSNotFound;
    hoedown_renderer *renderer = hoedown_html_renderer_new(
        HOEDOWN_HTML_ESCAPE | HOEDOWN_HTML_USE_TASK_LIST, hasTOC ? MPHeadingLevels : 0);
    renderer->link = MPPreviewLink;
    renderer->image = MPPreviewImage;
    renderer->autolink = NULL;
    hoedown_extensions extensions = HOEDOWN_EXT_TABLES | HOEDOWN_EXT_FENCED_CODE |
        HOEDOWN_EXT_FOOTNOTES | HOEDOWN_EXT_STRIKETHROUGH;
    NSString *body = MPHTMLFromMarkdown(input, renderer, extensions, 32, NO, hasTOC,
        (hoedown_html_renderer_state_extra){0});
    hoedown_html_renderer_free(renderer);
    NSString *page = MPPreviewTemplate();
    if (!body || !page)
    {
        if (error)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain
                                         code:NSFileReadCorruptFileError userInfo:nil];
        return nil;
    }
    page = [page stringByReplacingOccurrencesOfString:@"{{body}}" withString:body];
    return [page dataUsingEncoding:NSUTF8StringEncoding];
}

@end
