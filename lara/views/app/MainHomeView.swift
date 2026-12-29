//
//  MainHomeView.swift
//  Better lara-f2
//
//  Figma-inspired one-tap main screen:
//  idle -> tap -> exploit -> system -> RemoteCall -> saved tweaks -> done.
//

import SwiftUI
import UIKit

struct MainHomeView: View {
    @ObservedObject var mgr: laramgr
    @ObservedObject private var store = TweakProfileStore.shared
    @StateObject private var flow: MainFlowController
    @AppStorage("skipSavedTweaksOnTap") private var skipReapply: Bool = false
    @AppStorage("selectedMethod") private var selectedMethod: method = .hybrid

    init(mgr: laramgr) {
        self.mgr = mgr
        _flow = StateObject(wrappedValue: MainFlowController(mgr: mgr))
    }

    private var systemInitialized: Bool {
        guard mgr.dsready else { return false }
        let vfsOK = !(selectedMethod == .vfs || selectedMethod == .hybrid) || mgr.vfsready
        let sbxOK = !(selectedMethod == .sbx || selectedMethod == .hybrid) || mgr.sbxready
        return vfsOK && sbxOK
    }

    private var idleSubtitle: String {
        if systemInitialized {
            return skipReapply
                ? L("Tap to connect RemoteCall")
                : L("Tap to connect RemoteCall and re-apply tweaks")
        }
        if mgr.dsready { return L("Tap to continue setup") }
        return skipReapply
            ? L("Tap to start exploit")
            : L("Tap to start exploit and re-apply tweaks")
    }

    private var systemStatusLine: String {
        if systemInitialized {
            if mgr.rcready { return L("System initialized") + " · " + L("RemoteCall ready") }
            return L("System initialized")
        }
        if mgr.dsready { return L("Exploit active") }
        return L("Starting up")
    }

    var body: some View {
        ZStack {
            switch flow.stage {
            case .idle:
                idleLayout
            case .failed, .running, .done:
                activeLayout
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            flow.handleForeground(mgr: mgr)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            flow.handleForeground(mgr: mgr)
        }
        .onChange(of: mgr.appInBackground) { inBackground in
            if inBackground {
                flow.handleBackground()
            } else {
                flow.handleForeground(mgr: mgr)
            }
        }
        .onChange(of: mgr.dsready) { ready in
            if ready {
                flow.handleForeground(mgr: mgr)
            }
        }
        .onChange(of: flow.stage) { newStage in
            if newStage != .idle {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
    }

    // MARK: - Idle

    private var idleLayout: some View {
        VStack(spacing: 0) {
            credit
                .padding(.top, 6)

            Button {
                flow.start(mgr: mgr, store: store, skipReapply: skipReapply)
            } label: {
                VStack(spacing: 12) {
                    Spacer(minLength: 10)

                    Text("Better Lara")
                        .font(.system(size: 58, weight: .black, design: .default))
                        .tracking(-1.6)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.38), radius: 18, y: 6)
                        .padding(.horizontal, 8)

                    Text(idleSubtitle)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)

                    if systemInitialized || mgr.rcready {
                        statusPill
                            .padding(.top, 4)
                    }

                    if let error = flow.lastError, !error.isEmpty {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.42))
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .padding(.horizontal, 28)
                            .padding(.top, 6)
                    }

                    Spacer(minLength: 10)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Better Lara"))
            .accessibilityHint(Text(idleSubtitle))

            toggleRow
                .padding(.horizontal, 26)
                .padding(.bottom, 10)
        }
    }

    private var credit: some View {
        Text("with ❤️ by eld3rly")
            .font(.system(size: 11, weight: .medium))
            .tracking(0.4)
            .foregroundStyle(.white.opacity(0.32))
            .frame(maxWidth: .infinity)
            .accessibilityLabel(Text("with love by eld3rly"))
    }

    private var statusPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(systemInitialized ? Color.green : Color.orange)
                .frame(width: 7, height: 7)
            Text(systemInitialized ? L("System initialized") : L("Exploit active"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.82))
            if systemInitialized {
                Text("·")
                    .foregroundStyle(.white.opacity(0.35))
                Text(mgr.rcready ? L("RemoteCall ready") : L("RemoteCall inactive"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.075), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private var toggleRow: some View {
        HStack(spacing: 12) {
            Spacer(minLength: 0)
            Text(L("Don't re-apply tweaks"))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.86))
            Toggle("", isOn: $skipReapply)
                .labelsHidden()
                .tint(LaraTheme.accent)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Running / Done / Failed

    private var activeLayout: some View {
        VStack(alignment: .leading, spacing: 14) {
            credit
                .padding(.top, 6)

            Text("Better Lara")
                .font(.system(size: 44, weight: .black, design: .default))
                .tracking(-1.3)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 5)

            HStack(spacing: 7) {
                Circle()
                    .fill(systemInitialized ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text(systemStatusLine)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
                if flow.isRestoring {
                    Text("· " + L("Restoring RemoteCall…"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.48))
                        .lineLimit(1)
                }
            }

            logCard

            bottomAction
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var bottomAction: some View {
        switch flow.stage {
        case .done:
            VStack(spacing: 10) {
                if flow.needsRespring {
                    Button {
                        mgr.respring()
                    } label: {
                        LaraSecondaryCapsule(title: L("Respring"))
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    flow.deactivate(mgr: mgr)
                } label: {
                    LaraPrimaryCapsule(L("Deactivate"))
                }
                .buttonStyle(.plain)
            }
        case .failed:
            VStack(spacing: 10) {
                Button {
                    flow.retry(mgr: mgr, store: store, skipReapply: skipReapply)
                } label: {
                    LaraPrimaryCapsule(L("Retry"))
                }
                .buttonStyle(.plain)
                Button {
                    flow.resetToIdle()
                } label: {
                    LaraSecondaryCapsule(title: L("Close"))
                }
                .buttonStyle(.plain)
            }
        case .running, .idle:
            HStack(spacing: 10) {
                ProgressView()
                    .tint(.white.opacity(0.85))
                Text("\(Int((flow.progress * 100).rounded()))%")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Color.white.opacity(0.20), in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1))
            .accessibilityLabel(Text(LF("Working… %d%%", Int((flow.progress * 100).rounded()))))
        }
    }

    private var logCard: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(flow.logs.enumerated()), id: \.offset) { index, line in
                            Text(line)
                                .font(.system(size: 12, weight: .regular, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.82))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .id(index)
                        }
                        Color.clear
                            .frame(height: 1)
                            .id("bottom")
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 16)
                    .padding(.bottom, 6)
                }
                .onChange(of: flow.logs.count) { _ in
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    switch flow.stage {
                    case .running:
                        ProgressView()
                            .tint(.white.opacity(0.85))
                    case .done:
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.green.opacity(0.92))
                    case .failed:
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.orange)
                    case .idle:
                        EmptyView()
                    }
                    Text(flow.statusText.isEmpty ? L("Ready") : flow.statusText)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if flow.stage == .running {
                        Text("\(Int((flow.progress * 100).rounded()))%")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.62))
                    }
                }

                if let summary = flow.resultSummary, !summary.isEmpty {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(flow.needsRespring ? Color.orange : Color.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.10))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [LaraTheme.accent, LaraTheme.accentPurple],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(4, geo.size.width * CGFloat(min(max(flow.progress, 0), 1))))
                    }
                }
                .frame(height: 4)
                .padding(.horizontal, 18)
            }
            .padding(.bottom, 16)
        }
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(LaraTheme.cardBackground)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(LaraTheme.cardStroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .frame(maxHeight: .infinity)
        .animation(.linear(duration: 0.12), value: flow.progress)
    }
}
