//
//  main.m
//  MacDown
//
//  Created by Tzu-ping Chung  on 6/06/2014.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import "MPExport.h"

int main(int argc, const char * argv[])
{
    if (argc == 4 && !strcmp(argv[1], "--macdown-export"))
        @autoreleasepool { return MPExportCommand(argv[2], argv[3]); }
    return NSApplicationMain(argc, argv);
}
