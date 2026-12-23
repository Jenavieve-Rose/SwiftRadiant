// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

/// The command-line companion to the app: every compiler and check, without a window.
///
/// Subcommands arrive with the phases that need them. Without one the tool identifies itself, and
/// `Scripts/verify.sh` checks the line it prints.
///
/// ```
/// radianttool
/// radianttool compile --game fakk2 swamp1.map -o swamp1.bsp
/// radianttool list --game quake2 -data ~/Games/Quake2 maps/
/// radianttool map check --game quake2 ~/Games/Quake2/baseq2/maps
/// ```
@main
enum RadiantTool {
    /// The line the tool prints with no subcommand.
    static let banner = "SwiftRadiant 0.1.0"

    /// Runs the subcommand the first argument names, or prints the banner.
    ///
    /// The tool exits with 1 when the subcommand fails and with 2 when the command line is wrong.
    static func main() async {
        let arguments = CommandLine.arguments.dropFirst()
        let rest = Array(arguments.dropFirst())
        switch arguments.first {
        case "compile":
            exit(await CompileCommand.run(rest))
        case "map":
            exit(await MapCommand.run(rest))
        case nil:
            print(banner)
        case let name? where GameCommand(rawValue: name) != nil:
            exit(GameCommand(rawValue: name)?.run(rest) ?? 2)
        case let name?:
            FileHandle.standardError.write(Data("radianttool: unknown command '\(name)'\n".utf8))
            exit(2)
        }
    }
}
