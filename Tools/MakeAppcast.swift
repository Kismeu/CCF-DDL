import Foundation

// The appcast is one atomic, signed snapshot pointing at an immutable version directory.
guard CommandLine.arguments.count == 6 else {
    fputs("Usage: MakeAppcast.swift Info.plist update.zip signature notes.txt output.xml\n", stderr)
    exit(2)
}
let args = CommandLine.arguments
let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: URL(fileURLWithPath:args[1])),
                                                        options: [],format:nil) as! [String:Any]
let version = plist["CFBundleShortVersionString"] as! String
let build = plist["CFBundleVersion"] as! String
let bundleID = plist["CFBundleIdentifier"] as! String
let minimum = plist["LSMinimumSystemVersion"] as! String
let archive = URL(fileURLWithPath:args[2])
let bytes = try archive.resourceValues(forKeys:[.fileSizeKey]).fileSize!
let signature = args[3]
let notes = try String(contentsOfFile:args[4],encoding:.utf8).trimmingCharacters(in:.whitespacesAndNewlines)
guard version.range(of: #"^[0-9]+\.[0-9]+(\.[0-9]+)?$"#,options:.regularExpression) != nil,
      let number = Int(build), number > 0, bytes > 0, Data(base64Encoded:signature)?.count == 64,
      archive.lastPathComponent == "CCF-Countdown-v\(version)-macOS-arm64.zip",
      bundleID == "com.kismet.ccfcountdown", !notes.isEmpty else {
    fputs("Inconsistent version or invalid archive metadata.\n",stderr)
    exit(1)
}
let dateFormatter = DateFormatter()
dateFormatter.locale = Locale(identifier:"en_US_POSIX")
dateFormatter.timeZone = TimeZone(secondsFromGMT:0)
dateFormatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
let date = dateFormatter.string(from:Date())
let encoded = notes.replacingOccurrences(of:"&",with:"&amp;")
    .replacingOccurrences(of:"<",with:"&lt;").replacingOccurrences(of:">",with:"&gt;")
let link = "https://raw.githubusercontent.com/Kismeu/CCF-DDL/downloads/v\(version)/\(archive.lastPathComponent)"
let xml = """
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>会议投稿倒计时</title>
    <link>https://github.com/Kismeu/CCF-DDL/releases</link>
    <language>zh-CN</language>
    <sparkle:bundleIdentifier>\(bundleID)</sparkle:bundleIdentifier>
    <item>
      <title>会议投稿倒计时 \(version)</title>
      <pubDate>\(date)</pubDate>
      <sparkle:version>\(build)</sparkle:version>
      <sparkle:shortVersionString>\(version)</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>\(minimum)</sparkle:minimumSystemVersion>
      <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>
      <description sparkle:format="plain-text">\(encoded)</description>
      <enclosure url="\(link)" length="\(bytes)" type="application/octet-stream" sparkle:edSignature="\(signature)" />
    </item>
  </channel>
</rss>

"""
let data = Data(xml.utf8)
guard XMLParser(data:data).parse() else { exit(1) }
try data.write(to:URL(fileURLWithPath:args[5]),options:.atomic)
