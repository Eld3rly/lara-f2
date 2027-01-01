//
//  DscColorsView.swift
//  lara — Permanent status bar colors via per-app RemoteCall injection.
//  Creates a temporary RemoteCall for each running UIKit app, applies
//  CAFilter status bar colors, then monitors for newly launched apps.
//

import SwiftUI

struct DscColorsView: View {
    @ObservedObject var mgr: laramgr

    @AppStorage("statusTintWiFi") private var wifiHex = "#39D5FF"
    @AppStorage("statusTintCellular") private var cellHex = "#A783FF"
    @AppStorage("statusTintNetwork") private var netHex = "#FFB755"
    @AppStorage("statusTintBattery") private var batHex = "#4BDF88"

    @State private var status: String = ""
    @State private var applying = false
    @State private var injectorActive = false
    @State private var classDump: String = ""

    var body: some View {
        List {
            if !mgr.rcready {
                Section {
                    Text("Run the exploit and initialize RemoteCall first.")
                        .foregroundColor(.secondary)
                } header: { Text("Status") }.laraCardRow()
            }

            Section {
                hexColorRow("Wi-Fi / Signal", hex: $wifiHex)
                hexColorRow("Cellular", hex: $cellHex)
                hexColorRow("Network Text + Icons", hex: $netHex)
                hexColorRow("Battery", hex: $batHex)
            } header: {
                HeaderLabel(text: L("Status Bar Colors"), icon: "paintpalette")
            }.laraCardRow()

            Section {
                Button {
                    applyAllApps()
                } label: {
                    HStack {
                        Label(L("Apply (All Apps)"), systemImage: "app.connected.to.app.below.fill")
                        if applying { Spacer(); ProgressView() }
                    }
                }
                .disabled(!mgr.rcready || applying)

                Button(role: .destructive) {
                    stopAllApps()
                } label: {
                    Label(L("Stop & Restore"), systemImage: "arrow.uturn.backward")
                }
                .disabled(!injectorActive)

                if !status.isEmpty {
                    Text(status)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(statusColor)
                }
            } header: {
                HeaderLabel(text: L("Per-App Injection"), icon: "memorychip")
            } footer: {
                Text("Creates a RemoteCall into each running app and applies CAFilter colors. Monitors for new apps every 5s. Colors persist until the app is killed.")
                    .font(.caption2)
            }.laraCardRow()

            Section {
                Button("Dump Status Bar Classes") { dumpClasses() }
                if !classDump.isEmpty {
                    Text(classDump)
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                }
            } header: {
                HeaderLabel(text: L("Diagnostics"), icon: "ladybug")
            }.laraCardRow()
        }
        .navigationTitle("Status Bar Colors")
        .onAppear { injectorActive = app_injector_active() }
    }

    private var statusColor: Color {
        if status.contains("Active") || status.contains("Applied") || status.contains("Injecting") { return .green }
        if status.contains("failed") || status.contains("error") { return .red }
        return .orange
    }

    @ViewBuilder
    private func hexColorRow(_ label: String, hex: Binding<String>) -> some View {
        HStack {
            Text(label)
            Spacer()
            Circle()
                .fill(Color(hex: hex.wrappedValue))
                .frame(width: 20, height: 20)
            TextField("#RRGGBB", text: hex)
                .textFieldStyle(.roundedBorder)
                .frame(width: 100)
                .font(.system(.caption, design: .monospaced))
        }
    }

    private func applyAllApps() {
        guard let sbProc = mgr.sbProc else {
            status = "SpringBoard RemoteCall not ready"
            return
        }
        applying = true
        status = "Starting per-app injection..."

        let palette: [String: String] = [
            "wifi": wifiHex,
            "cellular": cellHex,
            "network": netHex,
            "battery": batHex
        ]
        let json = (try? JSONSerialization.data(withJSONObject: palette))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"

        DispatchQueue.global(qos: .userInitiated).async {
            app_injector_start(sbProc, json)
            DispatchQueue.main.async {
                applying = false
                injectorActive = true
                pollStatus()
            }
        }
    }

    private func stopAllApps() {
        app_injector_stop()
        injectorActive = false
        status = "Stopped"
    }

    private func pollStatus() {
        guard injectorActive else { return }
        status = app_injector_status() ?? "..."
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if self.injectorActive { self.pollStatus() }
        }
    }

    private func dumpClasses() {
        DispatchQueue.global().async {
            let classes = [
                "_UIStatusBarWifiSignalView",
                "_UIStatusBarSignalView",
                "_UIStatusBarCellularSignalView",
                "_UIStatusBarCellularNetworkTypeView",
                "_UIBatteryView",
                "_UIStatusBarForegroundView",
                "_UIStatusBarForegroundStyleAttributes",
                "_UIStatusBarStyleAttributes",
                "_UIStatusBarItemView",
                "_UIStatusBarDisplayItemView"
            ]
            var output = ""
            for cls in classes {
                if let cStr = dsc_dump_class_methods(cls) {
                    output += String(cString: cStr) + "\n"
                    free(cStr)
                } else {
                    output += "\(cls): NOT FOUND\n"
                }
            }
            DispatchQueue.main.async { classDump = output }
        }
    }
}

private extension Color {
    init(hex: String) {
        var h = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if h.hasPrefix("#") { h = String(h.dropFirst()) }
        guard h.count == 6, let v = UInt64(h, radix: 16) else { self = .white; return }
        self.init(red: Double((v >> 16) & 0xFF) / 255.0,
                  green: Double((v >> 8) & 0xFF) / 255.0,
                  blue: Double(v & 0xFF) / 255.0)
    }
}
