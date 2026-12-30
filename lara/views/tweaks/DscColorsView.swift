//
//  DscColorsView.swift
//  lara — Permanent status bar colors via shared cache patching.
//

import SwiftUI

struct DscColorsView: View {
    @ObservedObject var mgr: laramgr
    @State private var batteryColor: Color = .green
    @State private var tintColor: Color = .blue
    @State private var labelColor: Color = .white
    @State private var status: String = ""
    @State private var isGlobal = false
    @State private var applying = false

    private let colorTargets: [(String, String, String)] = [
        ("Battery Green", "UIColor", "greenColor"),
        ("System Blue",   "UIColor", "systemBlueColor"),
        ("System Tint",   "UIColor", "tintColor"),
        ("System Red",    "UIColor", "redColor"),
        ("System Orange",  "UIColor", "systemOrangeColor"),
    ]

    var body: some View {
        List {
            if !mgr.dsready {
                Section {
                    Text("Run the exploit first to enable shared cache patching.")
                        .foregroundColor(.secondary)
                } header: {
                    Text("Status")
                }.laraCardRow()
            }

            Section {
                ColorPicker("Battery (green)", selection: $batteryColor, supportsOpacity: false)
                ColorPicker("System Tint (blue)", selection: $tintColor, supportsOpacity: false)
                ColorPicker("System Label (white)", selection: $labelColor, supportsOpacity: false)
            } header: {
                HeaderLabel(text: L("Colors"), icon: "paintpalette")
            }.laraCardRow()

            Section {
                Button {
                    applyColors()
                } label: {
                    HStack {
                        Label(L("Apply Colors"), systemImage: "memorychip")
                        if applying {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(!mgr.vfsready || applying)

                Button {
                    applyAllTargets()
                } label: {
                    Label(L("Patch All System Colors"), systemImage: "paintbrush")
                }
                .disabled(!mgr.vfsready || applying)

                if !status.isEmpty {
                    Text(status)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(status.contains("OK") || status.contains("applied") ? .green : .orange)
                }
            } header: {
                HeaderLabel(text: L("Actions"), icon: "wrench.and.screwdriver")
            }.laraCardRow()

            Section {
                Text("Patches UIColor singleton CGColor components directly in memory. Changes are immediate in this process. After respring with MAP_SHARED, all processes see the patched cache.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if !status.isEmpty {
                    Text(isGlobal ? "Mode: GLOBAL (MAP_SHARED)" : "Mode: LOCAL (runtime)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(isGlobal ? .green : .yellow)
                }
            } header: {
                Text("Info")
            }.laraCardRow()
        }
        .navigationTitle("DSC Colors")
    }

    private func applyColors() {
        applying = true
        status = "Patching..."
        DispatchQueue.global().async {
            var ctx = dsc_kwrite_ctx_t()
            var lines: [String] = []

            let rc = dsc_kwrite_init(&ctx)
            guard rc == 0 else { finish("init failed (\(rc))"); return }

            let wr = dsc_kwrite_make_writable(&ctx)
            guard wr == 0 else {
                dsc_kwrite_destroy(&ctx)
                finish("make_writable failed (\(wr))")
                return
            }
            let global = dsc_kwrite_is_global(&ctx)

            let bat = rgb(batteryColor)
            let tint = rgb(tintColor)
            let label = rgb(labelColor)

            let targets: [(String, String, Bool, (Float, Float, Float))] = [
                ("UIColor", "greenColor", true, bat),
                ("UIColor", "systemGreenColor", true, bat),
                ("UIColor", "systemBlueColor", true, tint),
                ("UIColor", "tintColor", true, tint),
                ("UIColor", "whiteColor", true, label),
                ("UIColor", "labelColor", true, label),
            ]

            var ok = 0
            var fail = 0
            for (cls, sel, isClass, c) in targets {
                let r = dsc_patch_color_at_method(&ctx, cls, sel, isClass,
                                                   c.0, c.1, c.2, 1.0)
                if r == 0 {
                    ok += 1
                    lines.append("\(sel): OK")
                } else {
                    fail += 1
                    lines.append("\(sel): skip (\(r))")
                }
            }

            dsc_kwrite_destroy(&ctx)

            let mode = global ? "GLOBAL" : "LOCAL"
            let summary = "\(mode) — \(ok) applied, \(fail) skipped"
            DispatchQueue.main.async {
                isGlobal = global
                status = ([summary] + lines).joined(separator: "\n")
                applying = false
            }
        }
    }

    private func applyAllTargets() {
        applying = true
        status = "Patching all..."
        DispatchQueue.global().async {
            var ctx = dsc_kwrite_ctx_t()

            let rc = dsc_kwrite_init(&ctx)
            guard rc == 0 else { finish("init failed (\(rc))"); return }

            let wr = dsc_kwrite_make_writable(&ctx)
            guard wr == 0 else {
                dsc_kwrite_destroy(&ctx)
                finish("make_writable failed (\(wr))")
                return
            }

            let bat = rgb(batteryColor)
            let tint = rgb(tintColor)

            let allTargets: [(String, String, (Float, Float, Float))] = [
                ("greenColor", bat),
                ("systemGreenColor", bat),
                ("systemBlueColor", tint),
                ("tintColor", tint),
                ("systemTealColor", tint),
                ("systemCyanColor", tint),
                ("systemIndigoColor", tint),
            ].map { ("UIColor", $0.0, $0.1) }

            var ok = 0
            for (cls, sel, c) in allTargets {
                let r = dsc_patch_color_at_method(&ctx, cls, sel, true,
                                                   c.0, c.1, c.2, 1.0)
                if r == 0 { ok += 1 }
            }

            dsc_kwrite_destroy(&ctx)

            DispatchQueue.main.async {
                status = "\(ok)/\(allTargets.count) system colors patched"
                applying = false
            }
        }
    }

    private func finish(_ msg: String) {
        DispatchQueue.main.async {
            status = msg
            applying = false
        }
    }

    private func rgb(_ color: Color) -> (Float, Float, Float) {
        let uic = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uic.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Float(r), Float(g), Float(b))
    }
}
