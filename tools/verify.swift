import Foundation
import CoreFoundation

@main
struct Verify {
    static var failures = 0

    static func expect(_ cond: Bool, _ msg: String) {
        if cond {
            print("  ✅ \(msg)")
        } else {
            failures += 1
            print("  ❌ \(msg)")
        }
    }

    static func expectThrows(_ msg: String, _ block: () throws -> Void) {
        do {
            try block()
            failures += 1
            print("  ❌ \(msg)（应当抛错但未抛）")
        } catch {
            print("  ✅ \(msg)（抛错：\(error.localizedDescription)）")
        }
    }

    static func gbk() -> String.Encoding {
        let ns = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GBK_95.rawValue))
        return String.Encoding(rawValue: ns)
    }

    static func gb18030() -> String.Encoding {
        let ns = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        return String.Encoding(rawValue: ns)
    }

    struct F { let name: String; let type: String; let len: Int; let dec: Int }

    static func buildDBF(fields: [F], records: [[String]], enc: String.Encoding) -> Data {
        let headerLength = 32 + 32 * fields.count + 1
        let recordLength = 1 + fields.reduce(0) { $0 + $1.len }
        func u16(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)] }
        func u32(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 24) & 0xFF)] }
        var out: [UInt8] = [0x03, 126, 12, 11]
        out += u32(records.count)
        out += u16(headerLength)
        out += u16(recordLength)
        out += [UInt8](repeating: 0, count: 20)
        out[29] = 0x57
        for f in fields {
            var nb = Array(f.name.utf8)
            while nb.count < 11 { nb.append(0) }
            out += nb.prefix(11)
            out.append(f.type.utf8.first ?? 0)
            out += [0, 0, 0, 0]
            out.append(UInt8(f.len))
            out.append(UInt8(f.dec))
            out += [UInt8](repeating: 0, count: 14)
        }
        out.append(0x0D)
        for rec in records {
            out.append(0x20)
            for (i, f) in fields.enumerated() {
                var b = Array(rec[i].data(using: enc)!)
                if f.type == "N" {
                    while b.count < f.len { b.insert(0x20, at: 0) }
                } else {
                    while b.count < f.len { b.append(0x20) }
                }
                out += b.prefix(f.len)
            }
        }
        return Data(out)
    }

    static func main() {
        print("=== 测试 1：GBK 中文解析 ===")
        do {
            let fields = [F(name: "XM", type: "C", len: 20, dec: 0),
                          F(name: "NL", type: "N", len: 3, dec: 0),
                          F(name: "CSRQ", type: "D", len: 8, dec: 0),
                          F(name: "ZF", type: "L", len: 1, dec: 0)]
            let recs = [["张三", "28", "19960115", "T"]]
            let table = try DBFParser.parse(data: buildDBF(fields: fields, records: recs, enc: gbk()), encoding: gbk())
            expect(table.fields.count == 4, "字段数 = 4")
            expect(table.records.count == 1, "记录数 = 1")
            expect(table.records[0].values[0] == "张三", "中文姓名解码正确：张三")
            expect(table.records[0].values[1] == "28", "数值解码正确：28")
            expect(table.records[0].values[2] == "19960115", "日期解码正确")
            expect(table.records[0].values[3] == "T", "逻辑解码正确")
            expect(!table.records[0].deleted, "删除标记 = false")
        } catch {
            failures += 1
            print("  ❌ 测试1异常：\(error)")
        }

        print("=== 测试 2：GB18030 四字节字符 ===")
        do {
            let fields = [F(name: "C", type: "C", len: 8, dec: 0)]
            let recs = [["𠀀"]]
            let table = try DBFParser.parse(data: buildDBF(fields: fields, records: recs, enc: gb18030()), encoding: gb18030())
            expect(table.records[0].values[0] == "𠀀", "四字节字符解码正确")
        } catch {
            failures += 1
            print("  ❌ 测试2异常：\(error)")
        }

        print("=== 测试 3：类型校验 ===")
        let cField = DBFField(name: "C", type: "C", length: 4, decimals: 0)
        expectThrows("C 型超出字节长度应抛错") { try DBFWriter.validate(value: "五个汉字了", field: cField, encoding: .utf8) }
        do { try DBFWriter.validate(value: "ab", field: cField, encoding: .utf8); expect(true, "C 型合法值通过") }
        catch { expect(false, "C 型合法值通过：\(error)") }

        let nField = DBFField(name: "N", type: "N", length: 6, decimals: 2)
        expectThrows("N 型非数值应抛错") { try DBFWriter.validate(value: "abc", field: nField, encoding: .utf8) }
        expectThrows("N 型小数位超限应抛错") { try DBFWriter.validate(value: "1.234", field: nField, encoding: .utf8) }
        do { try DBFWriter.validate(value: "1.23", field: nField, encoding: .utf8); expect(true, "N 型合法值通过") }
        catch { expect(false, "N 型合法值通过：\(error)") }

        let dField = DBFField(name: "D", type: "D", length: 8, decimals: 0)
        expectThrows("D 型非法日期(13月)应抛错") { try DBFWriter.validate(value: "20211340", field: dField, encoding: .utf8) }
        expectThrows("D 型带横线应抛错") { try DBFWriter.validate(value: "2021-01-15", field: dField, encoding: .utf8) }
        do { try DBFWriter.validate(value: "20240115", field: dField, encoding: .utf8); expect(true, "D 型合法日期通过") }
        catch { expect(false, "D 型合法日期通过：\(error)") }

        let lField = DBFField(name: "L", type: "L", length: 1, decimals: 0)
        expectThrows("L 型非法值应抛错") { try DBFWriter.validate(value: "X", field: lField, encoding: .utf8) }
        do { try DBFWriter.validate(value: "n", field: lField, encoding: .utf8); expect(true, "L 型小写 n 通过") }
        catch { expect(false, "L 型小写 n 通过：\(error)") }

        print("=== 测试 4：编辑回写往返 ===")
        do {
            let fields = [F(name: "XM", type: "C", len: 20, dec: 0),
                          F(name: "NL", type: "N", len: 3, dec: 0)]
            let recs = [["张三", "28"], ["李四", "35"]]
            let data = buildDBF(fields: fields, records: recs, enc: gbk())
            let table = try DBFParser.parse(data: data, encoding: gbk())
            let edits: [Int: [Int: String]] = [0: [0: "王五", 1: "30"]]
            let newData = try DBFWriter.write(table: table, originalData: data, edits: edits, encoding: gbk())
            let reparsed = try DBFParser.parse(data: newData, encoding: gbk())
            expect(reparsed.records[0].values[0] == "王五", "编辑后姓名为王五")
            expect(reparsed.records[0].values[1] == "30", "编辑后年龄为30")
            expect(reparsed.records[1].values[0] == "李四", "未编辑记录保持李四")
            expect(Array(data.prefix(32)) == Array(newData.prefix(32)), "文件头 32 字节保持不变")
        } catch {
            failures += 1
            print("  ❌ 测试4异常：\(error)")
        }

        print("=== 测试 5：CSV 导出 ===")
        do {
            let fields = [F(name: "XM", type: "C", len: 20, dec: 0)]
            let recs = [["张,三"]]
            let table = try DBFParser.parse(data: buildDBF(fields: fields, records: recs, enc: gbk()), encoding: gbk())
            let csv = CSVExporter.csvString(table: table, edits: [:])
            expect(csv.hasPrefix("XM"), "表头为字段名 XM")
            expect(csv.contains("\"张,三\""), "含逗号字段被引号包裹")
        } catch {
            failures += 1
            print("  ❌ 测试5异常：\(error)")
        }

        print("")
        if failures == 0 {
            print("🎉 全部测试通过")
        } else {
            print("⚠️ 有 \(failures) 项失败")
            exit(1)
        }
    }
}
