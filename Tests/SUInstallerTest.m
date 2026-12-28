//
//  SUInstallerTest.m
//  Sparkle
//
//  Created by Kornel on 24/04/2015.
//  Copyright (c) 2015 Sparkle Project. All rights reserved.
//

#import <Foundation/Foundation.h>
#import <XCTest/XCTest.h>
#import "SUHost.h"
#import "SUInstaller.h"
#import "SUInstallerProtocol.h"
#import "SUPlainInstaller.h"
#import "SPUInstallationType.h"
#import <unistd.h>

@interface SUInstallerTest : XCTestCase

@end

@implementation SUInstallerTest

- (void)setUp
{
    [super setUp];
    // Put setup code here. This method is called before the invocation of each test method in the class.
}

- (void)tearDown
{
    // Put teardown code here. This method is called after the invocation of each test method in the class.
    [super tearDown];
}

- (SUHost *)hostWithManualSwitching:(BOOL)enabled
{
    NSURL *app = [[NSFileManager.defaultManager.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString] URLByAppendingPathExtension:@"app"];
    NSURL *contents = [app URLByAppendingPathComponent:@"Contents" isDirectory:YES];
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtURL:contents withIntermediateDirectories:YES attributes:nil error:&error]) {
        XCTFail(@"Failed to create fixture app: %@", error);
        return nil;
    }
    [self addTeardownBlock:^{
        [NSFileManager.defaultManager removeItemAtURL:app error:NULL];
    }];

    NSMutableDictionary *info = [@{
        @"CFBundleIdentifier": @"org.sparkle-project.SwitchTest",
        @"CFBundleVersion": @"100",
        @"CFBundlePackageType": @"APPL"
    } mutableCopy];
    if (enabled) {
        info[@"SUAllowManualVersionSwitching"] = @YES;
    }
    if (![info writeToURL:[contents URLByAppendingPathComponent:@"Info.plist"] error:&error]) {
        XCTFail(@"Failed to write fixture Info.plist: %@", error);
        return nil;
    }
    NSBundle *bundle = [NSBundle bundleWithURL:app];
    XCTAssertNotNil(bundle);
    return bundle == nil ? nil : [[SUHost alloc] initWithBundle:bundle];
}

- (void)testOrdinaryUpdatesStillRejectDowngradesOnOptedInHost
{
    SUHost *host = [self hostWithManualSwitching:YES];
    NSString *identifier = host.bundle.bundleIdentifier;
    XCTAssertTrue([SUPlainInstaller canInstallVersion:@"101" bundleIdentifier:identifier forHost:host requestedVersion:nil]);
    XCTAssertTrue([SUPlainInstaller canInstallVersion:@"100" bundleIdentifier:identifier forHost:host requestedVersion:nil]);
    XCTAssertFalse([SUPlainInstaller canInstallVersion:@"99" bundleIdentifier:identifier forHost:host requestedVersion:nil]);
}

- (void)testExplicitDowngradeRequiresHostOptIn
{
    SUHost *host = [self hostWithManualSwitching:NO];
    NSString *identifier = host.bundle.bundleIdentifier;
    XCTAssertFalse([SUPlainInstaller canInstallVersion:@"99" bundleIdentifier:identifier forHost:host requestedVersion:@"99"]);
    XCTAssertTrue([SUPlainInstaller canInstallVersion:@"101" bundleIdentifier:identifier forHost:host requestedVersion:@"101"]);
}

- (void)testManualSwitchRequiresExactBuildAndBundle
{
    SUHost *host = [self hostWithManualSwitching:YES];
    NSString *identifier = host.bundle.bundleIdentifier;
    XCTAssertTrue([SUPlainInstaller canInstallVersion:@"99" bundleIdentifier:identifier forHost:host requestedVersion:@"99"]);
    XCTAssertFalse([SUPlainInstaller canInstallVersion:@"99" bundleIdentifier:@"org.sparkle-project.Other" forHost:host requestedVersion:@"99"]);
    XCTAssertFalse([SUPlainInstaller canInstallVersion:@"101" bundleIdentifier:@"org.sparkle-project.Other" forHost:host requestedVersion:@"101"]);
    XCTAssertFalse([SUPlainInstaller canInstallVersion:@"99" bundleIdentifier:identifier forHost:host requestedVersion:@"099"]);
    XCTAssertFalse([SUPlainInstaller canInstallVersion:@"99" bundleIdentifier:identifier forHost:host requestedVersion:@"101"]);
    XCTAssertFalse([SUPlainInstaller canInstallVersion:@"101" bundleIdentifier:identifier forHost:host requestedVersion:@"99"]);
    XCTAssertFalse([SUPlainInstaller canInstallVersion:@"100" bundleIdentifier:identifier forHost:host requestedVersion:@"100"]);
}

#if SPARKLE_BUILD_PACKAGE_SUPPORT
- (void)testInstallIfRoot
{
    uid_t uid = getuid();

    if (uid != 0) {
        NSLog(@"Test must be run as root: sudo xcodebuild -project Sparkle.xcodeproj -scheme Sparkle '-only-testing:Sparkle Unit Tests/SUInstallerTest/testInstallIfRoot' test");
        return;
    }

    NSString *expectedDestination = @"/tmp/sparklepkgtest.app";
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:expectedDestination error:nil];
    XCTAssertFalse([fm fileExistsAtPath:expectedDestination isDirectory:nil]);

    NSBundle *bundle = [NSBundle bundleForClass:[self class]];
    NSString *path = [bundle pathForResource:@"test" ofType:@"pkg"];
    XCTAssertNotNil(path);

    SUHost *host = [[SUHost alloc] initWithBundle:bundle];

    NSError *installerError = nil;
    // Note: we may not be using the "correct" home directory or user name (they will be root) but our test pkg does not have
    // pre/post install scripts so it doesn't matter
    id<SUInstallerProtocol> installer = [SUInstaller installerForHost:host expectedInstallationType:SPUInstallationTypeGuidedPackage updateDirectory:[path stringByDeletingLastPathComponent] homeDirectory:NSHomeDirectory() userName:NSUserName() error:&installerError];
    
    if (installer == nil) {
        XCTFail(@"Installer is nil with error: %@", installerError);
        return;
    }
    
    NSError *initialInstallError = nil;
    if (![installer performInitialInstallation:&initialInstallError]) {
        XCTFail(@"Initial Installation failed with error: %@", initialInstallError);
        return;
    }

    NSError *finalInstallError = nil;
    if (![installer performFinalInstallationProgressBlock:nil error:&finalInstallError]) {
        XCTFail(@"Final installation failed with error: %@", finalInstallError);
        return;
    }

    XCTAssertTrue([fm fileExistsAtPath:expectedDestination isDirectory:nil]);

    [fm removeItemAtPath:expectedDestination error:nil];
}
#endif

@end
