//
//  SettingsView.swift
//  lara
//
//  Created by ruter on 29.03.26.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum method: String, CaseIterable {
    case vfs = "VFS"
    case sbx = "SBX"
    case hybrid = "Hybrid"
}

enum fmAppsDisplayMode: String, CaseIterable {
    case UUID = "UUID"
    case bundleID = "Bundle ID"
    case appName = "App Name"
}

enum logsdisplaymode: String, CaseIterable {
    case tabs = "In Tabs"
    case toolbar = "In Toolbar"
    case content = "Directly in ContentView"
}

/// Root of the Settings tab: inherits the animated aurora background and
/// hosts the navigation stack for every pushed screen.
struct SettingsTabView: View {
    @EnvironmentObject private var mgr: laramgr

    var body: some View {
        NavigationStack {
            SettingsView()
        }
        .laraScreen()
    }
}

struct SettingsView: View {
    @EnvironmentObject var mgr: laramgr
    @ObservedObject private var profileStore = TweakProfileStore.shared

    @AppStorage("selectedMethod") private var selectedMethod: method = .hybrid
    @AppStorage("skipSavedTweaksOnTap") private var skipReapply: Bool = false
    @AppStorage("keepAlive") private var keepAlive: Bool = false
    @AppStorage("stashKRW") private var stashKRW: Bool = false
    @AppStorage("keepSpringBoardRemoteCallAliveIOS16") private var keepSpringBoardRemoteCallAliveIOS16: Bool = false

    @State private var showkcachetips: Bool = false
    @State private var stashingKRWNow: Bool = false
    @State private var refreshingProfile: Bool = false
    @State private var showFiles: Bool = false

    @AppStorage("logsdisplaymode") private var selectedlogdisplaymode: logsdisplaymode = .toolbar
    @AppStorage("loggerNoBS") private var loggerNoBS: Bool = true

    @AppStorage("showFMInTabs") private var showFMInTabs: Bool = true
    @AppStorage("selectedFMAppsDisplayMode") private var selectedFMAppsDisplayMode: fmAppsDisplayMode = .appName
    @AppStorage("fmRecursiveSearch") private var fmRecursiveSearch: Bool = false

    @AppStorage("rcDockUnlimited") private var rcDockUnlimited: Bool = false
    @AppStorage("appLanguage") private var appLanguage: String = AppLanguage.system.rawValue

    var body: some View {
        List {
            Section {
                NavigationLink {
                    TweaksView(mgr: mgr)
                } label: {
                    SettingsHubRow(
                        icon: "paintbrush.pointed.fill",
                        tint: .purple,
                        title: L("Tweaks & Customization"),
                        subtitle: L("Effects, layout, apps, system and tools")
                    )
                }

                NavigationLink {
                    SavedTweaksDetailView(mgr: mgr)
                } label: {
                    SettingsHubRow(
                        icon: "bookmark.circle.fill",
                        tint: .green,
                        title: L("Saved Tweaks"),
                        subtitle: profileStore.activeCount > 0
                            ? LF("%d active", profileStore.activeCount)
                            : L("No saved tweaks")
                    )
                }

                Button {
                    showFiles = true
                } label: {
                    SettingsHubRow(
                        icon: "folder.fill",
                        tint: .blue,
                        title: L("File Manager"),
                        subtitle: L("Browse files with VFS / sandbox escape")
                    )
                }
                .buttonStyle(.plain)
            } header: {
                HeaderLabel(text: "Tools", icon: "square.grid.2x2.fill")
            } footer: {
                Text(L("Tweaks, Saved Tweaks and File Manager moved from the old bottom bar."))
            }
            .laraCardRow()

            Section {
                Toggle(isOn: $skipReapply) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Don't re-apply tweaks"))
                        Text(L("On the main screen, only initialize exploit / system / RemoteCall and skip saved tweak injection."))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .tint(LaraTheme.accent)
            } header: {
                HeaderLabel(text: "Main Screen", icon: "star.fill")
            }
            .laraCardRow()

            Section {
                AppInfoCell()
                NavigationLink("Credits", destination: CreditsView())
                NavigationLink("Device Report", destination: DeviceReportView())
            } header: {
                HeaderLabel(text: "About", icon: "info.circle")
            }
            .laraCardRow()

            Section {
                Button {
                    guard !refreshingProfile else { return }
                    refreshingProfile = true
                    RemoteProfileUpdater.shared.refreshProfile { ok, status in
                        DispatchQueue.main.async {
                            refreshingProfile = false
                            Alertinator.shared.alert(
                                title: ok ? "Profile refreshed" : "Profile refresh failed",
                                body: "status=\(status)",
                                showCancel: false
                            ) {}
                        }
                    }
                } label: {
                    HStack {
                        Text("Refresh profile")
                        Spacer()
                        if refreshingProfile { ProgressView() }
                    }
                }
                .disabled(refreshingProfile)
            } header: {
                HeaderLabel(text: "Profile", icon: "arrow.triangle.2.circlepath")
            }
            .laraCardRow()

            Section {
                Picker("", selection: $selectedMethod) {
                    ForEach(method.allCases, id: \.self) { method in
                        Text(L(method.rawValue)).tag(method)
                    }
                }
                .pickerStyle(.segmented)

                NavigationLink("Modify Offsets", destination: OffsetManagementView())
            } header: {
                HeaderLabel(text: "Exploit", icon: "ant")
            }
            .laraCardRow()

            Section {
                Picker("Language", selection: $appLanguage) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: appLanguage) { newValue in
                    AppLanguage.apply(newValue)
                    Alertinator.shared.alert(
                        title: "Language Changed",
                        body: "Restart lara to apply the new language.",
                        showCancel: false,
                        actionLabel: "OK"
                    ) {}
                }
            } header: {
                HeaderLabel(text: "Language", icon: "globe")
            } footer: {
                Text("Changes take effect after restarting lara.")
            }
            .laraCardRow()

            Section {
                Toggle("Keep Alive", isOn: $keepAlive)
                    .onChange(of: keepAlive) { _ in
                        if keepAlive {
                            if !kaenabled { toggleka() }
                        } else {
                            if kaenabled { toggleka() }
                        }
                    }
                Toggle("Disable Log Dividers", isOn: $loggerNoBS)
            } header: {
                HeaderLabel(text: "App", icon: "gearshape")
            } footer: {
                Text("If keep alive is enabled, the app will continue running even if it is minimized.")
            }
            .laraCardRow()

            Section {
                Picker("Display Mode", selection: $selectedFMAppsDisplayMode) {
                    ForEach(fmAppsDisplayMode.allCases, id: \.self) { mode in
                        Text(L(mode.rawValue)).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                Toggle("Recursive Search in File Manager", isOn: $fmRecursiveSearch)
                Toggle("Show File Manager in Tabs", isOn: $showFMInTabs)
            } header: {
                HeaderLabel(text: "File Manager", icon: "folder")
            } footer: {
                Text("Display Mode lets you change the way app folders get displayed in the file manager.")
            }
            .laraCardRow()

            #if !DISABLE_REMOTECALL
            Section {
                Toggle("Stash KRW primitives", isOn: $stashKRW)
                    .onChange(of: stashKRW) { enabled in
                        if enabled && isIOS16() {
                            Alertinator.shared.alert(
                                title: "iOS 16 Warning",
                                body: "Saving KRW on iOS 16 is currently unstable. If it fails, manually stash KRW a few more times."
                            )
                        }
                    }
                if isIOS16() {
                    Toggle("Keep SpringBoard RemoteCall alive in background", isOn: $keepSpringBoardRemoteCallAliveIOS16)
                    Text("Warning: If Lara exits while RemoteCall is active, SpringBoard may respring.")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(.red)

                    Button {
                        guard !stashingKRWNow else { return }
                        stashingKRWNow = true
                        mgr.stashKRWToLaunchd { success in
                            stashingKRWNow = false
                            if success {
                                Alertinator.shared.alert(
                                    title: "KRW Stashed",
                                    body: "KRW primitives were successfully stashed to launchd."
                                )
                            } else {
                                let error = mgr.rcLastError ?? "Please try manually stashing KRW a few more times."
                                Alertinator.shared.alert(
                                    title: "Failed to Stash KRW",
                                    body: error
                                )
                            }
                        }
                    } label: {
                        if stashingKRWNow {
                            HStack {
                                Text("Stashing KRW to launchd...")
                                Spacer()
                                ProgressView()
                            }
                        } else {
                            Text("Stash KRW to launchd now")
                        }
                    }
                    .disabled(!mgr.dsready || mgr.rcrunning || stashingKRWNow)
                }
                Toggle("Allow >10 dock icons", isOn: $rcDockUnlimited)
            } header: {
                HeaderLabel(text: "RemoteCall", icon: "syringe")
            }
            .laraCardRow()
            #endif
        }
        .laraScreen()
        .navigationTitle(L("Settings"))
        .navigationBarTitleDisplayMode(.large)
        .fullScreenCover(isPresented: $showFiles) {
            FileManagerSheet()
        }
    }
}

private struct SettingsHubRow: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.24))
                .frame(width: 36, height: 36)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tint)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct FileManagerSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            LaraAnimatedBackground()
            SantanderView(startPath: "/")
                .laraScreen()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
            }
            .padding(.top, 8)
            .padding(.trailing, 14)
        }
        .preferredColorScheme(.dark)
    }
}
