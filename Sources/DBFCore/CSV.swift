import Foundation

public enum CSVExporter {

    public static func csvString(table: DBFTable, edits: [Int: [Int: String]], includeBOM: Bool = false) -> String {
        var lines: [String] = []
        lines.append(table.fields.map { escape($0.name) }.joined(separator: ","))
        for record in table.records {
            let vals = record.values.enumerated().map { (i, v) -> String in
                escape(edits[record.index]?[i] ?? v)
            }
            lines.append(vals.joined(separator: ","))
        }
        var text = lines.joined(separator: "\r\n") + "\r\n"
        if includeBOM { text = "\u{FEFF}" + text }
        return text
    }

    public static func csvData(table: DBFTable, edits: [Int: [Int: String]], encoding: String.Encoding, includeBOM: Bool = false) -> Data? {
        csvString(table: table, edits: edits, includeBOM: includeBOM).data(using: encoding)
    }

    public static func escape(_ s: String) -> String {
        if s.contains(",") || s.contains("\"") || s.contains("\n") || s.contains("\r") {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }
}
