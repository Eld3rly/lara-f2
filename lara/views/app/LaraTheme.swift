//
//  LaraTheme.swift
//  Better lara-f2
//
//  Shared visual language for the redesigned main screen:
//  animated purple aurora background, glass cards, floating tab bar.
//

import SwiftUI
import UIKit

enum LaraTheme {
    static let accent = Color(red: 0.23, green: 0.62, blue: 1.0)
    static let accentPurple = Color(red: 0.68, green: 0.36, blue: 1.0)
    static let danger = Color(red: 0.93, green: 0.31, blue: 0.29)
    static let dangerDark = Color(red: 0.78, green: 0.20, blue: 0.21)
    static let rowBackground = Color.white.opacity(0.055)
    static let cardBackground = Color.white.opacity(0.055)
    static let cardStroke = Color.white.opacity(0.085)
}

// MARK: - Animated Background

/// Three slowly drifting aurora blobs on a deep purple/black canvas.
/// `TimelineView` drives the motion without any state updates or heavy
/// CoreAnimation layers; radial gradients keep it cheap on device GPUs.
struct LaraAnimatedBackground: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                let w = max(geo.size.width, 1)
                let h = max(geo.size.height, 1)
                let span = max(w, h)

                ZStack {
                    Color.black

                    LinearGradient(
                        colors: [
                            Color(red: 0.11, green: 0.03, blue: 0.20),
                            Color.black,
                            Color(red: 0.09, green: 0.02, blue: 0.17)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    blob(
                        color: Color(red: 0.48, green: 0.14, blue: 0.82),
                        opacity: 0.78,
                        diameter: span * 1.05,
                        x: w * 0.10 + CGFloat(sin(t * 0.21)) * w * 0.20,
                        y: h * 0.10 + CGFloat(cos(t * 0.17)) * h * 0.10
                    )

                    blob(
                        color: Color(red: 0.64, green: 0.16, blue: 0.64),
                        opacity: 0.62,
                        diameter: span * 0.95,
                        x: w * 0.92 + CGFloat(cos(t * 0.16)) * w * 0.18,
                        y: h * 0.72 + CGFloat(sin(t * 0.23)) * h * 0.12
                    )

                    blob(
                        color: Color(red: 0.31, green: 0.10, blue: 0.72),
                        opacity: 0.58,
                        diameter: span * 0.88,
                        x: w * 0.38 + CGFloat(sin(t * 0.13 + 1.7)) * w * 0.22,
                        y: h * 0.48 + CGFloat(cos(t * 0.19 + 0.9)) * h * 0.16
                    )

                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.35),
                            Color.clear,
                            Color.black.opacity(0.45)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .frame(width: w, height: h)
            }
        }
        .ignoresSafeArea()
    }

    private func blob(color: Color, opacity: Double, diameter: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    gradient: Gradient(stops: [
                        .init(color: color.opacity(opacity), location: 0.0),
                        .init(color: color.opacity(opacity * 0.62), location: 0.38),
                        .init(color: color.opacity(opacity * 0.18), location: 0.70),
                        .init(color: color.opacity(0.0), location: 1.0)
                    ]),
                    center: .center,
                    startRadius: 0,
                    endRadius: diameter * 0.5
                )
            )
            .frame(width: diameter, height: diameter)
            .position(x: x, y: y)
    }
}

// MARK: - Screen / List Theming

struct LaraScreenModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

extension View {
    /// Hides opaque List/grouped backgrounds and nav bar chrome so the shared
    /// animated aurora background shows through on every screen.
    func laraScreen() -> some View {
        modifier(LaraScreenModifier())
    }

    /// Translucent glass row background used by themed sections.
    func laraCardRow() -> some View {
        self
            .listRowBackground(LaraTheme.rowBackground)
            .listRowSeparatorTint(Color.white.opacity(0.08))
    }
}

// MARK: - Floating Tab Bar

struct LaraTabBar: View {
    @Binding var selection: taboptions

    var body: some View {
        HStack(spacing: 0) {
            tab(.applying, icon: "star.fill", title: L("Main"))
            tab(.logs, icon: "terminal.fill", title: L("Logs"))
            tab(.settings, icon: "gearshape.fill", title: L("Settings"))
        }
        .padding(6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(Color.white.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .stroke(Color.white.opacity(0.09), lineWidth: 1)
        )
        .padding(.horizontal, 46)
        .padding(.top, 4)
        .padding(.bottom, 2)
    }

    private func tab(_ tag: taboptions, icon: String, title: String) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                selection = tag
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(selection == tag ? LaraTheme.accent : Color.white.opacity(0.85))
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(
                RoundedRectangle(cornerRadius: 27, style: .continuous)
                    .fill(selection == tag ? Color.white.opacity(0.10) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(selection == tag ? .isSelected : [])
    }
}

// MARK: - Common Glass Button Styles

struct LaraPrimaryCapsule: View {
    let title: String
    let systemImage: String?
    let gradient: [Color]

    init(_ title: String, systemImage: String? = nil, gradient: [Color] = [LaraTheme.danger, LaraTheme.dangerDark]) {
        self.title = title
        self.systemImage = systemImage
        self.gradient = gradient
    }

    var body: some View {
        HStack(spacing: 8) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .semibold))
            }
            Text(title)
                .font(.system(size: 17, weight: .semibold))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background(
            LinearGradient(colors: gradient, startPoint: .top, endPoint: .bottom),
            in: Capsule()
        )
        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
    }
}

struct LaraSecondaryCapsule: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white.opacity(0.9))
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(Color.white.opacity(0.10), in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1))
    }
}
