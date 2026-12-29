#import <Foundation/Foundation.h>
#import <hoedown/html.h>
#import "hoedown_html_patch.h"

enum { MPHeadingLevels = 6 };

// 调用方提供各自的代码块、链接和图片处理器，并负责释放 renderer。
NSString *MPHTMLFromMarkdown(NSData *input, hoedown_renderer *renderer,
                             hoedown_extensions extensions, size_t maxNesting,
                             BOOL smartypants, BOOL renderTOC,
                             hoedown_html_renderer_state_extra extra);
