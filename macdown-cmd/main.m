//
//  main.m
//  macdown-cmd
//
//  Created by Esben Sorig on 30/06/2014.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import <unistd.h>
#import <AppKit/AppKit.h>
#import "MPGlobals.h"
#import "MPArgumentProcessor.h"


int main(int argc, const char *argv[])
{
    @autoreleasepool
    {
        BOOL exporting = argc > 1 && !strcmp(argv[1],"--export");
        MPArgumentProcessor *args = nil;
        if (!exporting)
        {
            args = [[MPArgumentProcessor alloc] init];
            if (args.printsHelp)
                [args printHelp:YES];
            else if (args.printsVersion)
                [args printVersion:YES];
        }
        NSWorkspace *workspace = NSWorkspace.sharedWorkspace;
        // 原版和维护版使用同一标识，优先启动安装此命令的应用。
        NSURL *app = NSBundle.mainBundle.executableURL.URLByResolvingSymlinksInPath;
        for (int i = 0; i < 4; i++)   // Contents/SharedSupport/bin/macdown
            app = app.URLByDeletingLastPathComponent;
        if (![[NSBundle bundleWithURL:app].bundleIdentifier isEqual:kMPApplicationBundleIdentifier])
            app = [workspace URLForApplicationWithBundleIdentifier:kMPApplicationBundleIdentifier];
        if (!app)
        {
            fprintf(stderr, "macdown: MacDown+.app not found.\n");
            return EXIT_FAILURE;
        }

        if (exporting)
        {
            if (argc != 4)
            {
                fprintf(stderr, "usage: macdown --export output.pdf|output.html input.md\n");
                return EXIT_FAILURE;
            }
            const char *path = [NSBundle bundleWithURL:app].executableURL.fileSystemRepresentation;
            if (path) execl(path, path, "--macdown-export", argv[2], argv[3], (char *)NULL);
            perror("macdown");
            return EXIT_FAILURE;
        }

        // 参数是文件名。保留 ?、#、% 等字符，统一绝对和相对写法后再去重。
        NSURL *directory = [NSURL fileURLWithPath:NSFileManager.defaultManager.currentDirectoryPath
                                      isDirectory:YES];
        NSMutableOrderedSet<NSString *> *paths = [NSMutableOrderedSet orderedSet];
        for (NSString *argument in args.arguments)
        {
            NSURL *url = [NSURL fileURLWithPath:argument relativeToURL:directory];
            [paths addObject:url.URLByStandardizingPath.path];
        }

        NSURL *pipe = nil;
        if (!isatty(STDIN_FILENO))
        {
            // 等到上游命令输出完毕。空输入不应额外打开空白文档。
            NSError *error = nil;
            NSData *data = [NSFileHandle.fileHandleWithStandardInput
                readDataToEndOfFileAndReturnError:&error];
            if (data.length)
            {
                pipe = MPPipedTextURL(NSUUID.UUID);
                [data writeToURL:pipe options:NSDataWritingWithoutOverwriting error:&error];
            }
            if (error)
            {
                fprintf(stderr, "macdown: %s\n", error.localizedDescription.UTF8String);
                return EXIT_FAILURE;
            }
        }

        NSUserDefaults *defaults = [[NSUserDefaults alloc]
            initWithSuiteName:kMPApplicationBundleIdentifier];
        if (paths.count)
            [defaults setObject:paths.array forKey:kMPFilesToOpenKey];
        if (pipe)
            [defaults setObject:pipe.path forKey:kMPPipedContentFileToOpen];
        [defaults synchronize];

        dispatch_semaphore_t launched = dispatch_semaphore_create(0);
        __block NSError *launchError = nil;
        [workspace openApplicationAtURL:app configuration:NSWorkspaceOpenConfiguration.configuration
            completionHandler:^(NSRunningApplication *application, NSError *error) {
                launchError = error;
                dispatch_semaphore_signal(launched);
            }];
        dispatch_semaphore_wait(launched, DISPATCH_TIME_FOREVER);
        if (launchError)
        {
            if (pipe && [[defaults stringForKey:kMPPipedContentFileToOpen] isEqual:pipe.path])
            {
                [defaults removeObjectForKey:kMPPipedContentFileToOpen];
                unlink(pipe.fileSystemRepresentation);
            }
            if (paths.count && [[defaults arrayForKey:kMPFilesToOpenKey] isEqual:paths.array])
                [defaults removeObjectForKey:kMPFilesToOpenKey];
            fprintf(stderr, "macdown: %s\n", launchError.localizedDescription.UTF8String);
            return EXIT_FAILURE;
        }
    }
    return EXIT_SUCCESS;
}
