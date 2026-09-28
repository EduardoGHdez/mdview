// Makes mdview the app Finder uses to open Markdown files on double-click.
// Run with `swift scripts/set-default.swift` after the app is installed and registered.
import CoreServices
import Foundation

let bundleID = "com.eduardoghdez.mdview" as CFString
let markdown = "net.daringfireball.markdown" as CFString

let status = LSSetDefaultRoleHandlerForContentType(markdown, .all, bundleID)
guard status == noErr else {
    FileHandle.standardError.write("Could not set mdview as the Markdown handler (error \(status))\n".data(using: .utf8)!)
    exit(1)
}
print("mdview is now the default app for Markdown files")
