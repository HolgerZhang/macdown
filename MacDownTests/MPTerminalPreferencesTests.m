#import <XCTest/XCTest.h>
#import "MPTerminalPreferencesViewController.h"


@interface MPTerminalPreferencesViewController (Testing)
@property (readonly) NSTextField *locationTextField;
@property (readonly) NSTextField *supportTextField;
@property (readonly) NSButton *installUninstallButton;
@property (readonly) NSURL *shellUtilityURL;
- (NSArray<NSURL *> *)shellUtilityLocations;
- (NSURL *)bundledShellUtility;
- (void)lookForShellUtility;
- (void)installShellUtility;
- (void)uninstallShellUtility;
@end

// 仅替换候选路径。面板、文件系统和应用包里的命令均使用实际构建产物。
@interface MPTemporaryTerminalPanel : MPTerminalPreferencesViewController
@property (copy) NSArray<NSURL *> *locations;
@end

@implementation MPTemporaryTerminalPanel
- (NSArray<NSURL *> *)shellUtilityLocations { return self.locations; }
@end


@interface MPTerminalPreferencesTests : XCTestCase
@property (strong) MPTemporaryTerminalPanel *panel;
@property (strong) NSURL *folder;
@property (strong) NSURL *first;
@property (strong) NSURL *second;
@end

@implementation MPTerminalPreferencesTests

- (void)setUp
{
    [super setUp];
    self.folder = [NSFileManager.defaultManager.temporaryDirectory
        URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    XCTAssertTrue([NSFileManager.defaultManager createDirectoryAtURL:self.folder
        withIntermediateDirectories:NO attributes:nil error:NULL]);
    self.first = [self.folder URLByAppendingPathComponent:@"macdown"];
    self.second = [self.folder URLByAppendingPathComponent:@"other"];
    self.panel = [[MPTemporaryTerminalPanel alloc]
        initWithNibName:@"MPTerminalPreferencesViewController" bundle:NSBundle.mainBundle];
    self.panel.locations = @[self.first, self.second];
    XCTAssertNotNil(self.panel.view);
}

- (void)tearDown
{
    [NSFileManager.defaultManager removeItemAtURL:self.folder error:NULL];
    [super tearDown];
}

- (void)testInstallAndUninstallOnlyOurLink
{
    NSFileManager *fm = NSFileManager.defaultManager;
    XCTAssertTrue([fm isExecutableFileAtPath:self.panel.bundledShellUtility.path]);
    [self.panel installShellUtility];
    XCTAssertEqualObjects([fm destinationOfSymbolicLinkAtPath:self.first.path error:NULL],
                          self.panel.bundledShellUtility.path);
    XCTAssertEqualObjects(self.panel.shellUtilityURL, self.first);
    XCTAssertEqualObjects(self.panel.locationTextField.stringValue, self.first.path);
    XCTAssertEqualObjects(self.panel.supportTextField.stringValue,
                          NSLocalizedString(@"Shell utility installed", nil));
    XCTAssertTrue(self.panel.installUninstallButton.enabled);
    [self.panel uninstallShellUtility];
    XCTAssertNil([fm attributesOfItemAtPath:self.first.path error:NULL]);
    XCTAssertNil(self.panel.shellUtilityURL);
    XCTAssertEqualObjects(self.panel.supportTextField.stringValue,
                          NSLocalizedString(@"Shell utility not installed", nil));
    XCTAssertTrue([fm isExecutableFileAtPath:self.panel.bundledShellUtility.path]);
}

- (void)testExistingCommandAndForeignSymlinkArePreserved
{
    NSFileManager *fm = NSFileManager.defaultManager;
    XCTAssertTrue([@"keep" writeToURL:self.first atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    XCTAssertTrue([fm createSymbolicLinkAtURL:self.second withDestinationURL:self.first error:NULL]);
    [self.panel lookForShellUtility];
    XCTAssertFalse(self.panel.installUninstallButton.enabled);
    XCTAssertEqualObjects(self.panel.locationTextField.stringValue, self.first.path);
    XCTAssertEqualObjects(self.panel.supportTextField.stringValue,
                          NSLocalizedString(@"Command path in use", nil));
    [self.panel uninstallShellUtility];
    XCTAssertEqualObjects([NSString stringWithContentsOfURL:self.first
                                                  encoding:NSUTF8StringEncoding error:NULL], @"keep");
    self.panel.locations = @[self.second];
    [self.panel lookForShellUtility];
    XCTAssertFalse(self.panel.installUninstallButton.enabled);
    [self.panel uninstallShellUtility];
    XCTAssertEqualObjects([fm destinationOfSymbolicLinkAtPath:self.second.path error:NULL], self.first.path);
}

- (void)testRecheckDestinationBeforeRemovingALink
{
    NSFileManager *fm = NSFileManager.defaultManager;
    XCTAssertTrue([fm createSymbolicLinkAtURL:self.second
                           withDestinationURL:self.panel.bundledShellUtility error:NULL]);
    [self.panel lookForShellUtility];
    XCTAssertEqualObjects(self.panel.shellUtilityURL, self.second);
    XCTAssertTrue([fm removeItemAtURL:self.second error:NULL]);
    XCTAssertTrue([fm createDirectoryAtURL:self.second withIntermediateDirectories:NO
                                attributes:nil error:NULL]);
    [self.panel uninstallShellUtility];
    BOOL directory = NO;
    XCTAssertTrue([fm fileExistsAtPath:self.second.path isDirectory:&directory]);
    XCTAssertTrue(directory);
    XCTAssertFalse(self.panel.installUninstallButton.enabled);
}

@end
