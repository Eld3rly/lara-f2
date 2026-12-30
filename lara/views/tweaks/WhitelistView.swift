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

    private func fileTypeName(_ mode: mode_t) -> String {
        switch mode & S_IFMT {
        case S_IFREG: return "regular"
        case S_IFDIR: return "directory"
        case S_IFLNK: return "symlink"
        case S_IFCHR: return "char"
        case S_IFBLK: return "block"
        case S_IFIFO: return "fifo"
        case S_IFSOCK: return "socket"
        default: return "other"
        }
    }

    private func describeStat(_ st: stat) -> String {
        "type=\(fileTypeName(st.st_mode)) mode=\(String(format: "0%o", st.st_mode)) size=\(st.st_size) uid=\(st.st_uid) gid=\(st.st_gid)"
    }

    private func listDirectory(_ path: String) -> String {
        errno = 0
        guard let dir = opendir(path) else {
            let e = errno
            return "opendir errno=\(e) \(String(cString: strerror(e)))"
        }
        defer { closedir(dir) }
        var entries: [String] = []
        while let ent = readdir(dir) {
            var nameBuf = ent.pointee.d_name
            let name = withUnsafePointer(to: &nameBuf) {
                $0.withMemoryRebound(to: CChar.self, capacity: 1024) {
                    String(cString: $0)
                }
            }
            if name == "." || name == ".." { continue }
            let child = path + "/" + name
            var cst = stat()
            let kind: String
            if lstat(child, &cst) == 0 {
                kind = "\(name)(\(fileTypeName(cst.st_mode)),\(String(format: "0%o", cst.st_mode & 0o7777)),\(cst.st_size)B)"
            } else {
                kind = name
            }
            entries.append(kind)
        }
        entries.sort()
        if entries.count > 64 {
            return entries.prefix(64).joined(separator: ", ") + ", ... (\(entries.count) entries)"
        }
        return entries.isEmpty ? "(empty)" : entries.joined(separator: ", ")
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
            let typeBits = current.st_mode & S_IFMT
            let wanted = typeBits | (current.st_mode & 0o777) | requiredBits
            _ = path.withCString { apfs_mod($0, wanted) }
            let after = statPath(path)?.0
            if let after, (after.st_mode & requiredBits) != requiredBits {
                log("chmod failed: \(path) \(describeStat(after)) wanted=\(String(format: "0%o", wanted))")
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
        log("\(misDirectory): lstat \(describeStat(st))")
        if st.st_mode & S_IFMT != S_IFDIR {
            log("\(misDirectory) is not a directory (\(describeStat(st)))")
            return nil
        }
        let elevated = elevate(misDirectory, st: st, requiredBits: 0o700)
        if elevated {
            log("\(misDirectory) contents: \(listDirectory(misDirectory))")
        }
        let result = body()
        if elevated || st.st_uid != getuid() || st.st_gid != getgid() {
            restore(misDirectory, st: st)
        }
        return result
    }

    private func readFileWithAccess(_ path: String) -> (data: Data?, missing: Bool, error: String?) {
        guard let (lst, err) = statPath(path) else {
            return (nil, false, "stat returned nil")
        }
        if err == ENOENT {
            return (nil, true, nil)
        }
        if err != 0 {
            return (nil, false, "lstat errno=\(err) \(String(cString: strerror(err)))")
        }
        log("\(path): lstat \(describeStat(lst))")

        // Follow symlinks for type/size diagnostics, but keep the ownership
        // snapshot so we can restore whatever lstat saw.
        var st = lst
        if (lst.st_mode & S_IFMT) == S_IFLNK {
            var linkBuf = [CChar](repeating: 0, count: 1024)
            let n = readlink(path, &linkBuf, linkBuf.count - 1)
            let target = n > 0 ? String(cString: linkBuf) : "?"
            log("\(path): symlink -> \(target)")
            var sst = stat()
            if stat(path, &sst) == 0 {
                st = sst
                log("\(path): symlink target \(describeStat(sst))")
            }
        }

        let isDir = (st.st_mode & S_IFMT) == S_IFDIR
        let isReg = (st.st_mode & S_IFMT) == S_IFREG
        let elevated = elevate(path, st: lst, requiredBits: isDir ? 0o700 : 0o600)
        defer { restore(path, st: lst) }
        guard elevated else {
            return (nil, false, "could not make path accessible")
        }

        if isDir {
            let listing = listDirectory(path)
            log("\(path): directory contents: \(listing)")
            return (nil, false, "path is a directory, not a plist file (entries: \(listing))")
        }
        if !isReg {
            return (nil, false, "path is \(fileTypeName(st.st_mode)), not a regular file")
        }

        errno = 0
        let fd = open(path, O_RDONLY)
        if fd < 0 {
            let e = errno
            log("\(path): open O_RDONLY errno=\(e) \(String(cString: strerror(e)))")
            return (nil, false, "open errno=\(e) \(String(cString: strerror(e)))")
        }
        defer { close(fd) }

        let limit = 2 * 1024 * 1024
        var data = Data()
        var buf = [UInt8](repeating: 0, count: 65536)
        while data.count < limit {
            let want = min(buf.count, limit - data.count)
            let n = read(fd, &buf, want)
            if n < 0 {
                let e = errno
                log("\(path): read errno=\(e) \(String(cString: strerror(e)))")
                return (nil, false, "read errno=\(e) \(String(cString: strerror(e)))")
            }
            if n == 0 { break }
            data.append(buf, count: n)
        }
        log("\(path): read \(data.count) bytes")
        return (data, false, nil)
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
                } else {
                    result[f.path] = "(failed to read: \(read.error ?? "unknown"))"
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

    private func writeRegularFile(path: String, data: Data) -> String {
        let clearRC = path.withCString { apfs_clear_immutable($0) }
        if clearRC != 0 {
            log("clear immutable \(path) rc=\(clearRC)")
        }
        errno = 0
        let fd = open(path, O_WRONLY | O_TRUNC)
        if fd < 0 {
            let e = errno
            log("\(path): open O_WRONLY errno=\(e) \(String(cString: strerror(e)))")
            return "open errno=\(e) \(String(cString: strerror(e)))"
        }
        defer { close(fd) }

        var total = 0
        let wroteAll = data.withUnsafeBytes { ptr -> Bool in
            guard let base = ptr.baseAddress else { return ptr.count == 0 }
            while total < ptr.count {
                let n = write(fd, base.advanced(by: total), ptr.count - total)
                if n <= 0 { return false }
                total += n
            }
            return true
        }
        if !wroteAll {
            let e = errno
            log("\(path): write errno=\(e) \(String(cString: strerror(e)))")
            return "write errno=\(e) \(String(cString: strerror(e)))"
        }
        if ftruncate(fd, off_t(data.count)) != 0 {
            let e = errno
            log("\(path): ftruncate errno=\(e) \(String(cString: strerror(e)))")
            return "truncate errno=\(e) \(String(cString: strerror(e)))"
        }
        return "ok (\(data.count) bytes)"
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
        log("patch: \(misDirectory): lstat \(describeStat(dirStat))")
        if dirStat.st_mode & S_IFMT != S_IFDIR {
            let msg = "\(misDirectory) is not a directory (\(describeStat(dirStat)))"
            log("patch: \(msg)")
            status = msg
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
        log("patch: \(misDirectory) contents: \(listDirectory(misDirectory))")

        var failures: [String] = []
        var patched = 0
        var missing = 0

        for f in files {
            guard let (lst, err) = statPath(f.path) else {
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
            log("patch: \(f.name): lstat \(describeStat(lst))")

            var st = lst
            if (lst.st_mode & S_IFMT) == S_IFLNK {
                var sst = stat()
                if stat(f.path, &sst) == 0 { st = sst }
            }
            if (st.st_mode & S_IFMT) == S_IFDIR {
                let elevated = elevate(f.path, st: lst, requiredBits: 0o700)
                let listing = listDirectory(f.path)
                if elevated { restore(f.path, st: lst) }
                let msg = "path is a directory, not a plist file (entries: \(listing))"
                log("\(f.name): \(msg)")
                failures.append("\(f.name): \(msg)")
                continue
            }
            if (st.st_mode & S_IFMT) != S_IFREG {
                let msg = "path is \(fileTypeName(st.st_mode)), not a regular file"
                log("\(f.name): \(msg)")
                failures.append("\(f.name): \(msg)")
                continue
            }
            guard elevate(f.path, st: lst, requiredBits: 0o600) else {
                failures.append("\(f.name): could not chown/chmod")
                continue
            }
            var result = writeRegularFile(path: f.path, data: data)
            if !result.hasPrefix("ok") {
                log("\(f.name): direct write failed (\(result)); trying vfs")
                let vfsOK = mgr.vfsoverwritewithdata(target: f.path, data: data)
                result = vfsOK ? "ok (vfs overwrite)" : "\(result), vfs overwrite failed"
            }
            restore(f.path, st: lst)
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
