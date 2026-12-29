//
//  TweaksView.swift
//  lara
//
//  Created by lunginspector on 5/3/26.
//

import SwiftUI

struct TweaksView: View {
    @AppStorage("logsdisplaymode") private var selectedlogsdisplaymode: logsdisplaymode = .toolbar
    @ObservedObject var mgr: laramgr
    
    var body: some View {
        List {
                Section {
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 46, height: 46)
                            .overlay(Image(systemName: "paintbrush.pointed.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(L("Tweaks & Customization")).font(.headline)
                            Text(L("Effects, layout, apps, system and tools"))
                                .font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 4)
                }
                .laraCardRow()

                Section {
                    if let next = TweakProfileStore.shared.nextRecommendedPhase {
                        NavigationLink(destination: SavedTweaksDetailView(mgr: mgr)) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("Apply Saved Tweaks")).fontWeight(.semibold)
                                    Text(L("One tap: exploit → system → RemoteCall → tweaks"))
                                        .font(.caption).foregroundColor(.secondary)
                                }
                            } icon: {
                                Image(systemName: "play.circle.fill").foregroundStyle(.green)
                            }
                        }
                    } else {
                        NavigationLink("Saved Tweaks", destination: SavedTweaksDetailView(mgr: mgr))
                    }
                }
                .laraCardRow()

                deviceTools.disabled(!mgr.dsready || mgr.sceneTransitioning)
            }
            .laraScreen()
            .navigationTitle(L("Tweaks"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if selectedlogsdisplaymode == .toolbar {
                        Button(action: {
                            mgr.showLogs.toggle()
                        }) {
                            Image(systemName: "terminal")
                        }
                    }
                }
            }
    }

    @ViewBuilder private var deviceTools: some View {
        Section(header: HeaderLabel(text: "SpringBoard", icon: "house")) {
            NavigationLink("Effects & Customization", destination: EffectsView(mgr: mgr))
            NavigationLink("Liquid Glass", destination: LiquidGlassView())
                .disabled(!mgr.vfsready)
            NavigationLink("SpringBoard Customizer", destination: SpringBoardView(mgr: mgr))
                .disabled(!mgr.vfsready)
            NavigationLink("Fluidity", destination: FluidityTweakView(mgr: mgr))
                .disabled(!mgr.rcready)
        }.laraCardRow()

        Section(header: HeaderLabel(text: "Lock Screen", icon: "lock")) {
            NavigationLink("Passcode Theme", destination: PasscodeView(mgr: mgr))
                .disabled(!mgr.sbxready)
        }.laraCardRow()

        Section(header: HeaderLabel(text: "Apps", icon: "app")) {
            NavigationLink("Card Overwrite", destination: CardView())
                .disabled(!mgr.vfsready)
            NavigationLink("App Decrypt", destination: DecryptView())
                .disabled(!mgr.sbxready)
            NavigationLink("3 App Bypass", destination: AppsView())
                .disabled(!mgr.sbxready)
            NavigationLink("Unblacklist", destination: WhitelistView())
                .disabled(!mgr.sbxready)
            NavigationLink("JIT Enabler", destination: JitView())
                .disabled(!mgr.sbxready)
            NavigationLink(L("Camera Tweaks"), destination: CameraTweaksView(mgr: mgr))
                .disabled(!mgr.sbxready && !mgr.vfsready)
        }.laraCardRow()

        Section(header: HeaderLabel(text: "User Interface", icon: "eye")) {
            NavigationLink(L("Animation Tweaks"), destination: AnimationTweaksView(mgr: mgr))
                .disabled(!mgr.sbxready && !mgr.vfsready)
            NavigationLink("dirtyZero", destination: dirtyZeroView())
                .disabled(!mgr.vfsready)
            NavigationLink("Show Hidden Icons", destination: ShowHiddenIconsView(mgr: mgr))
                .disabled(!mgr.sbxready && !mgr.vfsready)
            NavigationLink("MobileGestalt", destination: GestaltView(mgr: mgr))
                .disabled(!mgr.sbxready)
            NavigationLink("Font Overwrite", destination: FontPicker(mgr: mgr))
                .disabled(!mgr.vfsready)
            NavigationLink("SystemColor Patcher", destination: SystemColor(mgr: mgr))
                .disabled(!mgr.sbxready || !mgr.vfsready)
        }.laraCardRow()

        Section(header: HeaderLabel(text: "System", icon: "gear")) {
            NavigationLink(L("System Tweaks"), destination: SystemTweaksView(mgr: mgr))
                .disabled(!mgr.sbxready && !mgr.vfsready)
            NavigationLink(L("Flag Flipper"), destination: FeatureFlagsView(mgr: mgr))
                .disabled(!mgr.sbxready && !mgr.vfsready)
            NavigationLink("VarClean", destination: VarCleanView())
                .disabled(!mgr.sbxready)
            NavigationLink("Custom Overwrite", destination: CustomView(mgr: mgr))
                .disabled(!mgr.vfsready)
            NavigationLink("OTA Updates", destination: OTAView(mgr: mgr))
            NavigationLink("Screen Time", destination: ScreenTimeView(mgr: mgr))
        }.laraCardRow()

        Section(header: HeaderLabel(text: "Cyanide Ports", icon: "shippingbox")) {
            NavigationLink("Home / SpringBoard / Lock Screen", destination: CyanideHomeTweaksView(mgr: mgr))
                .disabled(!mgr.dsready)
            NavigationLink("Status / Theming / System", destination: CyanideStatusHubView(mgr: mgr))
                .disabled(!mgr.dsready)
            NavigationLink("Tools & JS Tweaks", destination: CyanideToolsView())
                .disabled(!mgr.dsready)
        }.laraCardRow()

        Section(header: HeaderLabel(text: "Broken", icon: "exclamationmark.triangle.fill")) {
            NavigationLink("DarkBoard", destination: DarkBoardView())
                .disabled(true)
        }.laraCardRow()

        NavigationLink("Extra Tools", destination: ToolsView())
    }
}
