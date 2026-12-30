import SwiftUI

struct DiagReportsView: View {
    @ObservedObject private var mgr = laramgr.shared
    @State private var working = false
    @State private var status: String?

    var body: some View {
        List {
            Section("Status") {
                Text(mgr.sbxready
                     ? "Ready. Diagnostic Reports cleanup uses the active sandbox escape."
                     : "Run the exploit and escape the sandbox first.")
                    .foregroundColor(.secondary)
                if let status, !status.isEmpty {
                    Text(status)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }

            Section {
                Button {
                    clear()
                } label: {
                    if working {
                        HStack {
                            Text("Clearing…")
                            Spacer()
                            ProgressView()
                        }
                    } else {
                        Text("Clear Diagnostic Reports")
                    }
                }
                .disabled(working || !mgr.sbxready)
            } footer: {
                Text("Empties the system CrashReporter, DiagnosticReports, Analytics, RTCReporting and analytics database logs. The folders themselves are kept and their ownership and modes are restored.")
            }
        }
        .navigationTitle("Diagnostic Reports")
    }

    private func clear() {
        guard !working else { return }
        working = true
        status = nil
        DispatchQueue.global(qos: .userInitiated).async {
            var removed: UInt64 = 0
            var failed: UInt64 = 0
            let ok = diagnostic_reports_clear(&removed, &failed)
            DispatchQueue.main.async {
                working = false
                if ok {
                    status = "Removed \(removed) item\(removed == 1 ? "" : "s")."
                } else {
                    status = "Cleanup failed (removed \(removed), failed \(failed)). Check logs."
                }
            }
        }
    }
}

struct ANECacheView: View {
    @ObservedObject private var mgr = laramgr.shared
    @State private var stats = ane_cache_stats_t()
    @State private var scanning = false
    @State private var cleaning = false
    @State private var status: String?
    @State private var showCleanConfirm = false

    private var ready: Bool { mgr.dsready && mgr.sbxready }

    private var cleanableBytes: UInt64 {
        stats.lara_clone_bytes + stats.lara_asset_bytes + stats.container_bytes
    }

    var body: some View {
        List {
            Section("Status") {
                Text(ready
                     ? "Ready. Uses kernel R/W + sandbox escape to inspect aned's protected cache."
                     : "Run the exploit, initialize VFS/System, and finish the sandbox escape first.")
                    .foregroundColor(.secondary)
                if let status, !status.isEmpty {
                    Text(status)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }.laraCardRow()

            Section(header: HeaderLabel(text: "Storage", icon: "internaldrive")) {
                statRow(title: "ANE DataVault total",
                        value: stats.ane_vfs_available != 0
                            ? cyFormatBytes(stats.ane_total_bytes)
                            : "Unavailable",
                        detail: stats.ane_vfs_available != 0
                            ? "\(stats.ane_total_files) files\(stats.ane_scan_complete == 0 ? " · scan limited" : "")"
                            : "Kernel R/W / VFS naming cache unavailable")
                statRow(title: "Lara ANE clones (cleanable)",
                        value: cyFormatBytes(stats.lara_clone_bytes),
                        detail: "\(stats.lara_clone_entries) clone package\(stats.lara_clone_entries == 1 ? "" : "s")")
                statRow(title: "Lara ANE model cache (cleanable)",
                        value: cyFormatBytes(stats.lara_asset_bytes),
                        detail: "\(stats.lara_asset_entries) com.roooot.lara* cache dir\(stats.lara_asset_entries == 1 ? "" : "s")")
                statRow(title: "Other ANE clones (kept)",
                        value: cyFormatBytes(stats.other_clone_bytes),
                        detail: "Not touched by cleanup")
                statRow(title: "App container leftovers",
                        value: cyFormatBytes(stats.container_bytes),
                        detail: "\(stats.container_files) file\(stats.container_files == 1 ? "" : "s") in krw_tmp / krw_leak / krw-models")
            }.laraCardRow()

            Section {
                Button {
                    scan()
                } label: {
                    HStack {
                        Label("Scan ANE Cache", systemImage: "magnifyingglass")
                        Spacer()
                        if scanning { ProgressView() }
                    }
                }
                .disabled(scanning || cleaning || !ready)

                Button(role: .destructive) {
                    showCleanConfirm = true
                } label: {
                    HStack {
                        Label("Clean Lara ANE Cache", systemImage: "trash")
                        Spacer()
                        if cleaning { ProgressView() }
                    }
                }
                .disabled(scanning || cleaning || !ready)
            } header: {
                HeaderLabel(text: "Actions", icon: "wrench.and.screwdriver")
            } footer: {
                Text("Cleanup removes only lara-created ANE clone packages (lara-* and legacy NNNN-kr/krb/kw/krw/zero/max/exact/read-UUID .anepackage inside aned's clones folder), lara-owned ModelAssetsCache directories (com.roooot.lara*) and app-container krw_tmp, krw_leak, debug_leak_* and krw-models leftovers. System/Apple ANE models and other apps' entries are never touched. Existing purgeable cache may also be reclaimed by iOS after the device idles on charger + Wi-Fi + locked screen.")
            }.laraCardRow()
        }
        .navigationTitle("ANE Cache")
        .task {
            if ready { scan() }
        }
        .alert("Clean Lara ANE Cache?", isPresented: $showCleanConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Clean", role: .destructive) { clean() }
        } message: {
            Text("This deletes only lara-owned ANE clone packages, lara ModelAssetsCache directories and app-container work files. System ANE models are kept. Continue?")
        }
    }

    @ViewBuilder
    private func statRow(title: String, value: String, detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text(value)
                .font(.system(.body, design: .monospaced))
                .foregroundColor(.secondary)
        }
    }

    private func scan() {
        guard ready, !scanning, !cleaning else { return }
        scanning = true
        status = "Scanning…"
        DispatchQueue.global(qos: .userInitiated).async {
            var out = ane_cache_stats_t()
            _ = ane_cache_scan(&out)
            DispatchQueue.main.async {
                stats = out
                scanning = false
                if out.ane_vfs_available == 0 {
                    status = mgr.dsready
                        ? "Scanned app container only; ANE DataVault requires VFS namecache/kernel R/W."
                        : "Scanned app container only; run exploit for ANE DataVault."
                } else {
                    status = "Scan complete."
                }
            }
        }
    }

    private func clean() {
        guard ready, !cleaning else { return }
        cleaning = true
        status = "Cleaning lara ANE cache…"
        DispatchQueue.global(qos: .userInitiated).async {
            var out = ane_cache_stats_t()
            let rc = ane_cache_clean(&out)
            var after = ane_cache_stats_t()
            _ = ane_cache_scan(&after)
            DispatchQueue.main.async {
                stats = after
                cleaning = false
                if rc != 0 {
                    status = "Cleanup failed: kernel R/W or VFS not ready."
                } else {
                    let fail = out.failed_items == 0 ? "" : ", failed \(out.failed_items) item\(out.failed_items == 1 ? "" : "s")"
                    status = "Cleaned \(cyFormatBytes(out.cleaned_bytes)) (\(out.cleaned_items) items\(fail))."
                }
            }
        }
    }
}
