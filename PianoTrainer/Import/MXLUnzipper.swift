import Foundation
import ZIPFoundation

/// `.mxl` files are zipped MusicXML. `META-INF/container.xml` names the main score file.
enum MXLUnzipper {
    static func isZip(_ data: Data) -> Bool {
        data.count >= 4 && data.prefix(4).elementsEqual([0x50, 0x4B, 0x03, 0x04]) // "PK\u{3}\u{4}"
    }

    /// Returns the bytes of the main MusicXML file inside an `.mxl` archive.
    static func mainScoreData(fromMXL data: Data) throws -> Data {
        let archive: Archive
        do {
            archive = try Archive(data: data, accessMode: .read)
        } catch {
            throw ImportError.unreadableArchive
        }

        let rootPath: String? = {
            guard let container = archive["META-INF/container.xml"],
                  let containerData = try? extract(container, from: archive) else { return nil }
            return ContainerParser.firstRootfilePath(in: containerData)
        }()

        // Fall back to the first XML file outside META-INF if container.xml is missing or wrong.
        let entry = rootPath.flatMap { archive[$0] } ?? archive.first { entry in
            entry.type == .file
                && !entry.path.hasPrefix("META-INF/")
                && (entry.path.hasSuffix(".xml") || entry.path.hasSuffix(".musicxml"))
        }
        guard let entry else { throw ImportError.mxlMissingScore }
        return try extract(entry, from: archive)
    }

    private static func extract(_ entry: Entry, from archive: Archive) throws -> Data {
        var result = Data()
        do {
            _ = try archive.extract(entry, skipCRC32: false) { result.append($0) }
        } catch {
            throw ImportError.unreadableArchive
        }
        return result
    }
}

/// Reads `<rootfile full-path="..."/>` from META-INF/container.xml.
private final class ContainerParser: NSObject, XMLParserDelegate {
    private var path: String?

    static func firstRootfilePath(in data: Data) -> String? {
        let delegate = ContainerParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.path
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if elementName == "rootfile", path == nil, let fullPath = attributeDict["full-path"] {
            path = fullPath
            parser.abortParsing()
        }
    }
}
