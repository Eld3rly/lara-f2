//
//  ToolsView.swift
//  lara
//
//  Created by ruter on 04.04.26.
//

import SwiftUI

struct procentry: Identifiable, Hashable {
    let id = UUID()
    let pid: Int32
    let name: String
}

struct ToolsView: View {
    @ObservedObject private var mgr = laramgr.shared
    @State private var isaslr: Bool = aslrstate
    @State var showtoken: Bool = false
    @AppStorage("lara.sbx.issuedToken") private var token: String = ""
    @State private var issueclass: tokenclass = .rw
    @State private var issuepath: String = "/"
    @State private var uid: uid_t = getuid()
    @State private var pid: pid_t = getpid()
    @State private var status: String?
    @State private var crashname: String = "SpringBoard"
    @State private var dscResults: [String] = []
    @State private var dscRunning = false
    
    private enum tokenclass: String, CaseIterable, Identifiable {
        case read = "com.apple.app-sandbox.read"
        case write = "com.apple.app-sandbox.write"
        case rw = "com.apple.app-sandbox.read-write"

        var id: String { rawValue }

        var label: String {
            switch self {
            case .read: return "read"
            case .write: return "write"
            case .rw: return "read-write"
            }
        }
    }
    
    var body: some View {
        List {
            if !mgr.dsready {
                Section {
                    Text("Kernel R/W is not ready. Run the exploit first.")
                        .foregroundColor(.secondary)
                } header: {
                    Text("Status")
                }.laraCardRow()
            }

            Section {
                HStack {
                    Text("ASLR:")
                    
                    Spacer()
                    
                    Text(L(isaslr ? "enabled" : "disabled"))
                        .foregroundColor(isaslr ? Color.red : Color.green)
                        .monospaced()
                    
                    Button {
                        isaslr = aslrstate
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                
                Button {
                    toggleaslr()
                    isaslr = aslrstate
                } label: {
                    Text("Toggle ASLR")
                }
            } header: {
                Text("ASLR")
            } footer: {
                Text("Address Space Layout Randomization. Probably not useful for you.")
            }.laraCardRow()
            
            Section {
                Button("Respring") {
                    mgr.respring()
                }
                
                HStack {
                    Text("ourproc: ")
                    Spacer()
                    Text(mgr.dsready ? String(format: "0x%llx", ds_get_our_proc()) : "N/A")
                        .foregroundColor(.secondary)
                        .monospaced()
                }
                
                HStack {
                    Text("ourtask: ")
                    Spacer()
                    Text(mgr.dsready ? String(format: "0x%llx", ds_get_our_task()) : "N/A")
                        .foregroundColor(.secondary)
                        .monospaced()
                }
                
                HStack {
                    Text("UID:")

                    Spacer()

                    Text("\(uid)")
                        .font(.system(.body, design: .monospaced))
                        .foregroundColor(.secondary)

                    Button {
                        uid = getuid()
                        print(uid)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }

                HStack {
                    Text("PID:")
                    Spacer()

                    Text("\(pid)")
                        .font(.system(.body, design: .monospaced))
                        .foregroundColor(.secondary)

                    Button {
                        pid = getpid()
                        print(pid)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            } header: {
                Text("Process")
            }.laraCardRow()

            Section {
                HStack {
                    Text("Process: ")
                    Spacer()
                    TextField("e.g. SpringBoard", text: $crashname)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundColor(.secondary)
                        .monospaced()
                        .fixedSize(horizontal: true, vertical: false)
                }

                Button("Crash") {
                    crashname.withCString { cstr in
                        _ = crashproc(cstr)
                    }
                }
                .disabled(crashname.isEmpty)
            } header: {
                Text("Crasher")
            } footer: {
                Text("Crashes the selected process")
            }.laraCardRow()

            Section {
                Button {
                    if mgr.PPHelper() {
                        status = "Succeeded. Open the Pocket Poster app, open settings and tap Detect."
                    } else {
                        status = "Failed. Check logs."
                    }
                } label: {
                    Text("Pocket Poster Helper")
                }
                .disabled(!mgr.sbxready)
            } header: {
                Text("Pocket Poster")
            } footer: {
                Text("Get the needed hashes for Pocket Poster without the need of a PC.")
            }.laraCardRow()
            
            Section {
                HStack {
                    if showtoken {
                        Text(L(mgr.sbxready ? "tkn" : "No Saved Token."))
                            .foregroundColor(.secondary)
                            .monospaced()
                    } else {
                        if !token.isEmpty {
                            Text(token)
                                .foregroundColor(.secondary)
                                .monospaced()
                                .lineLimit(1)
                                .truncationMode(.middle)
                        } else {
                            Text("No Saved Token.")
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    Spacer()
                    
                    Button {
                        UIPasteboard.general.string = token.isEmpty ? nil : token
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .disabled(token.isEmpty)
                }
                .contextMenu {
                    if !token.isEmpty {
                        Button {
                            UIPasteboard.general.string = token
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                        }
                    }
                }

                HStack {
                    Text("Class:")
                    Spacer()

                    Picker(" ", selection: $issueclass) {
                        ForEach(tokenclass.allCases) { tokenClass in
                            Text(L(tokenClass.label)).tag(tokenClass)
                        }
                    }
                    .pickerStyle(.menu)
                }

                HStack {
                    Text("Path:")
                    Spacer()
                    
                    TextField("/", text: $issuepath)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundColor(.secondary)
                        .monospaced()
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Button {
                    token = mgr.sbxissuetoken(extClass: issueclass.rawValue, path: issuepath) ?? ""
                } label: {
                    Text("Issue Token")
                }
                .disabled(!mgr.sbxready)
            } header: {
                Text("Sandbox")
            }.laraCardRow()
            Section {
                Button {
                    dscRunning = true
                    dscResults = []
                    DispatchQueue.global().async {
                        var lines: [String] = []
                        var ctx = dsc_kwrite_ctx_t()
                        let rc = dsc_kwrite_init(&ctx)
                        if rc == 0 {
                            let mode = ctx.file_ready ? "FILE+RUNTIME" : "RUNTIME-ONLY"
                            lines.append("init: \(mode) | cache=\(String(format: "0x%llx", ctx.cache_base))")

                            var magic = [CChar](repeating: 0, count: 17)
                            dsc_kwrite_read(&ctx, 0, &magic, 16)
                            lines.append("header: \(String(cString: magic))")

                            var sym = dsc_symbol_t()
                            let sr = dsc_resolve_symbol(&ctx,
                                "/System/Library/Frameworks/UIKit.framework/UIKit",
                                "_OBJC_CLASS_$_UIColor", &sym)
                            if sr == 0 {
                                lines.append("UIColor: vmaddr=\(String(format: "0x%llx", sym.vmaddr)) off=\(String(format: "0x%llx", sym.file_offset))")
                                free(sym.name)
                            } else {
                                lines.append("UIColor: resolve failed (\(sr))")
                            }

                            let wr = dsc_kwrite_make_writable(&ctx)
                            if wr == 0 {
                                let mode = dsc_kwrite_is_global(&ctx) ? "GLOBAL" : "LOCAL"
                                lines.append("writable: YES (\(mode))")
                            } else if wr == -2 {
                                lines.append("writable: NO (VFS not ready)")
                            } else if wr == -3 {
                                lines.append("writable: NO (patchentryprot failed)")
                            } else {
                                lines.append("writable: NO (init error)")
                            }

                            dsc_kwrite_destroy(&ctx)
                        } else {
                            lines.append("init failed: \(rc)")
                        }
                        DispatchQueue.main.async {
                            dscResults = lines
                            dscRunning = false
                        }
                    }
                } label: {
                    HStack {
                        Text("Run DSC Test")
                        if dscRunning {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(dscRunning)

                ForEach(dscResults, id: \.self) { line in
                    Text(line)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(line.contains("failed") || line.contains("NO") ? .red : .green)
                }
            } header: {
                Text("Shared Cache kwrite")
            }.laraCardRow()
        }
        .navigationTitle("Tools")
        .alert("Status", isPresented: .constant(status != nil)) {
                Button("OK") { status = nil }
            } message: {
                Text(L(status ?? ""))
            }
        .onAppear {
            if mgr.dsready {
                getaslrstate()
                isaslr = aslrstate
            }
        }
    }
}
