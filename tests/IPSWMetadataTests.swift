import Foundation

@main
enum IPSWMetadataTests {
    static var checks = 0

    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError(message) }
        checks += 1
    }

    static func manifest() -> [String: Any] {
        ["ProductVersion": "27.0", "ProductBuildVersion": "24A5355q",
         "SupportedProductTypes": ["iPad16,1", "iPad16,2"],
         "BuildIdentities": [["Info": ["DeviceClass": "J410AP"]],
                             ["Info": ["DeviceClass": "j411ap"]]]]
    }

    static func decode(_ source: [String: Any], _ format: PropertyListSerialization.PropertyListFormat = .xml) throws -> IPSWMetadata {
        try IPSWMetadata(data: PropertyListSerialization.data(fromPropertyList: source, format: format, options: 0))
    }

    static func main() throws {
        let xml = try decode(manifest())
        let binary = try decode(manifest(), .binary)
        check(xml == binary, "XML and binary manifests must give identical metadata")
        check(xml.version == "27.0" && xml.build == "24A5355q", "Use the manifest version and exact build")
        check(xml.productTypes == ["iPad16,1", "iPad16,2"], "Retain all supported products")
        check(xml.boards == ["j410ap", "j411ap"], "Normalize board identity case")
        let wifi = IPSWMetadata.Profile(id: "iPad16,1", board: "j410ap")
        // The engine resolves the cellular alias to the same Wi-Fi profile.
        check(xml.candidates([wifi, wifi]) == [wifi], "Shared Wi-Fi/cellular archives must not offer duplicate guests")
        check(xml.candidates([.init(id: "iPhone17,3", board: "d47ap")]).isEmpty,
              "A known but different board must not be used for the selected firmware")
        check(xml.candidates([]).isEmpty, "An unknown product must not silently become the default iPhone")
        let second = IPSWMetadata.Profile(id: "another-model", board: "J411AP")
        check(xml.candidates([wifi, second]) == [wifi, second], "Keep distinct matching models for the picker")
        for key in ["ProductVersion", "ProductBuildVersion", "SupportedProductTypes", "BuildIdentities"] {
            var invalid = manifest()
            invalid.removeValue(forKey: key)
            do { _ = try decode(invalid); fatalError("Missing \(key) was accepted") }
            catch { checks += 1 }
        }
        for (key, value): (String, Any) in [
            ("ProductVersion", ""), ("ProductBuildVersion", ""),
            ("SupportedProductTypes", [String]()), ("SupportedProductTypes", [""]),
            ("BuildIdentities", [[String: String]]()), ("BuildIdentities", [["Unexpected": "value"]]),
        ] {
            var invalid = manifest()
            invalid[key] = value
            do { _ = try decode(invalid); fatalError("Invalid \(key) was accepted") }
            catch { checks += 1 }
        }
        do { _ = try IPSWMetadata(data: Data("not a plist".utf8)); fatalError("Corrupt data was accepted") }
        catch { checks += 1 }
        print("PASS: \(checks) metadata and guest-selection checks")

        if CommandLine.arguments.count == 2 {
            let actual = try IPSWMetadata(data: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
            let report: [String: Any] = ["version": actual.version, "build": actual.build,
                                       "productTypes": actual.productTypes, "boards": actual.boards.sorted()]
            print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
        }
    }
}
