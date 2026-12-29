//
//  MPTerminalPreferencesViewController.m
//  MacDown
//
//  Created by Niklas Berglund on 2017-01-11.
//  Copyright © 2017 Tzu-ping Chung . All rights reserved.
//

#import "MPGlobals.h"
#import <errno.h>
#import <unistd.h>
#import "MPPreferences.h"
#import "MPTerminalPreferencesViewController.h"
#import "MPUtilities.h"


NS_INLINE NSColor *MPGetInstallationIndicatorColor(BOOL installed)
{
    static NSColor *installedColor = nil;
    static NSColor *uninstalledColor = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        installedColor = [NSColor colorWithDeviceRed:0.357 green:0.659
                                                blue:0.192 alpha:1.000];
        uninstalledColor = [NSColor colorWithDeviceRed:0.897 green:0.231
                                                  blue:0.21 alpha:1.000];
    });
    if (installed)
        return installedColor;
    else
        return uninstalledColor;
}


@interface MPTerminalPreferencesViewController ()

@property (weak) IBOutlet NSTextField *supportIndicator;
@property (weak) IBOutlet NSTextField *supportTextField;
@property (weak) IBOutlet NSTextField *infoTextField;
@property (weak) IBOutlet NSTextField *locationTextField;
@property (weak) IBOutlet NSButton *installUninstallButton;

@property (nonatomic) NSURL *shellUtilityURL;

@end

@implementation MPTerminalPreferencesViewController


#pragma mark - Accessors.

- (void)setShellUtilityURL:(NSURL *)url
{
    _shellUtilityURL = url;
    BOOL managed = url && [self ownsShellUtilityLink:url];
    self.installUninstallButton.enabled = !url || managed;
    if (url)
    {
        self.supportIndicator.textColor = MPGetInstallationIndicatorColor(managed);
        self.supportTextField.stringValue = managed
            ? NSLocalizedString(@"Shell utility installed", @"Shell utility status")
            : NSLocalizedString(@"Command path in use", @"Shell utility status");
        self.locationTextField.stringValue = url.path;
        self.locationTextField.font =
            [NSFont fontWithName:@"Menlo"
                            size:self.locationTextField.font.pointSize];
        self.installUninstallButton.title = NSLocalizedString(
            @"Uninstall", @"Uninstall shell utility button");
        self.installUninstallButton.action = @selector(uninstallShellUtility);
    }
    else
    {
        self.supportIndicator.textColor = MPGetInstallationIndicatorColor(NO);
        self.supportTextField.stringValue = NSLocalizedString(
            @"Shell utility not installed",
            @"Label stating that shell utility has not been installed");
        self.locationTextField.stringValue = NSLocalizedString(
            @"<Not installed>",
            @"Displayed when shell utility is not installed");

        NSFont *font =
            [NSFont systemFontOfSize:self.locationTextField.font.pointSize];
        self.locationTextField.font =
            [[NSFontManager sharedFontManager] convertFont:font
                                               toHaveTrait:NSFontItalicTrait];
        self.installUninstallButton.title = NSLocalizedString(
            @"Install", @"Install shell utility button");
        self.installUninstallButton.action = @selector(installShellUtility);
    }
}


- (void)viewDidLoad
{
    [super viewDidLoad];
    [self highlightMacdownInInfo];
    
    self.installUninstallButton.target = self;
    self.shellUtilityURL = nil;
}

- (void)viewWillAppear
{
    [super viewWillAppear];
    [self lookForShellUtility];
}

#pragma mark - MASPreferencesViewController

- (NSString *)viewIdentifier
{
    return @"TerminalPreferences";
}

- (NSImage *)toolbarItemImage
{
    return [NSImage imageNamed:@"PreferencesTerminal"];
}

- (NSString *)toolbarItemLabel
{
    return NSLocalizedString(@"Terminal", @"Preference pane title.");
}

#pragma mark - Private methods

- (NSURL *)bundledShellUtility
{
    return [NSBundle.mainBundle.sharedSupportURL URLByAppendingPathComponent:@"bin/macdown"];
}

- (NSArray<NSURL *> *)shellUtilityLocations
{
    // 沿用原安装位置，并识别 Apple Silicon 上的 Homebrew 目录。
    NSURL *local = [NSURL fileURLWithPath:MPCommandInstallationPath];
    NSURL *homebrew = [NSURL fileURLWithPath:@"/opt/homebrew/bin/macdown"];
    if ([NSFileManager.defaultManager isExecutableFileAtPath:@"/opt/homebrew/bin/brew"])
        return @[homebrew, local];
    return @[local, homebrew];
}

- (BOOL)ownsShellUtilityLink:(NSURL *)url
{
    NSString *destination = [NSFileManager.defaultManager
        destinationOfSymbolicLinkAtPath:url.path error:NULL];
    if (!destination.length)
        return NO;
    NSURL *target = [NSURL fileURLWithPath:destination relativeToURL:url.URLByDeletingLastPathComponent];
    return [target.URLByStandardizingPath.path isEqualToString:self.bundledShellUtility.URLByStandardizingPath.path];
}

- (void)lookForShellUtility
{
    NSURL *occupied = nil;
    for (NSURL *candidate in self.shellUtilityLocations)
    {
        if ([self ownsShellUtilityLink:candidate])
        {
            self.shellUtilityURL = candidate;
            return;
        }
        if (!occupied && [NSFileManager.defaultManager attributesOfItemAtPath:candidate.path error:NULL])
            occupied = candidate;
    }
    self.shellUtilityURL = occupied;
}

- (void)installShellUtility
{
    NSFileManager *files = NSFileManager.defaultManager;
    NSError *error = nil;
    NSURL *target = self.bundledShellUtility;
    if (![target checkResourceIsReachableAndReturnError:&error] ||
        ![files createSymbolicLinkAtURL:self.shellUtilityLocations.firstObject
                     withDestinationURL:target error:&error])
        [self presentError:error];
    [self lookForShellUtility];
}

- (void)uninstallShellUtility
{
    NSURL *url = self.shellUtilityURL;
    // 面板打开后路径可能变化。只移除仍指向当前应用的链接，不递归删除。
    if (url && [self ownsShellUtilityLink:url] && unlink(url.fileSystemRepresentation) != 0)
    {
        NSError *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno
                                         userInfo:@{NSFilePathErrorKey: url.path}];
        [self presentError:error];
    }
    [self lookForShellUtility];
}

/**
 * Highlights all occurences of "macdown" in the info-text
 */
- (void)highlightMacdownInInfo
{
    NSString *infoString = self.infoTextField.stringValue;
    NSMutableAttributedString *attributedInfoString =
        [[NSMutableAttributedString alloc] initWithString:infoString];
    
    NSRange searchRange = NSMakeRange(0, infoString.length);
    CGFloat infoFontSize = self.infoTextField.font.pointSize;
    NSFont *highlightFont = [NSFont fontWithName:@"Menlo" size:infoFontSize];
    
    while (searchRange.location < infoString.length)
    {
        searchRange.length = infoString.length - searchRange.location;
        NSRange foundRange =
            [infoString rangeOfString:@"macdown"
                              options:NSLiteralSearch range:searchRange];
        
        if (foundRange.location != NSNotFound)
        {
            [attributedInfoString addAttribute:NSFontAttributeName value:highlightFont range:foundRange];
            
            searchRange.location = foundRange.location + foundRange.length;
        }
        else // Found all occurences
        {
            break;
        }
    }

    self.infoTextField.attributedStringValue = attributedInfoString;
}

@end
