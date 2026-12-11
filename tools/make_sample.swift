import Foundation
import CoreFoundation

func gbk() -> String.Encoding {
    let ns = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GBK_95.rawValue))
    return String.Encoding(rawValue: ns)
}

struct F { let name: String; let type: String; let len: Int; let dec: Int }
func u16(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)] }
func u32(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 24) & 0xFF)] }

let fields = [
    F(name: "XM",   type: "C", len: 20, dec: 0),  // 姓名
    F(name: "XB",   type: "C", len: 4,  dec: 0),  // 性别
    F(name: "NL",   type: "N", len: 3,  dec: 0),  // 年龄
    F(name: "CSRQ", type: "D", len: 8,  dec: 0),  // 出生日期
    F(name: "ZF",   type: "L", len: 1,  dec: 0),  // 是否在职
    F(name: "GZ",   type: "N", len: 10, dec: 2),  // 工资
]

let records: [[String]] = [
    ["张三", "男", "28", "19960115", "T", "6500.50"],
    ["李四", "女", "35", "19890322", "T", "8200.00"],
    ["王五", "男", "41", "19821205", "F", "10000.00"],
    ["赵六", "女", "23", "20000730", "T", "4800.75"],
    ["钱七", "男", "52", "19720818", "T", "13500.00"],
]

let enc = gbk()
let headerLength = 32 + 32 * fields.count + 1
let recordLength = 1 + fields.reduce(0) { $0 + $1.len }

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

let path = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "sample.dbf"
try Data(out).write(to: URL(fileURLWithPath: path))
print("已生成示例文件：\(path)（\(out.count) 字节，GBK 编码）")
