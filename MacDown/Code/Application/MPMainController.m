//
//  MPMainController.m
//  MacDown
//
//  Created by Tzu-ping Chung  on 7/06/2014.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import "MPMainController.h"
#import <unistd.h>
#import "MacDownPlus-Swift.h"
#import <Sparkle/Sparkle.h>
#import "MPGlobals.h"
#import "MPUtilities.h"
#import "NSDocumentController+Document.h"
#import "MPPreferences.h"
#import "MPTerminalPreferencesViewController.h"
#import "MPDocument.h"


static NSString * const kMPTreatLastSeenStampKey = @"treatLastSeenStamp";


NS_INLINE void MPOpenBundledFile(NSString *resource, NSString *extension)
{
    NSURL *source = [[NSBundle mainBundle] URLForResource:resource
                                            withExtension:extension];
    if (!source)
        return;
    NSURL *target = [MPExampleDirectory() URLByAppendingPathComponent:source.lastPathComponent];
    if (!target)
        return;
    NSFileManager *files = NSFileManager.defaultManager;
    if (![target checkResourceIsReachableAndReturnError:NULL] &&
        ![files copyItemAtURL:source toURL:target error:NULL])
        return;
    NSDocumentController *c = [NSDocumentController sharedDocumentController];
    [c openDocumentWithContentsOfURL:target display:YES completionHandler:
     ^(NSDocument *document, BOOL wasOpen, NSError *error) {
         if (error || ![document isKindOfClass:MPDocument.class])
             return;
         if (!wasOpen)
         {
             NSRect frame = [NSScreen mainScreen].visibleFrame;
             for (NSWindowController *wc in document.windowControllers)
                 [wc.window setFrame:frame display:YES];
         }
         // Apply after the document's queued initial layout, including editor-only mode.
         [NSOperationQueue.mainQueue addOperationWithBlock:^{
             [(MPDocument *)document showPreviewOnly];
         }];
     }];
}

NS_INLINE void treat(void)
{
    NSDictionary *info = MPGetDataMap(@"treats");
    NSString *name = info[@"name"];
    if (![name isKindOfClass:NSString.class] || !name.length)
        return;
    if (![NSUserName().lowercaseString hasPrefix:name]
            && ![NSFullUserName().lowercaseString hasPrefix:name])
        return;

    NSDictionary *data = info[@"data"];
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSCalendarUnit unit =
        NSCalendarUnitDay | NSCalendarUnitMonth | NSCalendarUnitYear;
    NSDateComponents *comps = [calendar components:unit fromDate:[NSDate date]];

    NSString *key =
        [NSString stringWithFormat:@"%02ld%02ld", comps.month, comps.day];
    if (![data isKindOfClass:NSDictionary.class] || ![data[key] isKindOfClass:NSData.class])
        return;

    NSString *stamp = [NSString stringWithFormat:@"%ld%02ld%02ld",
                       comps.year, comps.month, comps.day];

    // User has seen this treat today.
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([[defaults objectForKey:kMPTreatLastSeenStampKey] isEqual:stamp])
        return;

    NSURL *url = [MPExampleDirectory() URLByAppendingPathComponent:key];
    if (!url || ![data[key] writeToURL:url options:NSDataWritingWithoutOverwriting error:NULL])
        return;
    [defaults setObject:stamp forKey:kMPTreatLastSeenStampKey];

    // Make sure this is opened last and immediately visible.
    NSDocumentController *c = [NSDocumentController sharedDocumentController];
    [[NSOperationQueue mainQueue] addOperationWithBlock:^{
        [c openDocumentWithContentsOfURL:url display:YES
                       completionHandler:MPDocumentOpenCompletionEmpty];
    }];
}


@interface MPMainController () <SPUUpdaterDelegate>
@property (strong) IBOutlet SPUStandardUpdaterController *updaterController;
@property (readonly) NSWindowController *preferencesWindowController;
@end


@implementation MPMainController

@synthesize preferencesWindowController = _preferencesWindowController;

- (void)applicationDidFinishLaunching:(NSNotification *)notification
{
    [[NSAppleEventManager sharedAppleEventManager]
        setEventHandler:self
            andSelector:@selector(openUrlSchemeAppleEvent:withReplyEvent:)
          forEventClass:kInternetEventClass andEventID:kAEGetURL];
    // 后台启动或锁屏时可能一直收不到 applicationDidBecomeActive:。
    [self openPendingCommand];
}

// Open a file from a browser with url of the form :
// "x-macdown://open?url=file:///path/to/a/file&line=123&column=45"
- (void)openUrlSchemeAppleEvent:(NSAppleEventDescriptor *)event
                 withReplyEvent:(NSAppleEventDescriptor *)reply
{
    NSString *urlString = [[event paramDescriptorForKeyword:keyDirectObject] stringValue];
    if (!urlString) {
        return;
    }
    NSURL *url = [[NSURL alloc] initWithString:urlString];
    if (!url) {
        return;
    }
    NSURLComponents *urlComponents = [NSURLComponents componentsWithURL:url
                                                resolvingAgainstBaseURL:NO];
    if (!urlComponents) {
        return;
    }
    NSString *host = urlComponents.host;
    if (!host || ![host isEqualToString:@"open"]) {
        return;
    }
    NSArray *queryItems = urlComponents.queryItems;
    if (!queryItems) {
        return;
    }
    NSString *fileParam = [self valueForKey:@"url" fromQueryItems:queryItems];
    if (!fileParam) {
        return;
    }
    // FIXME: Could not figure out how to place the insertion point at a given
    // line and column.
    /* Unused */ NSString *lineParam = [self valueForKey:@"line"
                                          fromQueryItems:queryItems];
    /* Unused */ NSString *columnParam = [self valueForKey:@"column"
                                            fromQueryItems:queryItems];
    NSLog(@"%@:%@:%@", fileParam, lineParam, columnParam);

    NSURL *target = [NSURL URLWithString:fileParam];
    if (!target) {
        return;
    }
    NSDocumentController *c = [NSDocumentController sharedDocumentController];
    [c openDocumentWithContentsOfURL:target display:YES completionHandler:
     ^(NSDocument *document, BOOL wasOpen, NSError *error) {
         if (!document || wasOpen || error)
             return;
         NSRect frame = [NSScreen mainScreen].visibleFrame;
         for (NSWindowController *wc in document.windowControllers)
             [wc.window setFrame:frame display:YES];
     }];

}

- (NSString *)valueForKey:(NSString *)key fromQueryItems:(NSArray *)queryItems
{
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"name=%@", key];
    NSURLQueryItem *queryItem = [[queryItems filteredArrayUsingPredicate:predicate] firstObject];
    return queryItem.value;
}

- (MPPreferences *)preferences
{
    return [MPPreferences sharedInstance];
}

- (NSWindowController *)preferencesWindowController
{
    if (!_preferencesWindowController)
    {
        _preferencesWindowController = [MPSettings window:self.preferences
            terminal:[MPTerminalPreferencesViewController new]
            directory:[NSURL fileURLWithPath:MPDataDirectory(nil) isDirectory:YES]
            updater:self.updaterController];
    }
    return _preferencesWindowController;
}

- (IBAction)showAboutPanel:(id)sender
{
    [NSApp orderFrontStandardAboutPanelWithOptions:@{
        NSAboutPanelOptionApplicationVersion: [NSBundle mainBundle].infoDictionary[@"MPDisplayVersion"],
    }];
}

- (IBAction)showPreferencesWindow:(id)sender
{
    [self.preferencesWindowController showWindow:nil];
}

- (IBAction)showHelp:(id)sender
{
    MPOpenBundledFile(@"help", @"md");
}

- (IBAction)showContributing:(id)sender
{
    MPOpenBundledFile(@"contribute", @"md");
}


#pragma mark - Override

- (instancetype)init
{
    self = [super init];
    if (!self)
        return self;

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(showFirstLaunchTips)
                   name:MPDidDetectFreshInstallationNotification
                 object:self.preferences];
    [MPMainController copyFiles];
    [MPThemes applyAppearance];
    return self;
}


#pragma mark - NSApplicationDelegate

- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)sender
{
    if (self.preferences.filesToOpen.count || self.preferences.pipedContentFileToOpen)
        return NO;
    return !self.preferences.supressesUntitledDocumentOnLaunch;
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)visible
{
    // 已经处于前台时再次执行命令不会触发 applicationDidBecomeActive:。
    return ![self openPendingCommand];
}

- (void)applicationDidBecomeActive:(NSNotification *)notification
{
    [self openPendingCommand];
    treat();
}


#pragma mark - SPUUpdaterDelegate

- (NSString *)feedURLStringForUpdater:(SPUUpdater *)updater
{
    if (self.preferences.updateIncludesPreReleases)
        return [NSBundle mainBundle].infoDictionary[@"SUBetaFeedURL"];
    return [NSBundle mainBundle].infoDictionary[@"SUFeedURL"];
}


- (IBAction)openMarkdownFolder:(id)sender
{
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseDirectories = YES;
    panel.canChooseFiles = NO;
    if ([panel runModal] != NSModalResponseOK) return;
    NSDocumentController *controller = NSDocumentController.sharedDocumentController;
    MPDocument *document = (MPDocument *)controller.currentDocument;
    NSError *error = nil;
    if (![document isKindOfClass:MPDocument.class])
        document = [controller openUntitledDocumentAndDisplay:YES error:&error];
    if (document) [document showNavigatorForFolder:panel.URL];
    else if (error) [NSApp presentError:error];
}

#pragma mark - Private

+ (void)copyFiles
{
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *root = MPDataDirectory(nil);
    if (![manager fileExistsAtPath:root])
    {
        [manager createDirectoryAtPath:root
           withIntermediateDirectories:YES attributes:nil error:NULL];
    }

    NSBundle *bundle = [NSBundle mainBundle];
    for (NSString *key in @[kMPStylesDirectoryName, kMPThemesDirectoryName])
    {
        NSURL *dirSource = [bundle URLForResource:key withExtension:@""];
        NSURL *dirTarget = [NSURL fileURLWithPath:MPDataDirectory(key)];

        // If the directory doesn't exist, just copy the whole thing.
        if (![manager fileExistsAtPath:dirTarget.path])
        {
            [manager copyItemAtURL:dirSource toURL:dirTarget error:NULL];
            continue;
        }

        // Check for existence of each file and copy if it's not there.
        NSArray *contents = [manager contentsOfDirectoryAtURL:dirSource
                                   includingPropertiesForKeys:nil options:0
                                                        error:NULL];
        for (NSURL *fileSource in contents)
        {
            NSString *name = fileSource.lastPathComponent;
            NSURL *fileTarget = [dirTarget URLByAppendingPathComponent:name];
            if (![manager fileExistsAtPath:fileTarget.path])
                [manager copyItemAtURL:fileSource toURL:fileTarget error:NULL];
        }
    }
}

- (BOOL)openPendingCommand
{
    if (!self.preferences.filesToOpen.count && !self.preferences.pipedContentFileToOpen)
        return NO;
    [self openPendingPipedContent];
    [self openPendingFiles];
    return YES;
}

- (void)openPendingFiles
{
    NSDocumentController *c = [NSDocumentController sharedDocumentController];

    NSArray *paths = self.preferences.filesToOpen;
    if (!paths.count)
        return;
    self.preferences.filesToOpen = nil;
    void (^opened)(NSDocument *, BOOL, NSError *) = ^(NSDocument *doc, BOOL alreadyOpen, NSError *error) {
        if (error)
            [NSApp presentError:error];
    };
    for (NSString *path in paths)
    {
        NSURL *url = [NSURL fileURLWithPath:path];
        if ([url checkResourceIsReachableAndReturnError:NULL])
            [c openDocumentWithContentsOfURL:url display:YES completionHandler:opened];
        else
            [c createNewEmptyDocumentForURL:url display:YES completionHandler:opened];
    }
}

- (void)openPendingPipedContent
{
    NSString *path = self.preferences.pipedContentFileToOpen;
    if (!path.length)
        return;
    self.preferences.pipedContentFileToOpen = nil;

    NSURL *url = [NSURL fileURLWithPath:path];
    NSError *error = nil;
    NSString *text = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:&error];
    if (text)
    {
        MPDocument *doc = [NSDocumentController.sharedDocumentController
            openUntitledDocumentAndDisplay:YES error:&error];
        doc.markdown = text;
    }
    if (error)
        [NSApp presentError:error];

    // 仅清理本命令生成的临时文件。旧版偏好设置中的其他路径不参与清理。
    NSUUID *identifier = [[NSUUID alloc] initWithUUIDString:url.lastPathComponent.stringByDeletingPathExtension];
    if (identifier && [MPPipedTextURL(identifier).path isEqualToString:path])
        unlink(url.fileSystemRepresentation);
}


#pragma mark - Notification handler

- (void)showFirstLaunchTips
{
    [self showHelp:nil];
    [self showContributing:nil];
}


@end
