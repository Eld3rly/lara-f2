//
//  WhitelistView.swift
//  lara
//
//  Created by ruter on 29.03.26.
//

import SwiftUI
import Darwin

struct WhitelistView: View {
    @ObservedObject private var mgr = laramgr.shared

    private struct wlfile: Identifiable {
        let id = UUID()
        let name: String
        let path: String
    }

    private let misDirectory = "/private/var/db/MobileIdentityData"
    private let files: [wlfile] = [
        .init(name: "Rejections.plist", path: "/private/var/db/MobileIdentityData/Rejections.plist"),
        .init(name: "AuthListBannedUpps.plist", path: "/private/var/db/MobileIdentityData/AuthListBannedUpps.plist"),
        .init(name: "AuthListBannedCdHashes.plist", path: "/private/var/db/MobileIdentityData/AuthListBannedCdHashes.plist"),
    ]

    @State private var contents: [String: String] = [:]
    @State private var status: String?
    @State private var patching = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        loadall()
                    } label: {
                        if patching {
                            HStack {
                                ProgressView()
                                Text("Working...")
                            }
                        } else {
                            Text("Refresh")
                        }
                    }
                    .disabled(!mgr.sbxready || patching)

                    Button("Patch (Empty Plist)") {
                        patchall()
                    }
                    .disabled(!mgr.sbxready || patching)
                } header: {
                    Text("Actions")
                } footer: {
                    Text("Overwrites MobileIdentityData blacklist files with an empty plist.")
                }.laraCardRow()

                ForEach(files) { f in
                    Section {
                        ScrollView {
                            Text(contents[f.path] ?? L("(not loaded)"))
                                .font(.system(size: 13, design: .monospaced))
                                .textSelection(.enabled)
                        }
                        .frame(minHeight: 120)
                    } header: {
                        Text(f.name)
                    } footer: {
                        Text(f.path)
                    }.laraCardRow()
                }
            }
            .navigationTitle("Whitelist")
            .alert("Status", isPresented: .constant(status != nil)) {
                Button("OK") { status = nil }
            } message: {
                Text(L(status ?? ""))
            }
            .onAppear {
                if mgr.sbxready {
                    loadall()
                }
            }
        }
    }

    // MARK: - MobileIdentityData access ladder

    private func log(_ message: String) {
        print("[unblacklist] \(message)")
        fflush(stdout)
    }

    private func statPath(_ path: String) -> (stat, Int32)? {
        var st = stat()
        errno = 0
        if lstat(path, &st) == 0 { return (st, 0) }
        return (st, errno)
    }

    /// /private/var/db/MobileIdentityData and its files are root-owned; the
    /// sandbox escape drops the seatbelt profile but does not grant DAC
    /// permission. Hand the vnode to mobile through apfs_own/apfs_mod so the
    /// app can actually read and patch it, then restore the original owner.
    private func elevate(_ path: String, st: stat, requiredBits: mode_t) -> Bool {
        let uid = getuid()
        let gid = getgid()
        if st.st_uid != uid || st.st_gid != gid {
            guard mgr.apfsown(path: path, uid: UInt32(uid), gid: UInt32(gid)) else {
                log("chown failed: \(path)")
                return false
            }
        }
        let current = statPath(path)?.0 ?? st
        if (current.st_mode & requiredBits) != requiredBits {
            let typeBits = st.st_mode & S_IFMT
            let wanted = typeBits | (st.st_mode & 0o777) | requiredBits
            _ = path.withCString { apfs_mod($0, wanted) }
            let after = statPath(path)?.0
            if let after, (after.st_mode & requiredBits) != requiredBits {
                log("chmod failed: \(path) mode=\(String(after.st_mode, radix: 8))")
                return false
            }
        }
        return true
    }

    private func restore(_ path: String, st: stat) {
        _ = mgr.apfsown(path: path, uid: UInt32(st.st_uid), gid: UInt32(st.st_gid))
        _ = path.withCString { apfs_mod($0, st.st_mode) }
    }

    private func withMISDirectory<T>(_ body: () -> T) -> T? {
        guard let (st, err) = statPath(misDirectory) else { return nil }
        if err != 0 {
            log("lstat \(misDirectory) failed: errno=\(err) \(String(cString: strerror(err)))")
            return nil
        }
        if st.st_mode & S_IFMT != S_IFDIR {
            log("\(misDirectory) is not a directory")
            return nil
        }
        let elevated = elevate(misDirectory, st: st, requiredBits: 0o700)
        let result = body()
        if elevated || st.st_uid != getuid() || st.st_gid != getgid() {
            restore(misDirectory, st: st)
        }
        return result
    }

    private func readFileWithAccess(_ path: String) -> (data: Data?, missing: Bool, error: String?) {
        guard let (st, err) = statPath(path) else {
            return (nil, false, "stat returned nil")
        }
        if err == ENOENT {
            return (nil, true, nil)
        }
        if err != 0 {
            return (nil, false, "lstat errno=\(err) \(String(cString: strerror(err)))")
        }
        let elevated = elevate(path, st: st, requiredBits: 0o600)
        defer { restore(path, st: st) }
        guard elevated else {
            return (nil, false, "could not make root-owned file accessible")
        }
        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe)
            let limited = data.count > 2 * 1024 * 1024 ? Data(data.prefix(2 * 1024 * 1024)) : data
            return (limited, false, nil)
        } catch {
            return (nil, false, "read errno=\(errno) \(error.localizedDescription)")
        }
    }

    // MARK: - Actions

    private func loadall() {
        guard mgr.sbxready else {
            status = "sandbox escape not ready"
            return
        }
        patching = true
        defer { patching = false }
        let next = withMISDirectory { () -> [String: String] in
            var result: [String: String] = [:]
            for f in files {
                let read = readFileWithAccess(f.path)
                if read.missing {
                    result[f.path] = "(missing on this iOS build)"
                    log("\(f.name): missing (ENOENT)")
                } else if let data = read.data {
                    result[f.path] = render(data: data)
                    log("\(f.name): read \(data.count) bytes")
                } else {
                    result[f.path] = "(failed to read: \(read.error ?? "unknown"))"
                    log("\(f.name): \(read.error ?? "read failed")")
                }
            }
            return result
        }
        if let next {
            contents = next
        } else {
            var missing: [String: String] = [:]
            for f in files {
                missing[f.path] = "(MobileIdentityData directory not found or inaccessible)"
            }
            contents = missing
        }
    }

    private func patchall() {
        guard mgr.sbxready else {
            status = "sandbox escape not ready"
            return
        }
        patching = true
        defer { patching = false }

        guard let data = try? PropertyListSerialization.data(
            fromPropertyList: [:],
            format: .xml,
            options: 0
        ) else {
            status = "failed to build empty plist"
            return
        }

        guard let (dirStat, dirErr) = statPath(misDirectory), dirErr == 0 else {
            status = "MobileIdentityData directory not found"
            return
        }
        let dirElevated = elevate(misDirectory, st: dirStat, requiredBits: 0o700)
        defer {
            if dirElevated || dirStat.st_uid != getuid() || dirStat.st_gid != getgid() {
                restore(misDirectory, st: dirStat)
            }
        }
        guard dirElevated else {
            status = "Failed to get access to MobileIdentityData directory"
            return
        }

        var failures: [String] = []
        var patched = 0
        var missing = 0

        for f in files {
            guard let (st, err) = statPath(f.path) else {
                failures.append("\(f.name): stat failed")
                continue
            }
            if err == ENOENT {
                missing += 1
                log("\(f.name): missing, skipped")
                continue
            }
            if err != 0 {
                failures.append("\(f.name): lstat errno=\(err)")
                continue
            }
            guard elevate(f.path, st: st, requiredBits: 0o600) else {
                failures.append("\(f.name): could not chown/chmod")
                continue
            }
            let result = sbxwrite(path: f.path, data: data)
            restore(f.path, st: st)
            if result.hasPrefix("ok") {
                patched += 1
                log("\(f.name): patched (\(result))")
            } else {
                failures.append("\(f.name): \(result)")
                log("\(f.name): patch failed (\(result))")
            }
        }

        if failures.isEmpty {
            if patched == 0 {
                status = missing > 0
                    ? "No MobileIdentityData plist files exist on this iOS build."
                    : "No files patched."
            } else {
                status = "Patched \(patched) file(s)!"
            }
        } else {
            status = "Failed to patch: \(failures.joined(separator: ", "))"
        }

        loadall()
    }

    private func sbxwrite(path: String, data: Data) -> String {
        let result = mgr.lara_overwritefile(target: path, data: data, fallback_vfs: true)
        return result.message
    }

    private func render(data: Data) -> String {
        if let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
           let xmlData = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0),
           let xml = String(data: xmlData, encoding: .utf8) {
            return xml
        }

        if let s = String(data: data, encoding: .utf8) {
            return s
        }

        let maxBytes = min(data.count, 4096)
        let hex = data.prefix(maxBytes).map { String(format: "%02x", $0) }.joined(separator: " ")
        if data.count > maxBytes {
            return hex + "\n... (\(data.count) bytes total)"
        }
        return hex
    }
}
