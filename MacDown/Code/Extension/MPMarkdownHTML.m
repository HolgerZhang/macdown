#import "MPMarkdownHTML.h"


typedef struct MPOutline {
    void (*htmlHeader)(hoedown_buffer *, const hoedown_buffer *, int,
                       const hoedown_renderer_data *);
    hoedown_renderer *toc;
    hoedown_buffer *items;
    __unsafe_unretained NSMutableDictionary<NSString *, NSNumber *> *anchors;
    int levels[MPHeadingLevels];
    int depth;
} MPOutline;

// Keep the original toc_N links. Extra anchors use only letters, marks, digits,
// underscores and dashes, including when the heading contains inline HTML.
static NSString *MPHeadingAnchor(const hoedown_buffer *content, NSMutableDictionary *seen)
{
    if (!content || !content->size) return nil;
    NSString *title = [[NSString alloc] initWithBytes:content->data length:content->size
                                            encoding:NSUTF8StringEncoding];
    if (!title) return nil;
    static NSRegularExpression *markup, *punctuation, *reserved;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        markup = [NSRegularExpression regularExpressionWithPattern:
            @"<sup id=\"fnref[0-9-]+\">.*?</sup>|<[^>]*>|&[#a-zA-Z0-9]+;" options:0 error:NULL];
        punctuation = [NSRegularExpression regularExpressionWithPattern:
            @"[^\\p{L}\\p{M}\\p{N}_ -]" options:0 error:NULL];
        reserved = [NSRegularExpression regularExpressionWithPattern:
            @"^(?:toc_[0-9]+|fn(?:ref)?[0-9]+(?:-[0-9]+)?)$" options:0 error:NULL];
    });
    NSString *plain = [markup stringByReplacingMatchesInString:title options:0
        range:NSMakeRange(0,title.length) withTemplate:@""];
    plain = [plain.lowercaseString.precomposedStringWithCanonicalMapping
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *base = [[punctuation stringByReplacingMatchesInString:plain options:0
        range:NSMakeRange(0,plain.length) withTemplate:@""] stringByReplacingOccurrencesOfString:@" " withString:@"-"];
    if (!base.length) return nil;
    // A numeric suffix on "fn1" would itself be another reserved reference.
    if ([reserved firstMatchInString:base options:0 range:NSMakeRange(0,base.length)])
        base = [base stringByAppendingString:@"-heading"];
    NSUInteger suffix = [seen[base] unsignedIntegerValue];
    NSString *key = base;
    while (seen[key])
        key = [base stringByAppendingFormat:@"-%lu",(unsigned long)++suffix];
    seen[base] = @(suffix);
    seen[key] = @0;
    return key;
}

// 正文和目录共用标题回调，引用块和列表里的标题也按同一顺序编号。
static void MPOutlineHeader(hoedown_buffer *output, const hoedown_buffer *content,
                            int level, const hoedown_renderer_data *data)
{
    hoedown_html_renderer_state *state = data->opaque;
    hoedown_html_renderer_state_extra *extra = state->opaque;
    MPOutline *outline = extra->outline;
    NSString *slug = outline->anchors ? MPHeadingAnchor(content, outline->anchors) : nil;
    if (slug)
    {
        hoedown_buffer *label = hoedown_buffer_new(64);
        hoedown_buffer_printf(label, "<span id=\"%s\"></span>", slug.UTF8String);
        hoedown_buffer_put(label, content->data, content->size);
        outline->htmlHeader(output, label, level, data);
        hoedown_buffer_free(label);
    }
    else
        outline->htmlHeader(output, content, level, data);
    if (!outline->toc) return;

    // 跳级时按实际父标题嵌套，避免生成空列表项。
    while (outline->depth && outline->levels[outline->depth - 1] >= level)
        outline->depth--;
    outline->levels[outline->depth++] = level;

    hoedown_renderer_data tocData = { outline->toc->opaque };
    // 保留标题内的格式和链接文字，避免目录锚点嵌套和脚注 ID 重复。
    if (content && memchr(content->data, '<', content->size))
    {
        static NSRegularExpression *links;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            links = [NSRegularExpression regularExpressionWithPattern:
                @"<sup id=\"fnref[0-9]+(?:-[0-9]+)?\">.*?</sup>|</?a\\b[^>]*>"
                options:NSRegularExpressionCaseInsensitive error:NULL];
        });
        NSString *title = [[NSString alloc] initWithBytes:content->data length:content->size
                                                  encoding:NSUTF8StringEncoding];
        if (title)
        {
            title = [links stringByReplacingMatchesInString:title options:0
                range:NSMakeRange(0, title.length) withTemplate:@""];
            NSData *utf8 = [title dataUsingEncoding:NSUTF8StringEncoding];
            hoedown_buffer label = { .data = (uint8_t *)utf8.bytes, .size = utf8.length };
            outline->toc->header(outline->items, &label, outline->depth, &tocData);
            return;
        }
    }
    outline->toc->header(outline->items, content, outline->depth, &tocData);
}

static NSString *MPInsertTableOfContents(NSString *body, MPOutline *outline)
{
    // 只替换独占一段的标记，保留行内文字和代码。
    NSRegularExpression *marker = [NSRegularExpression
        regularExpressionWithPattern:@"<p>\\s*\\[toc\\]\\s*</p>"
                             options:NSRegularExpressionCaseInsensitive error:NULL];
    NSRange range = NSMakeRange(0, body.length);
    NSUInteger count = [marker numberOfMatchesInString:body options:0 range:range];
    if (!count)
        return body;

    hoedown_renderer_data tocData = { outline->toc->opaque };
    outline->toc->doc_footer(outline->items, 0, &tocData);
    NSString *toc = @"";
    if (outline->items->size)
    {
        NSString *items = [[NSString alloc] initWithBytes:outline->items->data
                                                   length:outline->items->size
                                                 encoding:NSUTF8StringEncoding];
        // 沿用 MacDown 样式表的 ul.toc 选择器。
        if ([items hasPrefix:@"<ul>"])
            toc = [@"<ul class=\"toc\">" stringByAppendingString:[items substringFromIndex:4]];
    }
    // 沿用快速查看对重复目录的保护，防止大纲和标记数量相乘后耗尽内存。
    if (count > 1 && toc.length > (16 * 1024 * 1024) / count)
        return body;
    return [marker stringByReplacingMatchesInString:body options:0 range:range
        withTemplate:[NSRegularExpression escapedTemplateForString:toc]];
}


NSString *MPHTMLFromMarkdown(NSData *input, hoedown_renderer *renderer,
                             hoedown_extensions extensions, size_t maxNesting,
                             BOOL smartypants, BOOL renderTOC,
                             hoedown_html_renderer_state_extra extra)
{
    hoedown_html_renderer_state *state = renderer->opaque;
    state->opaque = &extra;
    MPOutline outline = {0};
    __attribute__((objc_precise_lifetime)) NSMutableDictionary *anchors =
        extra.heading_anchors ? [NSMutableDictionary dictionary] : nil;
    if (renderTOC || anchors)
    {
        outline.anchors = anchors;
        outline.htmlHeader = renderer->header;
        extra.outline = &outline;
        renderer->header = MPOutlineHeader;
    }
    if (renderTOC)
    {
        outline.toc = hoedown_html_toc_renderer_new(MPHeadingLevels);
        outline.items = hoedown_buffer_new(1024);
    }
    renderer->listitem = hoedown_patch_render_listitem;

    hoedown_document *document = hoedown_document_new(renderer, extensions, maxNesting);
    hoedown_buffer *output = hoedown_buffer_new(1024);
    hoedown_document_render(document, output, input.bytes, input.length);
    hoedown_document_free(document);
    if (smartypants)
    {
        hoedown_buffer *original = output;
        output = hoedown_buffer_new(1024);
        hoedown_html_smartypants(output, original->data, original->size);
        hoedown_buffer_free(original);
    }
    NSString *body = [[NSString alloc] initWithBytes:output->data length:output->size
                                            encoding:NSUTF8StringEncoding];
    hoedown_buffer_free(output);
    state->opaque = NULL;
    if (outline.htmlHeader) renderer->header = outline.htmlHeader;
    if (renderTOC)
    {
        if (body)
            body = MPInsertTableOfContents(body, &outline);
        hoedown_buffer_free(outline.items);
        hoedown_html_renderer_free(outline.toc);
    }
    return body;
}
