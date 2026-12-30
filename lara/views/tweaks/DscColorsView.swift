//
//  DscColorsView.swift
//  lara — Permanent status bar colors via shared cache patching.
//

import SwiftUI

struct DscColorsView: View {
    @ObservedObject var mgr: laramgr
    @State private var batteryColor: Color = .green
    @State private var wifiColor: Color = .white
    @State private var cellularColor: Color = .white
    @State private var status: String = ""
    @State private var isGlobal = false
    @State private var applying = false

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
                ColorPicker("Battery", selection: $batteryColor, supportsOpacity: false)
                ColorPicker("Wi-Fi", selection: $wifiColor, supportsOpacity: false)
                ColorPicker("Cellular", selection: $cellularColor, supportsOpacity: false)
            } header: {
                HeaderLabel(text: L("Colors"), icon: "paintpalette")
            }.laraCardRow()

            Section {
                Button {
                    applyColors()
                } label: {
                    HStack {
                        Label(L("Apply via DSC"), systemImage: "memorychip")
                        if applying {
                            Spacer()
                            ProgressView()
                        }
                    }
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
                Text("Patches UIColor methods in the dyld shared cache. Changes apply system-wide when sandbox is escaped (global), or to this process only (local).")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if !status.isEmpty {
                    Text(isGlobal ? "Mode: GLOBAL (MAP_SHARED)" : "Mode: LOCAL (runtime mapping)")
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
        status = "Initializing..."
        DispatchQueue.global().async {
            var ctx = dsc_kwrite_ctx_t()
            var lines: [String] = []

            let rc = dsc_kwrite_init(&ctx)
            guard rc == 0 else {
                finish("init failed (\(rc))")
                return
            }

            let wr = dsc_kwrite_make_writable(&ctx)
            guard wr == 0 else {
                dsc_kwrite_destroy(&ctx)
                finish("make_writable failed (\(wr))")
                return
            }

            let global = dsc_kwrite_is_global(&ctx)

            let bat = colorComponents(batteryColor)
            let wifi = colorComponents(wifiColor)
            let cell = colorComponents(cellularColor)

            // Try patching known UIColor class methods
            let targets: [(String, String, Bool, (Float, Float, Float))] = [
                ("UIColor", "greenColor", true, bat),
                ("UIColor", "systemGreenColor", true, bat),
                ("UIColor", "whiteColor", true, wifi),
            ]

            var patched = 0
            var failed = 0
            for (cls, sel, isClass, rgb) in targets {
                let r = dsc_patch_color_at_method(&ctx, cls, sel, isClass,
                                                   rgb.0, rgb.1, rgb.2, 1.0)
                if r == 0 {
                    patched += 1
                    lines.append("\(cls).\(sel): OK")
                } else {
                    failed += 1
                    lines.append("\(cls).\(sel): skip (\(r))")
                }
            }

            dsc_kwrite_destroy(&ctx)

            let mode = global ? "GLOBAL" : "LOCAL"
            let summary = "\(mode): \(patched) applied, \(failed) skipped"
            DispatchQueue.main.async {
                isGlobal = global
                status = ([summary] + lines).joined(separator: "\n")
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

    private func colorComponents(_ color: Color) -> (Float, Float, Float) {
        let uic = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uic.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Float(r), Float(g), Float(b))
    }
}
