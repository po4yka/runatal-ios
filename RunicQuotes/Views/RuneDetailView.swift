//
//  RuneDetailView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import Accessibility
import SwiftUI

struct RuneDetailView: View {
    @State private var rune: RuneInfo
    private let showsSettings: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(rune: RuneInfo, showsSettings: Bool = true) {
        self.showsSettings = showsSettings
        self._rune = State(initialValue: rune)
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    private var catalog: [RuneInfo] {
        if self.rune.script == .younger, !RuneInfo.youngerFuthark.contains(where: { $0.glyph == self.rune.glyph }) {
            return RuneInfo.shortTwig
        }
        return RuneInfo.runes(for: self.rune.script)
    }

    private var index: Int {
        self.catalog.firstIndex { $0.id == self.rune.id } ?? 0
    }

    private var aett: String? {
        guard self.rune.script == .elder else { return nil }
        switch self.index / 8 {
        case 0: return "Freyr"
        case 1: return "Hagal"
        case 2: return "Tyr"
        default: return nil
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                self.specimen
                self.heading
                Divider()
                self.about
                self.navigation
                self.sources
                if let reflection = self.rune.modernReflection {
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                            Text(reflection)
                            Text("A contemporary prompt by Runatal.")
                                .font(.footnote)
                                .foregroundStyle(self.palette.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, DesignTokens.Spacing.xs)
                    } label: {
                        Text("Modern reflection")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.xl)
            .padding(.bottom, DesignTokens.Spacing.xxl)
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .id(self.rune.id)
        .onChange(of: self.rune.id) {
            AccessibilityNotification.Announcement("\(self.rune.name), sound \(self.rune.sound)").post()
        }
        .foregroundStyle(self.palette.textPrimary)
        .background(self.palette.background.ignoresSafeArea())
        .tint(self.palette.accent)
        .toolbar {
            if self.showsSettings {
                ToolbarItem(placement: .primaryAction) { ReaderSettingsButton() }
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var specimen: some View {
        VStack(spacing: DesignTokens.Spacing.xs) {
            Text("\(self.index + 1) / \(self.catalog.count)")
                .foregroundStyle(self.palette.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("Position \(self.index + 1) of \(self.catalog.count)")
            Text(self.rune.glyph)
                .font(.custom(RunicFontConfiguration.fontName(for: self.rune.script, font: .noto), fixedSize: self.verticalSizeClass == .compact ? 100 : 182))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .foregroundStyle(self.palette.runeText)
                .frame(maxWidth: .infinity)
                .frame(height: self.verticalSizeClass == .compact ? 120 : 206)
                .background { SpecimenGuides(palette: self.palette) }
                .accessibilityLabel(self.rune.name)
                .accessibilityIdentifier("rune_detail_glyph")
            Text(self.rune.codePointLabel)
                .foregroundStyle(self.palette.textSecondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .textSelection(.enabled)
        }
        .font(.system(.caption, design: .monospaced))
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            let layout = self.dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                Text(self.rune.script == .cirth ? "Cirth · Angerthas Erebor" : self.rune.script.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(self.palette.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("/\(self.rune.sound)/")
                    .font(.body)
            }
            Text(self.rune.name)
                .font(.system(.largeTitle, design: .serif))
                .accessibilityAddTraits(.isHeader)
            if self.rune.script != .cirth {
                Text(self.rune.meaning)
                    .font(.system(.title3, design: .serif).italic())
                    .foregroundStyle(self.palette.textSecondary)
            }
            if let aett {
                Text("Aett · \(aett)")
                    .font(.footnote)
                    .foregroundStyle(self.palette.textSecondary)
            }
        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(self.rune.nameEvidence.displayName)
                .font(.headline)
            Text(self.rune.historicalNote)
                .font(.callout)
                .foregroundStyle(self.palette.textSecondary)
        }
    }

    private var sources: some View {
        DisclosureGroup {
            ForEach(self.rune.referenceSources) { source in
                if let url = SourceLink.url(source.url) {
                    Link(destination: url) {
                        Text(source.title)
                            .font(.callout)
                            .foregroundStyle(self.palette.accent)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                }
            }
        } label: {
            Text("Sources")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("rune_detail_sources")
    }

    private var navigation: some View {
        let layout = self.dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DesignTokens.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: DesignTokens.Spacing.md))
        return layout {
            Button {
                self.rune = self.catalog[(self.index + self.catalog.count - 1) % self.catalog.count]
            } label: {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    Image(systemName: "chevron.backward")
                    Text("Previous")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Previous")
            .accessibilityIdentifier("rune_previous")
            if !self.dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            Button {
                self.rune = self.catalog[(self.index + 1) % self.catalog.count]
            } label: {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    Text("Next")
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.forward")
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Next")
            .accessibilityIdentifier("rune_next")
        }
    }
}

/// Registration marks make the proportions of adjacent glyphs easy to compare.
private struct SpecimenGuides: View {
    let palette: AppThemePalette

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            let inset = bounds.insetBy(dx: size.width * 0.23, dy: size.height * 0.10)
            var guides = Path()
            var marks = Path()
            for x in [inset.minX, inset.maxX] {
                guides.move(to: CGPoint(x: x, y: bounds.minY))
                guides.addLine(to: CGPoint(x: x, y: bounds.maxY))
                for y in [inset.minY, inset.maxY] {
                    marks.move(to: CGPoint(x: x - 5, y: y))
                    marks.addLine(to: CGPoint(x: x + 5, y: y))
                    marks.move(to: CGPoint(x: x, y: y - 5))
                    marks.addLine(to: CGPoint(x: x, y: y + 5))
                }
            }
            for y in [inset.minY, inset.maxY] {
                guides.move(to: CGPoint(x: bounds.minX, y: y))
                guides.addLine(to: CGPoint(x: bounds.maxX, y: y))
            }
            var center = Path()
            center.move(to: CGPoint(x: bounds.midX, y: bounds.minY))
            center.addLine(to: CGPoint(x: bounds.midX, y: bounds.maxY))
            center.move(to: CGPoint(x: bounds.minX, y: bounds.midY))
            center.addLine(to: CGPoint(x: bounds.maxX, y: bounds.midY))
            context.stroke(guides, with: .color(self.palette.separator), lineWidth: 1)
            context.stroke(center, with: .color(self.palette.separator), style: StrokeStyle(lineWidth: 1, dash: [3, 5]))
            context.stroke(marks, with: .color(self.palette.accent), lineWidth: 1.5)
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    NavigationStack {
        RuneDetailView(rune: .sample)
    }
}
