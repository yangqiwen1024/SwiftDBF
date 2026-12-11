# SwiftDBF

一个 macOS 原生的 DBF（dBase）文件查看与简单编辑器，支持 GB18030 / GBK / CP936 / UTF-8 编码，可流畅查看十万行级数据并双击编辑单元格。

## 功能特性

- **打开**：将 `.dbf` 文件拖入窗口，或使用菜单 / 按钮（⌘O）；一次打开一个文件
- **编码选择**：下拉框切换 `GB18030`（默认）/ `GBK` / `CP936` / `UTF-8`，切换后立即重新解析刷新
- **表格查看**：首行显示字段名、列宽可拖拽调整、虚拟滚动，底部状态栏显示记录数与字段数
- **双击编辑 + 校验**：双击单元格即可编辑，`C / N / D / L` 四种字段类型的非法值会即时提示（响铃 + 红字）且不写入文件
- **保存 / 另存 / 导出**：原位保存（保持定长结构与删除标记）、另存为副本、导出 CSV（可选 UTF-8 / UTF-8 BOM / GB18030 / GBK）
- **未保存关闭确认**：关闭窗口或退出时弹出「保存 / 不保存 / 取消」
- **容错**：损坏的 DBF 文件会弹出错误提示，应用不会崩溃

## 系统要求

- macOS 12.0 及以上
- Apple Silicon（arm64）

## 构建

```bash
cd SwiftDBF
./build_app.sh
```

脚本会编译 release 版本、组装 `SwiftDBF.app` 并做 ad-hoc 签名。

> 说明：若本机只有 CommandLineTools 而无完整 Xcode，SwiftPM 编译需加 `--disable-sandbox`（脚本已内置）；交叉编译 Intel 版则需要完整 Xcode。

## 生成示例数据

```bash
swiftc tools/make_sample.swift -o /tmp/make_sample && /tmp/make_sample sample.dbf
```

示例数据中的姓名、工资、出生日期**均为虚构测试数据**，不含任何真实个人信息。

## 项目结构

```
SwiftDBF/
├── Sources/
│   ├── DBFCore/          # 纯逻辑：DBF 解析 / 校验 / 回写 / CSV 导出（无 UI）
│   └── SwiftDBF/        # AppKit 界面（main.swift + ViewController.swift）
├── tools/
│   ├── make_sample.swift # 生成 GBK 示例数据
│   └── verify.swift      # 核心逻辑验证脚本
├── build_app.sh          # 一键编译 + 组装 + ad-hoc 签名
├── Info.plist            # 应用配置（默认 Bundle ID：com.dbfviewer.app）
└── Package.swift
```

## 许可证

[MIT](./LICENSE) © 2026 Yang Qiwen

## 免责声明

本工具仅用于查看与编辑**自己拥有或已获授权**的 DBF 文件。请勿用于处理含个人隐私的数据。示例数据为虚构，请勿与真实数据混淆。

> 若需正式分发到 App Store 或做签名公证，请将 `Info.plist` 中的 `CFBundleIdentifier` 改为你自己的反向域名 Bundle ID。
