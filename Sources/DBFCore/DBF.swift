import Foundation
import CoreFoundation

// MARK: - 编码

public enum DBFEncoding: String, CaseIterable, Identifiable {
    case gb18030 = "GB18030"
    case gbk = "GBK"
    case cp936 = "CP936"
    case utf8 = "UTF-8"

    public var id: String { rawValue }

    public var stringEncoding: String.Encoding {
        switch self {
        case .gb18030:
            return DBFEncoding.encoding(from: CFStringEncodings.GB_18030_2000)
        case .gbk, .cp936:
            return DBFEncoding.encoding(from: CFStringEncodings.GBK_95)
        case .utf8:
            return .utf8
        }
    }

    private static func encoding(from enc: CFStringEncodings) -> String.Encoding {
        let ns = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(enc.rawValue))
        return String.Encoding(rawValue: ns)
    }
}

// MARK: - 数据模型

public struct DBFField: Equatable {
    public let name: String
    public let type: String   // "C"/"N"/"D"/"L"/"F"/"M" 等，单字符
    public let length: Int
    public let decimals: Int

    public init(name: String, type: String, length: Int, decimals: Int) {
        self.name = name
        self.type = type
        self.length = length
        self.decimals = decimals
    }

    public var isEditable: Bool {
        switch type {
        case "C", "N", "D", "L": return true
        default: return false
        }
    }

    public var typeDescription: String {
        switch type {
        case "C": return "字符"
        case "N": return "数值"
        case "F": return "浮点"
        case "D": return "日期"
        case "L": return "逻辑"
        case "M": return "备注"
        case "I": return "整型"
        case "B": return "二进制"
        case "T": return "日期时间"
        case "Y": return "货币"
        default: return "未知(\(type))"
        }
    }
}

public struct DBFRecord: Identifiable, Equatable {
    public let index: Int
    public var deleted: Bool
    public var values: [String]

    public var id: Int { index }

    public init(index: Int, deleted: Bool, values: [String]) {
        self.index = index
        self.deleted = deleted
        self.values = values
    }
}

public struct DBFTable {
    public var version: UInt8
    public var lastUpdate: (year: Int, month: Int, day: Int)
    public var languageDriver: UInt8
    public var headerLength: Int
    public var recordLength: Int
    public var fields: [DBFField]
    public var records: [DBFRecord]

    public init(version: UInt8, lastUpdate: (year: Int, month: Int, day: Int), languageDriver: UInt8,
                headerLength: Int, recordLength: Int, fields: [DBFField], records: [DBFRecord]) {
        self.version = version
        self.lastUpdate = lastUpdate
        self.languageDriver = languageDriver
        self.headerLength = headerLength
        self.recordLength = recordLength
        self.fields = fields
        self.records = records
    }

    public var hasMemoField: Bool { fields.contains { $0.type == "M" } }

    public var unsupportedFieldCount: Int {
        fields.filter { !["C", "N", "F", "D", "L", "M"].contains($0.type) }.count
    }
}

// MARK: - 错误

public enum DBFError: LocalizedError, Equatable {
    case fileTooSmall
    case badHeader
    case invalidEncoding
    case invalidNumber(String)
    case numberTooLong(String)
    case tooManyDecimals(field: String, max: Int)
    case invalidDate(String)
    case invalidLogical(String)
    case fieldTooLong(field: String, maxBytes: Int)
    case characterEncodingFailed

    public var errorDescription: String? {
        switch self {
        case .fileTooSmall:
            return "文件太小，不是有效的 DBF 文件。"
        case .badHeader:
            return "文件头损坏或不是有效的 dBase/DBF 文件。"
        case .invalidEncoding:
            return "无法创建指定的编码。"
        case .invalidNumber(let v):
            return "「\(v)」不是合法数值。"
        case .numberTooLong(let v):
            return "数值「\(v)」超出字段长度。"
        case .tooManyDecimals(let f, let max):
            return "字段「\(f)」的小数位不能超过 \(max) 位。"
        case .invalidDate(let v):
            return "「\(v)」不是合法日期，请输入 YYYYMMDD 格式（如 20240115）。"
        case .invalidLogical(let v):
            return "「\(v)」不是合法逻辑值，请输入 Y/N 或 T/F。"
        case .fieldTooLong(let f, let m):
            return "字段「\(f)」内容超出 \(m) 字节，无法保存。"
        case .characterEncodingFailed:
            return "字符编码失败，无法写入。"
        }
    }
}

// MARK: - 解析

public enum DBFParser {

    public static func parse(data: Data, encoding: String.Encoding) throws -> DBFTable {
        try parse(bytes: [UInt8](data), encoding: encoding)
    }

    public static func parse(bytes: [UInt8], encoding: String.Encoding) throws -> DBFTable {
        guard bytes.count >= 32 else { throw DBFError.fileTooSmall }

        let version = bytes[0]
        let recordCount = Int(readUInt32(bytes, at: 4))
        let headerLength = Int(readUInt16(bytes, at: 8))
        let recordLength = Int(readUInt16(bytes, at: 10))
        let year = Int(bytes[1]) + 1900
        let month = Int(bytes[2])
        let day = Int(bytes[3])
        let languageDriver = bytes[29]

        guard headerLength >= 33, headerLength <= bytes.count, recordLength > 0 else {
            throw DBFError.badHeader
        }

        // 字段描述符
        var fields: [DBFField] = []
        var offset = 32
        while offset + 32 <= headerLength {
            if bytes[offset] == 0x0D { break }
            var nameBytes: [UInt8] = []
            for i in 0..<11 {
                let b = bytes[offset + i]
                if b == 0 { break }
                nameBytes.append(b)
            }
            let name = String(bytes: nameBytes, encoding: .ascii) ?? ""
            let typeByte = bytes[offset + 11]
            guard typeByte != 0 else { break }
            let type = String(bytes: [typeByte], encoding: .ascii) ?? "?"
            let length = Int(bytes[offset + 16])
            let decimals = Int(bytes[offset + 17])
            fields.append(DBFField(name: name, type: type, length: length, decimals: decimals))
            offset += 32
        }
        guard !fields.isEmpty else { throw DBFError.badHeader }

        // 记录区
        var records: [DBFRecord] = []
        records.reserveCapacity(recordCount)
        var recOffset = headerLength
        for i in 0..<recordCount {
            if recOffset + recordLength > bytes.count { break } // 文件被截断，读到哪算哪
            let deleted = bytes[recOffset] == 0x2A
            var values: [String] = []
            values.reserveCapacity(fields.count)
            var fieldOffset = recOffset + 1
            for field in fields {
                let end = fieldOffset + field.length
                if end > bytes.count {
                    values.append("")
                } else {
                    values.append(decodeValue(bytes: bytes, range: fieldOffset..<end, field: field, encoding: encoding))
                }
                fieldOffset = end
            }
            records.append(DBFRecord(index: i, deleted: deleted, values: values))
            recOffset += recordLength
        }

        return DBFTable(version: version, lastUpdate: (year, month, day), languageDriver: languageDriver,
                        headerLength: headerLength, recordLength: recordLength,
                        fields: fields, records: records)
    }

    private static func readUInt16(_ b: [UInt8], at i: Int) -> UInt16 {
        UInt16(b[i]) | (UInt16(b[i + 1]) << 8)
    }

    private static func readUInt32(_ b: [UInt8], at i: Int) -> UInt32 {
        UInt32(b[i]) | (UInt32(b[i + 1]) << 8) | (UInt32(b[i + 2]) << 16) | (UInt32(b[i + 3]) << 24)
    }

    private static func decodeValue(bytes: [UInt8], range: Range<Int>, field: DBFField, encoding: String.Encoding) -> String {
        var slice = Array(bytes[range])
        while let last = slice.last, last == 0x20 || last == 0x00 { slice.removeLast() }
        switch field.type {
        case "N", "F":
            while let first = slice.first, first == 0x20 { slice.removeFirst() }
            return String(bytes: slice, encoding: .ascii) ?? ""
        case "D", "L":
            return String(bytes: slice, encoding: .ascii) ?? ""
        case "M":
            return "" // 备注字段内容在 .fpt，本工具不读取
        default:
            if slice.isEmpty { return "" }
            if let s = String(bytes: slice, encoding: encoding) { return s }
            return String(decoding: slice, as: UTF8.self)
        }
    }
}

// MARK: - 校验与回写

public enum DBFWriter {

    /// 校验一个单元格的新值是否合法；不合法抛出 DBFError。
    public static func validate(value: String, field: DBFField, encoding: String.Encoding) throws {
        _ = try encode(value: value, field: field, encoding: encoding)
    }

    /// 将编辑写回原始 DBF 字节，保持文件头与字段结构、删除标记不变，仅替换被修改的定长字段。
    public static func write(table: DBFTable, originalData: Data, edits: [Int: [Int: String]], encoding: String.Encoding) throws -> Data {
        var bytes = [UInt8](originalData)
        let headerLength = table.headerLength
        let recordLength = table.recordLength
        for (row, colEdits) in edits {
            guard row >= 0, row < table.records.count else { continue }
            let recOffset = headerLength + row * recordLength
            guard recOffset + recordLength <= bytes.count else { continue }
            var fieldOffset = recOffset + 1
            for (fi, field) in table.fields.enumerated() {
                if let newValue = colEdits[fi] {
                    let encoded = try encode(value: newValue, field: field, encoding: encoding)
                    guard encoded.count == field.length else {
                        throw DBFError.fieldTooLong(field: field.name, maxBytes: field.length)
                    }
                    for (j, byte) in encoded.enumerated() {
                        bytes[fieldOffset + j] = byte
                    }
                }
                fieldOffset += field.length
            }
        }
        return Data(bytes)
    }

    public static func encode(value: String, field: DBFField, encoding: String.Encoding) throws -> [UInt8] {
        switch field.type {
        case "C": return try encodeCharacter(value: value, field: field, encoding: encoding)
        case "N", "F": return try encodeNumeric(value: value, field: field)
        case "D": return try encodeDate(value: value)
        case "L": return try encodeLogical(value: value)
        default: return try encodeCharacter(value: value, field: field, encoding: encoding)
        }
    }

    private static func encodeCharacter(value: String, field: DBFField, encoding: String.Encoding) throws -> [UInt8] {
        guard let data = value.data(using: encoding) else { throw DBFError.characterEncodingFailed }
        let b = [UInt8](data)
        if b.count > field.length {
            throw DBFError.fieldTooLong(field: field.name, maxBytes: field.length)
        }
        var out = b
        while out.count < field.length { out.append(0x20) }
        return out
    }

    private static func encodeNumeric(value: String, field: DBFField) throws -> [UInt8] {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            return [UInt8](repeating: 0x20, count: field.length)
        }
        try validateNumberFormat(trimmed, decimals: field.decimals, fieldName: field.name)

        var formatted: String
        if field.decimals == 0 {
            formatted = trimmed
            if formatted.hasPrefix("+") { formatted = String(formatted.dropFirst()) }
        } else {
            let number = Double(trimmed) ?? .nan
            formatted = String(format: "%.\(field.decimals)f", number)
        }
        if formatted.count > field.length {
            throw DBFError.numberTooLong(value)
        }
        while formatted.count < field.length {
            formatted = " " + formatted
        }
        return Array(formatted.utf8)
    }

    private static func validateNumberFormat(_ s: String, decimals: Int, fieldName: String) throws {
        var body = s
        if body.hasPrefix("-") || body.hasPrefix("+") { body = String(body.dropFirst()) }
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 1, parts.count <= 2,
              let intPart = parts.first, !intPart.isEmpty, intPart.allSatisfy({ $0.isNumber })
        else { throw DBFError.invalidNumber(s) }
        if parts.count == 2 {
            let fracPart = parts[1]
            guard fracPart.allSatisfy({ $0.isNumber }) else { throw DBFError.invalidNumber(s) }
            if fracPart.count > decimals { throw DBFError.tooManyDecimals(field: fieldName, max: decimals) }
        }
    }

    private static func encodeDate(value: String) throws -> [UInt8] {
        let v = value.trimmingCharacters(in: .whitespaces)
        if v.isEmpty {
            return [UInt8](repeating: 0x20, count: 8)
        }
        guard v.count == 8, v.allSatisfy({ $0.isNumber }) else {
            throw DBFError.invalidDate(value)
        }
        let year = Int(v.prefix(4))!
        let month = Int(v.dropFirst(4).prefix(2))!
        let day = Int(v.dropFirst(6).prefix(2))!
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        guard comps.isValidDate(in: Calendar(identifier: .gregorian)) else {
            throw DBFError.invalidDate(value)
        }
        return Array(v.utf8)
    }

    private static func encodeLogical(value: String) throws -> [UInt8] {
        let v = value.trimmingCharacters(in: .whitespaces).uppercased()
        if v.isEmpty { return [0x20] }
        guard v == "Y" || v == "N" || v == "T" || v == "F" else {
            throw DBFError.invalidLogical(value)
        }
        return Array(v.utf8)
    }
}
