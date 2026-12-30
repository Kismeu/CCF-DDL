// A read-only release check. It uses the app's public key and never opens the Keychain.
import CryptoKit
import Foundation

func stop(_ message: String) -> Never {
    fputs("Update verification failed: \(message)\n", stderr)
    exit(1)
}

func fetch(_ location: String, accept: String, maxBytes: Int) async throws -> Data {
    guard let url = URL(string: location) else { stop("invalid address") }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 180)
    request.setValue(accept, forHTTPHeaderField: "Accept")
    request.setValue("CCF-Countdown-ReleaseCheck", forHTTPHeaderField: "User-Agent")
    let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url == url,
          data.count <= maxBytes else { stop("unexpected response for \(url.lastPathComponent)") }
    return data
}

func check() async throws {
    let arguments = CommandLine.arguments
    guard arguments.count == 3, ["--local", "--online"].contains(arguments[1]) else {
        stop("usage: swift Tools/VerifyUpdate.swift --local|--online DIRECTORY")
    }
    let online = arguments[1] == "--online"
    let directory = URL(fileURLWithPath: arguments[2], isDirectory: true)
    let infoData = try Data(contentsOf: URL(fileURLWithPath: "Resources/Info.plist"))
    let root = "https://raw.githubusercontent.com/Kismeu/CCF-DDL/downloads/"
    guard let info = try PropertyListSerialization.propertyList(from: infoData, format: nil) as? [String: Any],
          let version = info["CFBundleShortVersionString"] as? String,
          let build = info["CFBundleVersion"] as? String,
          let publicKey = info["SUPublicEDKey"] as? String,
          let keyData = Data(base64Encoded: publicKey),
          let feedURL = info["SUFeedURL"] as? String, feedURL == root + "appcast.xml" else {
        stop("inconsistent Info.plist")
    }
    let key = try Curve25519.Signing.PublicKey(rawRepresentation: keyData)
    let xmlFile = directory.appendingPathComponent("appcast.xml")
    let xml: Data
    if online {
        xml = try await fetch(feedURL, accept: "application/rss+xml,*/*;q=0.1", maxBytes: 512 * 1024)
    } else {
        xml = try Data(contentsOf: xmlFile)
    }
    // The current Sparkle signing tool appends a comment containing the signed byte count.
    guard let delimiter = xml.range(of: Data("<!-- sparkle-signatures:".utf8), options: .backwards),
          let block = String(data: xml[delimiter.lowerBound...], encoding: .utf8) else { stop("unsigned feed") }
    let lines = block.split(separator: "\n")
    guard lines.count == 4, lines[0] == "<!-- sparkle-signatures:", lines[3] == "-->",
          lines[1].hasPrefix("edSignature: "), lines[2] == "length: \(delimiter.lowerBound)",
          let signature = Data(base64Encoded: String(lines[1].dropFirst("edSignature: ".count))),
          key.isValidSignature(signature, for: xml[..<delimiter.lowerBound]) else { stop("invalid feed signature") }

    let document = try XMLDocument(data: xml, options: [.nodeLoadExternalEntitiesNever])
    guard let channel = document.rootElement()?.elements(forName: "channel").first,
          let item = channel.elements(forName: "item").first, channel.elements(forName: "item").count == 1,
          let enclosure = item.elements(forName: "enclosure").first,
          channel.elements(forName: "sparkle:bundleIdentifier").first?.stringValue == info["CFBundleIdentifier"] as? String,
          item.elements(forName: "sparkle:version").first?.stringValue == build,
          item.elements(forName: "sparkle:shortVersionString").first?.stringValue == version,
          item.elements(forName: "sparkle:minimumSystemVersion").first?.stringValue == info["LSMinimumSystemVersion"] as? String,
          item.elements(forName: "sparkle:hardwareRequirements").first?.stringValue == "arm64" else {
        stop("feed and local version differ")
    }

    let relative = "v\(version)/CCF-Countdown-v\(version)-macOS-arm64.zip"
    guard enclosure.attribute(forName: "url")?.stringValue == root + relative,
          let string = enclosure.attribute(forName: "sparkle:edSignature")?.stringValue,
          let archiveSignature = Data(base64Encoded: string) else { stop("invalid ZIP entry") }
    let archive = directory.appendingPathComponent(relative)
    let bytes: Data
    if online {
        bytes = try await fetch(root + relative, accept: "*/*", maxBytes: 100 * 1024 * 1024)
    } else {
        bytes = try Data(contentsOf: archive)
    }
    guard String(bytes.count) == enclosure.attribute(forName: "length")?.stringValue,
          key.isValidSignature(archiveSignature, for: bytes) else { stop("invalid ZIP signature or size") }
    if online {
        try FileManager.default.createDirectory(at: archive.deletingLastPathComponent(), withIntermediateDirectories: true)
        try xml.write(to: xmlFile, options: .atomic)
        try bytes.write(to: archive, options: .atomic)
    }
    let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    print("PASS: signed appcast and archive v\(version) (\(build)), \(bytes.count) bytes, SHA-256 \(hash)")
}

do { try await check() }
catch { stop(error.localizedDescription) }
