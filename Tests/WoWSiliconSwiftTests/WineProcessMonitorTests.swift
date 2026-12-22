import XCTest
@testable import WoWSiliconSwift

final class WineProcessMonitorTests: XCTestCase {
    func testCountsGamesListedByMacPathOnlyWhenWineRunsThem() {
        let processList = """
          601 /Users/test/My Games/MoP/Wow-64-rebuffed.exe
          602 /usr/bin/editor /Users/test/Wow-64-rebuffed.exe
          603 /Users/test/WoWSilicon/mop-window.exe
          604 services.exe
        """
        let runsWine: (Int32) -> Bool = { $0 != 602 }

        XCTAssertEqual(WineProcessMonitor.applicationProcessIDs(in: processList, runtimeRoot: nil, runsWine: runsWine), [601])
        XCTAssertEqual(WineProcessMonitor.processIDs(in: processList, runtimeRoot: nil, runsWine: runsWine), [601, 603, 604])
    }

    func testRunningGameIsMatchedToItsOwnProfile() throws {
        let bottle = URL(fileURLWithPath: "/Users/test/WoWSilicon")
        func profile(_ template: String, _ path: String) throws -> GameVersion {
            var version = try XCTUnwrap(VersionManager.profileTemplates[template] ?? VersionManager.defaultVersions[template])
            version.gamePath = path
            return version
        }
        let mop = try profile("pandasilicon", "/Users/test/My Games/MoP/Wow-64-rebuffed.exe")
        let wrath = try profile("wrathsilicon", "/Users/test/My Games/Wrath/WoW.exe")
        let other = try profile("wrathsilicon", "/Users/test/My Games/Wrath 2/WoW.exe")
        let inside = try profile("wrathsilicon", "/Users/test/WoWSilicon/drive_c/Games/WoW.exe")
        let cases: [(String, [Bool])] = [
            ("/Users/test/My Games/MoP/Wow-64-rebuffed.exe", [true, false, false, false]),
            (#"Z:\Users\test\My Games\Wrath\WoW.exe"#, [false, true, false, false]),
            (#"Z:\Users\test\My Games\Wrath 2\Wow_tweaked.exe"#, [false, false, true, false]),
            (#"C:\Games\WoW.exe"#, [false, false, false, true]),
            (#"Z:\Users\test\My Games\Wrath\Launcher.exe"#, [false, false, false, false])
        ]
        for (command, expected) in cases {
            XCTAssertEqual([mop, wrath, other, inside].map {
                WineProcessMonitor.isGameRunning($0, in: [command], bottle: bottle)
            }, expected, command)
        }
    }

    func testMatchesOpenFilesToOneBottle() {
        let output = """
        p10
        n/private/tmp/.wine-501/server-100000d-34
        p11
        n/Games/WoW.exe
        n/private/tmp/.wine-501/server-100000d-34/tmpmap-1
        p12
        n/private/tmp/.wine-501/server-100000d-345/tmpmap-1
        p13
        n/Games/WoW.exe
        """
        XCTAssertEqual(WineProcessMonitor.processIDs(inOpenFiles: output, serverFolder: "/.wine-501/server-100000d-34"), [10, 11])
    }

    func testRecognizesBundledWineAndWindowsChildProcesses() {
        let processList = #"""
          101 /Applications/WoWSilicon.app/Contents/Resources/Wine/bin/wine Z:\Games\WoW.exe
          102 C:\windows\system32\services.exe
          103 Z:\Games\WoW.exe
          104 /Applications/WoWSilicon.app/Contents/Resources/Patching/x87sidecar/x87sidecar /Applications/WoWSilicon.app/Contents/Resources/Wine/bin/wine Z:\Games\WoW.exe
          105 /Applications/WoWSilicon.app/Contents/Resources/Patching/rosettax87/rosettax87 /Applications/WoWSilicon.app/Contents/Resources/Wine/bin/wine
        """#

        let result = WineProcessMonitor.processIDs(
            in: processList,
            runtimeRoot: "/Applications/WoWSilicon.app/Contents/Resources/Wine"
        )

        XCTAssertEqual(result, [101, 102, 103, 104, 105])
    }

    func testRecognizesWineHostExecutablesOutsideBundledRuntime() {
        let processList = """
          201 /opt/local/bin/wineserver -p0
          202 /opt/local/bin/wine64-preloader C:\\windows\\system32\\explorer.exe
          203 /opt/local/bin/wineloader2 Z:\\Games\\WoW.exe
        """

        let result = WineProcessMonitor.processIDs(in: processList, runtimeRoot: nil)

        XCTAssertEqual(result, [201, 202, 203])
    }

    func testRecognizesWineSystemHelpersWithBasenameOnlyCommands() {
        let processList = """
          211 start.exe /exec
          212 services.exe
          213 winedevice.exe
          214 explorer.exe /desktop
        """

        let result = WineProcessMonitor.processIDs(in: processList, runtimeRoot: nil)

        XCTAssertEqual(result, [211, 212, 213, 214])
    }

    func testIgnoresUnrelatedProcessesAndExeArguments() {
        let processList = """
          301 /Applications/VeraCrypt.app/Contents/MacOS/VeraCrypt
          302 /bin/ps -axo pid=,command=
          303 /usr/bin/editor /Users/test/readme.exe
          304 /Applications/WoWSilicon.app/Contents/MacOS/WoWSilicon
        """

        let result = WineProcessMonitor.processIDs(
            in: processList,
            runtimeRoot: "/Applications/WoWSilicon.app/Contents/Resources/Wine"
        )

        XCTAssertTrue(result.isEmpty)
    }

    func testDeduplicatesProcessIDs() {
        let processList = """
          401 /usr/local/bin/wine Z:\\Games\\WoW.exe
          401 Z:\\Games\\WoW.exe
        """

        let result = WineProcessMonitor.processIDs(in: processList, runtimeRoot: nil)

        XCTAssertEqual(result, [401])
    }

    func testApplicationProcessesExcludeWineInfrastructureAndAudioHelper() {
        let processList = #"""
          501 /Applications/WoWSilicon.app/Contents/Resources/Wine/bin/wineserver
          502 services.exe
          503 C:\windows\system32\winedevice.exe
          504 /Applications/WoWSilicon.app/Contents/Resources/Wine/bin/wine /Applications/WoWSilicon.app/Contents/Resources/Audio/wowsilicon-audio.exe snapshot
          505 /Applications/WoWSilicon.app/Contents/Resources/Wine/bin/wine /Volumes/Games/Wow.exe
          506 Z:\Volumes\Games\Wow_tweaked.exe
        """#

        let result = WineProcessMonitor.applicationProcessIDs(
            in: processList,
            runtimeRoot: "/Applications/WoWSilicon.app/Contents/Resources/Wine"
        )

        XCTAssertEqual(result, [505, 506])
    }
}
