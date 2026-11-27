import Foundation

enum ImportError: LocalizedError, Equatable {
    case unreadableFile
    case unreadableArchive
    case mxlMissingScore
    case invalidXML(line: Int, message: String)
    case notMusicXML
    case unsupportedFormat(String)
    case noNotes

    var errorDescription: String? {
        switch self {
        case .unreadableFile: "The file could not be read."
        case .unreadableArchive: "The .mxl file is not a valid zip archive."
        case .mxlMissingScore: "The .mxl file does not contain a MusicXML score."
        case let .invalidXML(line, message): "The file is not valid XML (line \(line)): \(message)"
        case .notMusicXML: "The file is not a MusicXML score (only score-partwise is supported)."
        case let .unsupportedFormat(ext): "Files of type .\(ext) are not supported."
        case .noNotes: "The score contains no notes."
        }
    }
}
