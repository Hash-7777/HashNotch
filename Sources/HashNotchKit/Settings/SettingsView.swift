import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Lightweight description of a feature for the settings list, so the view never
/// holds the live feature objects.
public struct FeatureDescriptor: Identifiable {
    public let id: String
    public let title: String
    public let options: [FeatureOption]
    /// A page of this feature's own settings, if it has one.
    public let page: FeatureSettingsPage?
    /// The figure it can put in the menu bar, if it has one.
    public let menuBar: MenuBarMeter?

    public init(
        id: String,
        title: String,
        options: [FeatureOption],
        page: FeatureSettingsPage? = nil,
        menuBar: MenuBarMeter? = nil
    ) {
        self.id = id
        self.title = title
        self.options = options
        self.page = page
        self.menuBar = menuBar
    }
}

/// Which page the settings window should show.
///
/// Its own object rather than a value on `SettingsStore`, because where somebody
/// is looking is not a preference and has no business being saved to disk with
/// the ones that are. The island sets this when it sends somebody here to fix
/// something specific, so they arrive at the switch rather than at a window.
@MainActor
public final class SettingsRoute: ObservableObject {
    @Published public var requested: String?

    public init() {}

    /// Where the browser-control switch lives. Named here so a caller does not
    /// have to know the page it happens to sit on today — and it has moved
    /// once already, from Alerts to General, which is exactly why the island
    /// asks by name rather than naming a page itself.
    public static let browserControl = "general"
}

/// The customization window.
///
/// Deliberately not a stock grouped Form: this window is the only face the app
/// has apart from the island itself, so it is dark and tinted to match it. Each
/// concern gets its own page rather than a dozen controls stacked into one
/// scroll, which is what made the previous single list feel thin.
public struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var route: SettingsRoute
    let features: [FeatureDescriptor]

    @State private var section: Section = .general
    /// What macOS says about opening at login, asked off the main thread and
    /// kept. See `LoginItemStatus` — asking it while drawing froze the window.
    @StateObject private var loginItem = LoginItemStatus()
    /// Which feature-supplied page is showing, when a supplied tab is chosen.
    @State private var suppliedIndex: Int = 0
    @State private var dragging: String?
    /// The row the pointer is over, so a row can say it is grabbable before
    /// anybody tries to grab it. Cleared while a drag is running: during one,
    /// what matters is where the row is going, not where the pointer is.
    @State private var hoveredRow: String?

    package enum Section: String, CaseIterable, Identifiable {
        case general, indicators, menuBar, appearance, position, privacy
        /// A page a FEATURE supplies. Deliberately unnamed here: the tab's
        /// words and its symbol come from the feature, because the core does
        /// not know what any feature does and should not start now.
        case supplied
        package var id: String { rawValue }

        package var title: String {
            switch self {
            case .general: return "General"
            case .indicators: return "Indicators"
            case .menuBar: return "Menu bar"
            case .appearance: return "Appearance"
            case .position: return "Position"
            case .privacy: return "Privacy"
            case .supplied: return ""
            }
        }

        package var symbol: String {
            switch self {
            case .general: return "gearshape.fill"
            case .indicators: return "square.stack.3d.up.fill"
            case .menuBar: return "menubar.rectangle"
            case .appearance: return "paintbrush.fill"
            case .position: return "arrow.up.and.down.and.arrow.left.and.right"
            case .privacy: return "lock.shield.fill"
            case .supplied: return "puzzlepiece.extension.fill"
            }
        }
    }

    /// Every page a feature has supplied, in the order the features are in.
    ///
    /// It used to take the FIRST and drop the rest, on the reasoning that only
    /// the activity feed had ever needed one and a window growing a tab per
    /// feature stops being findable. The first half stopped being true the
    /// moment a second feature supplied a page — and what it did then was the
    /// worst answer available: the page did not appear, with nothing anywhere
    /// saying why. A tab too many is a crowded window; a tab silently missing is
    /// a feature somebody cannot find and has no way to look for.
    private var suppliedPages: [FeatureSettingsPage] {
        SettingsTabs.supplied(by: features)
    }

    /// A supplied page by position, or nil. Never subscripted directly: the
    /// feature list can change under an open window, and an index valid a moment
    /// ago must not take the app down with it.
    private func suppliedPage(at index: Int?) -> FeatureSettingsPage? {
        guard let index, suppliedPages.indices.contains(index) else { return nil }
        return suppliedPages[index]
    }

    /// One tab, whether it is a fixed page or one a feature brought.
    private struct Tab: Identifiable, Equatable {
        let section: Section
        /// Which supplied page, for a tab that is one. Nil for the fixed pages.
        let supplied: Int?

        var id: String { supplied.map { "supplied.\($0)" } ?? section.rawValue }
    }

    /// The tabs actually shown: the fixed ones, then one per supplied page, so a
    /// build without any has no empty tab and a build with two has two.
    private var tabs: [Tab] {
        Section.allCases.filter { $0 != .supplied }.map { Tab(section: $0, supplied: nil) }
            + suppliedPages.indices.map { Tab(section: .supplied, supplied: $0) }
    }

    /// Closes the panel. Supplied by the window that owns it, because a
    /// borderless panel has no title bar to close and needs to offer the button
    /// itself.
    private let onClose: () -> Void

    /// Puts this window and the panel away together, for the moment a switch is
    /// about to make macOS ask for something.
    private let onDismissAll: () -> Void

    public init(
        settings: SettingsStore,
        features: [FeatureDescriptor],
        route: SettingsRoute,
        onDismissAll: @escaping () -> Void = {},
        onClose: @escaping () -> Void = {}
    ) {
        self.settings = settings
        self.features = features
        self.route = route
        self.onDismissAll = onDismissAll
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            tabStrip
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
            ZStack(alignment: .top) {
            ScrollView {
                page
                    .padding(.horizontal, 22)
                    // Room between the row of tabs and the heading of the page
                    // they opened. There were 11 points — the strip's own
                    // padding and the hairline — so the heading sat against the
                    // tab above it and the two read as one block, which made
                    // the page title look like a caption belonging to the tabs
                    // rather than the title of everything below it.
                    .padding(.top, 20)
                    .padding(.bottom, 24)
                    // Belt and braces after the picker fix: the page takes
                    // the width it is given rather than asking for more,
                    // so one over-eager control can never push the rest of
                    // the column off the edge again.
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Hiding the scrollbar is cosmetic; on macOS 12 it simply shows
            // in the system's usual way, which is not worth a workaround.
            .hideScrollIndicatorsIfPossible()
            // A page of its own each time, so every page opens at its top
            // rather than wherever the last one was scrolled to, and arrives
            // rising a few points into place while the one it replaces fades.
            .id(pageKey)
            .transition(.asymmetric(
                insertion: .opacity.combined(with: .offset(y: 8)),
                removal: .opacity))
            }
            .animation(.spring(response: 0.34, dampingFraction: 0.9), value: pageKey)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(panelSurface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            // The hairline that catches the light along the top edge, the same
            // one dark glass surfaces have all over macOS. It is most of what
            // separates a dark rectangle from a piece of the interface.
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.16), .white.opacity(0.04)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .preferredColorScheme(.dark)
        .tint(settings.accent.color)
        .onAppear {
            jumpIfRequested()
            loginItem.refresh()
        }
        .onChange(of: route.requested) { _ in jumpIfRequested() }
    }

    /// The one spring the reordering moves on. Built here rather than written
    /// out at each call so a row that dims, a row that moves and a row that
    /// settles are all the same movement — three curves doing one job is what
    /// makes a list look busy.
    private var reorderSpring: Animation {
        .spring(
            response: ReorderMotion.response(for: settings.appearance.motion),
            dampingFraction: ReorderMotion.damping
        )
    }

    /// Move to a page the island asked for, once.
    private func jumpIfRequested() {
        guard let wanted = route.requested else { return }
        if let target = Section(rawValue: wanted) {
            withAnimation(reorderSpring) { dragging = nil }
            section = target
            route.requested = nil
            return
        }
        // A feature's own page, asked for by its title. Without this the only
        // pages the island could send anybody to were the fixed ones.
        guard let index = suppliedPages.firstIndex(where: {
            $0.title.compare(wanted, options: .caseInsensitive) == .orderedSame
        }) else { return }
        withAnimation(reorderSpring) { dragging = nil }
        section = .supplied
        suppliedIndex = index
        route.requested = nil
    }

    /// Frosted where the system allows it, with a dark wash over the top so the
    /// text stays readable against a bright wallpaper.
    private var panelSurface: some View {
        ZStack {
            VisualEffectView(material: .hudWindow)
            Color.black.opacity(0.55)
        }
    }

    /// The app's name, and the way out.
    ///
    /// The name sits here now rather than above a column of links, because the
    /// column is gone. No page title here though: every page already opens with
    /// its own heading and a line explaining it, and the two stacked read as a
    /// stutter.
    private var header: some View {
        HStack(spacing: 8) {
            // Drag the window by this strip, the way a title bar works — the
            // name and the empty room after it, the full width of the window
            // up to the close button. It has to be the strip rather than the
            // name alone: this is now the only place the window moves from, so
            // a handle the width of one word would be a window that is hard to
            // move. The button stays outside it, because a view the window can
            // be dragged by never receives a click.
            HStack(spacing: 8) {
                Text("HashNotch")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer(minLength: 8)
            }
            .frame(height: 22)
            .overlay(WindowDragArea())
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(0.07)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Close")
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 0)
    }

    // MARK: Tabs

    /// The pages, across the top: the one you are on named, the rest as icons.
    ///
    /// Every tab used to carry its name, each in an equal share of the strip,
    /// and that made the window's width a function of its longest word times
    /// the number of pages. It had to be 500 points wide to fit eight — wider
    /// than the room beside the panel on a laptop — so it was pushed over the
    /// panel it belongs to. Naming only the page you are on is the tab bar
    /// iPhone settled on for the same problem: the strip fits a narrow window,
    /// the icon of every other page is still one click away, and each name is
    /// on its tooltip. The page's own heading says where you are in full.
    private var tabStrip: some View {
        HStack(spacing: SettingsTabs.spacing) {
            ForEach(tabs) { item in
                tab(item)
            }
        }
        .padding(.horizontal, SettingsTabs.horizontalPadding)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: section)
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: suppliedIndex)
    }

    /// What a tab is called. Every fixed tab answers for itself; a supplied one
    /// is named by whichever feature supplied it.
    private func title(for item: Tab) -> String {
        suppliedPage(at: item.supplied)?.title ?? item.section.title
    }

    private func symbol(for item: Tab) -> String {
        suppliedPage(at: item.supplied)?.symbol ?? item.section.symbol
    }

    private func tab(_ item: Tab) -> some View {
        let selected = section == item.section
            && (item.supplied == nil || item.supplied == suppliedIndex)
        return Button {
            // Leaving the page abandons any drag that was in progress. Without
            // this a half-finished reorder carried its held id across to
            // another page, where nothing could ever clear it.
            dragging = nil
            section = item.section
            if let supplied = item.supplied { suppliedIndex = supplied }
        } label: {
            HStack(spacing: SettingsTabs.iconLabelGap) {
                Image(systemName: symbol(for: item))
                    .font(.system(size: SettingsTabs.iconSize, weight: .semibold))
                    .frame(width: SettingsTabs.iconSize + 4, height: 16)
                    .foregroundStyle(selected ? settings.accent.color : Color.white.opacity(0.6))
                if selected {
                    Text(title(for: item))
                        .font(.system(size: SettingsTabs.labelSize, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .fixedSize()
                        .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .leading)))
                }
            }
            .padding(.horizontal, selected ? SettingsTabs.selectedPadding : 0)
            .frame(minWidth: SettingsTabs.iconTabWidth, maxWidth: selected ? nil : .infinity)
            .frame(height: 30)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(selected ? 0.10 : 0))
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        // The name of every page, for the pages whose name is not showing.
        .help(title(for: item))
        .accessibilityLabel(title(for: item))
        // The named tab keeps its width; the icons share what is left.
        .layoutPriority(selected ? 1 : 0)
    }

    // MARK: Pages

    /// Which page is showing, as one value: a supplied page is told apart by
    /// its place in the list.
    private var pageKey: String {
        section == .supplied ? "supplied.\(suppliedIndex)" : section.rawValue
    }

    @ViewBuilder
    private var page: some View {
        switch section {
        case .general: general
        case .indicators: indicators
        case .menuBar: menuBarPage
        case .appearance: appearance
        case .position: position
        case .privacy: privacy
        case .supplied:
            if let supplied = suppliedPage(at: suppliedIndex) { supplied.view } else { EmptyView() }
        }
    }

    /// How the app starts, what it counts, and what it may do — in groups that
    /// each say what they are, one plain sentence under each setting.
    ///
    /// It was one long card of settings that each explained themselves in a
    /// paragraph, with a checkbox parked under the paragraph, and two more
    /// cards whose headings sat halfway between the card above and the card
    /// below. Everything was there and nothing was easy to find. Now a heading
    /// sits on the card it names, the switches are on the right where the eye
    /// finishes a line, and the "why" of each setting lives in the code rather
    /// than in the window.
    private var general: some View {
        VStack(alignment: .leading, spacing: 24) {
            PageHeader("General", detail: "How the app starts, what it counts, and what it may do.")

            SettingCard {
                SettingRow("Open at login", detail: loginDetail) {
                    SettingSwitch(isOn: launchAtLoginBinding)
                        .disabled(!loginItem.isSupported)
                }

                if loginItem.needsApproval {
                    Button("Approve in System Settings") {
                        LoginItem.openLoginItemsSettings()
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 10))
                    .padding(.bottom, 6)
                }

                SettingDivider()

                SettingRow("Battery saver", detail: "Checks everything half as often. Nothing disappears.") {
                    SettingSwitch(isOn: $settings.batterySaver)
                }
            }

            // What used to be a page of its own: one slider, behind a tab that
            // cost the strip a place. It is about how long a notice stays, which
            // is a general preference like the rest of this page.
            SettingSection("Alerts") {
                SettingRow(
                    "Keep a finished alert for",
                    detail: "\(Int(settings.alerts.noticeSeconds)) seconds, then it goes on its own.",
                    stacked: true
                ) {
                    Slider(value: whole($settings.alerts.noticeSeconds), in: 1...10)
                        .frame(maxWidth: .infinity)
                }
            }

            SettingSection("Counting") {
                // Counts on this rhythm whether or not the panel is open, so the
                // figure on the notch is this fresh. Only what the tools have
                // written since the last count is read, which is what makes even
                // the short settings cheap.
                SettingRow(
                    "Count AI tokens",
                    detail: "How often the figure on the notch is brought up to date.",
                    stacked: true
                ) {
                    Picker("", selection: $settings.tokenScanInterval) {
                        ForEach(TokenScanInterval.allCases, id: \.self) { interval in
                            Text(interval.label).tag(interval)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 200)
                }

                SettingDivider()

                // Which span, not whether to count: the counting is the same
                // work whatever is shown, and all three spans are read from the
                // same day-by-day record, so this changes what the panel adds
                // up rather than what it collects.
                SettingRow(
                    "Data used",
                    detail: "What the internet row adds up. \"Since I reset it\" starts again from the panel.",
                    stacked: true
                ) {
                    Picker("", selection: $settings.networkUsagePeriod) {
                        ForEach(NetworkUsagePeriod.allCases, id: \.self) { period in
                            Text(period.label).tag(period)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 200)
                }

                SettingDivider()

                // Its own switch, rather than part of the network indicator,
                // because it is a different KIND of reading. Everything else in
                // that indicator comes from per-interface byte counters, which
                // know how much went past and nothing whatever about who sent
                // it. This asks macOS a question that names your programs. It
                // needs no permission and nothing leaves the Mac either way,
                // but "this app knows which of your programs use the network"
                // is a sentence somebody is entitled to say no to.
                SettingRow(
                    "Name the top programs",
                    detail: "The three that used the most, from the figures Activity Monitor shows. Off means macOS is never asked."
                ) {
                    SettingSwitch(isOn: $settings.networkShowsApps)
                }
            }

            SettingSection("Music") {
                SettingRow(
                    "Hide paused music",
                    detail: "A paused track leaves the notch after this long. Press play and it comes back.",
                    stacked: true
                ) {
                    Picker("", selection: $settings.pausedMedia) {
                        ForEach(PausedMediaTimeout.allCases, id: \.self) { timeout in
                            Text(timeout.label).tag(timeout)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 200)
                }
            }

            // Each service is its own switch, because each is a request to a
            // different company. Rolling them into one would mean somebody who
            // wants covers for the service they use has to accept requests to
            // the others as well.
            SettingSection("Cover art") {
                ForEach(Array(ArtworkService.all.enumerated()), id: \.element.id) { index, service in
                    if index > 0 { SettingDivider() }
                    SettingRow(service.name, detail: service.detail) {
                        SettingSwitch(isOn: artworkBinding(service))
                    }
                }
            }

            // The two switches that hand the app a power it does not otherwise
            // have. They sit here, together, rather than among the alert
            // settings where they used to be — an alert setting is about how
            // something looks, and these are about what the app is allowed to
            // do, which is the first thing somebody looks for and the last
            // place they would think to find it.
            SettingSection("Permissions") {
                SettingRow(
                    "Control video in your browser",
                    detail: "Needs Accessibility to press the media keys. Spotify and Music work without it."
                ) {
                    SettingSwitch(isOn: mediaKeysBinding)
                }

                SettingDivider()

                SettingRow(
                    "Switch Low Power Mode from the panel",
                    detail: "macOS asks for your password each time you use it."
                ) {
                    SettingSwitch(isOn: $settings.canSwitchLowPowerMode)
                }
            }

            SettingCard {
                ResetRow(
                    title: "Reset all settings",
                    detail: "Every page back the way the app arrived. Your consent to read is kept.",
                    confirmLabel: "Reset everything",
                    action: resetEverything
                )

                SettingDivider()

                SettingRow("Quit HashNotch", detail: "Closes the island and stops everything.") {
                    Button("Quit") { NSApp.terminate(nil) }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                }
            }

            Spacer(minLength: 0)
        }
    }

    /// Everything back to shipped, including the login item.
    ///
    /// The login item is switched through `LoginItem` rather than by writing
    /// the stored value, because that value is only ever a copy of what macOS
    /// is doing — the user can change it in System Settings without this app
    /// knowing. Setting the copy alone would leave the app still opening at
    /// login while the settings said it did not.
    private func resetEverything() {
        dragging = nil
        if LoginItem.isSupported, LoginItem.isEnabled {
            _ = LoginItem.setEnabled(false)
        }
        settings.launchAtLogin = false
        loginItem.refresh()
        settings.resetAll(features: features)
    }

    private var indicators: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(
                "Indicators",
                detail: "What shows, how it looks, and in what order. Drag a row to move it."
            )

            SettingCard {
                ForEach(Array(orderedDescriptors.enumerated()), id: \.element.id) { index, feature in
                    if index > 0 { SettingDivider() }
                    indicatorRow(feature)
                }
            }
            // Behind the rows, catching any drag let go between them or beside
            // them. Without it a drag that missed a row left its held id set
            // for the rest of the session — see `ReorderCancel`.
            .onDrop(
                of: [UTType.text],
                delegate: ReorderCancel(dragging: $dragging, settle: reorderSpring)
            )

            Spacer(minLength: 0)
        }
        // And a drag abandoned by closing the page cannot outlive the page.
        .onDisappear { dragging = nil }
    }

    /// The figures that can go in the menu bar, one switch each, and how often
    /// they are read. The same choices the menu bar item's own panel offers;
    /// both are bound to the same store, so they cannot disagree.
    ///
    /// A figure belongs to its indicator, so a figure whose indicator is off
    /// shows its switch off and greyed, and says where to turn it on — rather
    /// than a switch that can be turned on and then does nothing.
    private var menuBarPage: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(
                "Menu bar",
                detail: "Small live figures in one place beside the clock. Click it for more."
            )

            SettingCard {
                ForEach(Array(menuBarDescriptors.enumerated()), id: \.element.id) { index, feature in
                    if index > 0 { SettingDivider() }
                    SettingRow(feature.title, detail: menuBarDetail(feature)) {
                        SettingSwitch(isOn: menuBarBinding(feature.id))
                            .disabled(!settings.isEnabled(feature.id))
                    }
                }
            }

            SettingSection("Refresh rate") {
                SettingRow(
                    "Read the figures",
                    detail: MenuBarWording.refreshDetail(
                        refresh: settings.menuBarRefresh, batterySaver: settings.batterySaver),
                    stacked: true
                ) {
                    Picker("", selection: $settings.menuBarRefresh) {
                        ForEach(MenuBarRefresh.allCases, id: \.self) { refresh in
                            Text(refresh.label).tag(refresh)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 200)
                }
            }

            Text("Hold Command and drag it to move it.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }

    /// In the same order as the Indicators page, so the two lists agree.
    private var menuBarDescriptors: [FeatureDescriptor] {
        orderedDescriptors.filter { $0.menuBar != nil }
    }

    private func menuBarDetail(_ feature: FeatureDescriptor) -> String {
        guard let meter = feature.menuBar else { return "" }
        guard settings.isEnabled(feature.id) else {
            return "The \(feature.title) indicator is off. Switch it on under Indicators to show this."
        }
        return meter.summary
    }

    private func menuBarBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { settings.isEnabled(id) && settings.isInMenuBar(id) },
            set: { settings.setInMenuBar(id, $0) }
        )
    }

    /// Descriptors in the user's chosen order. Ties break on id so two features
    /// never swap places between launches.
    private var orderedDescriptors: [FeatureDescriptor] {
        features.sorted { left, right in
            let l = settings.features[left.id]?.order ?? 0
            let r = settings.features[right.id]?.order ?? 0
            return l == r ? left.id < right.id : l < r
        }
    }

    private func indicatorRow(_ feature: FeatureDescriptor) -> some View {
        let enabled = settings.isEnabled(feature.id)
        let held = dragging == feature.id
        let hovered = hoveredRow == feature.id && dragging == nil
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(held ? 0.75 : hovered ? 0.5 : 0.28))
                Text(feature.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.45))
                Spacer(minLength: 0)
                SettingSwitch(isOn: enabledBinding(feature.id))
            }

            if enabled, !feature.options.isEmpty {
                // A menu, not a segmented control.
                //
                // Segmented lays every choice out side by side at whatever
                // width the longest label wants, and refuses to shrink — so
                // "Symbol and number / Number only / Word" simply ran off the
                // page and took the column's whole layout with it, clipping the
                // description above as well. A menu is the same choice in the
                // width of one label, and it does not care how many options a
                // feature grows later.
                HStack {
                    Picker("", selection: styleBinding(feature.id)) {
                        ForEach(feature.options) { option in
                            Text(option.title).tag(option.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                    Spacer(minLength: 0)
                }
                .padding(.leading, 24)
            }
        }
        .padding(.vertical, 8)
        // The row being carried is left behind as the space it will drop into,
        // rather than as a second copy of itself: dimmed nearly out, with a
        // shallow well drawn where it sits. The solid one is the piece under
        // the pointer, and one row should only look solid in one place.
        .opacity(held ? 0.32 : 1)
        .background(rowWell(held: held, hovered: hovered))
        .contentShape(Rectangle())
        // Leaving one row for the next fires both events, in either order, so
        // a row only ever clears the hover it still holds.
        .onHover { inside in
            hoveredRow = inside ? feature.id : (hoveredRow == feature.id ? nil : hoveredRow)
        }
        .animation(reorderSpring, value: held)
        .animation(.easeOut(duration: 0.16), value: hovered)
        .dragToReorder {
            withAnimation(reorderSpring) { dragging = feature.id }
            return NSItemProvider(object: feature.id as NSString)
        } preview: {
            dragPreview(feature)
        }
        .onDrop(
            of: [UTType.text],
            delegate: ReorderDrop(
                target: feature.id,
                order: orderedDescriptors.map(\.id),
                dragging: $dragging,
                settle: reorderSpring,
                apply: { order in
                    // The list rearranging under the pointer is the whole
                    // animation: every row that has to move travels to its new
                    // place on one spring, instead of the order changing
                    // between one frame and the next.
                    withAnimation(reorderSpring) { settings.setOrder(order) }
                }
            )
        )
    }

    /// The shallow well a row sits in: drawn where the row was picked up from,
    /// and hinted at under the pointer so a row reads as something you can take
    /// hold of before you try to.
    ///
    /// Wider than the row by the card's own padding, so it looks like a recess
    /// in the card rather than a box floating inside one.
    private func rowWell(held: Bool, hovered: Bool) -> some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(Color.white.opacity(held ? 0.055 : hovered ? 0.03 : 0))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        settings.accent.color.opacity(held ? 0.3 : 0),
                        lineWidth: 1
                    )
            )
            .padding(.horizontal, -8)
            .padding(.vertical, 1)
    }

    /// What actually follows the pointer.
    ///
    /// Without this, macOS carries a snapshot of the whole row — full width,
    /// with a live switch and a menu in it — which reads as the interface
    /// having come loose. A small piece naming the indicator is what is being
    /// moved, and it is the size of the thing rather than the size of the row.
    ///
    /// Its colours are stated outright rather than inherited: the preview is
    /// drawn on its own, away from the panel that sets the dark scheme, so
    /// anything left to the environment comes out light on light.
    private func dragPreview(_ feature: FeatureDescriptor) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(settings.accent.color)
            Text(feature.title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.white)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(white: 0.13))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(settings.accent.color.opacity(0.45), lineWidth: 1)
                )
        )
        .environment(\.colorScheme, .dark)
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(
                "Appearance",
                detail: "Only the panel that drops down. The notch and strip stay black."
            )

            SettingCard {
                SettingRow(
                    "Accent colour",
                    // The second sentence is here because its absence read as a
                    // bug: a reading high enough to warn leaves the accent on
                    // purpose, and somebody who picked a colour and then found
                    // the disk bar ignoring it had nothing to tell them why.
                    detail: "Tints icons, bars and highlights. A reading running high keeps its warning colour instead.",
                    stacked: true
                ) {
                    HStack(spacing: 8) {
                        ForEach(AccentColor.all) { accent in
                            accentDot(accent)
                        }
                    }
                }

                SettingDivider()

                SettingRow(
                    "Panel fill",
                    detail: "Frosted picks up what is behind it. Solid matches the notch.",
                    stacked: true
                ) {
                    Picker("", selection: $settings.appearance.panelFill) {
                        ForEach(AppearanceSettings.PanelFill.allCases, id: \.self) { fill in
                            Text(fill.label).tag(fill)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }

                SettingDivider()

                SettingRow(
                    "Motion",
                    detail: "How eagerly the island opens and closes. Calm also stops the figures rolling as they change, which is about half of what an open panel costs.",
                    stacked: true
                ) {
                    Picker("", selection: $settings.appearance.motion) {
                        ForEach(AppearanceSettings.Motion.allCases, id: \.self) { motion in
                            Text(motion.label).tag(motion)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }

                SettingDivider()

                SettingRow(
                    "Panel roundness",
                    detail: "\(Int(settings.appearance.panelCornerRadius)) pt at the bottom corners.",
                    stacked: true
                ) {
                    Slider(value: whole($settings.appearance.panelCornerRadius), in: 8...36)
                        .frame(maxWidth: .infinity)
                }

                SettingDivider()

                SettingRow(
                    "Dividing lines",
                    detail: separatorDetail,
                    stacked: true
                ) {
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            Text("Thickness")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.55))
                                .frame(width: 62, alignment: .leading)
                            Slider(
                                value: $settings.appearance.separatorThickness,
                                in: AppearanceSettings.separatorThicknessRange,
                                step: 0.5
                            )
                        }
                        HStack(spacing: 10) {
                            Text("Strength")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.55))
                                .frame(width: 62, alignment: .leading)
                            Slider(
                                value: $settings.appearance.separatorOpacity,
                                in: AppearanceSettings.separatorOpacityRange
                            )
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            SettingCard {
                ResetRow(
                    title: "Reset appearance",
                    detail: "Puts the colour, fill, motion, rounding and separators back to how they arrived. Nothing on the other pages changes.",
                    confirmLabel: "Reset appearance",
                    action: settings.resetAppearance
                )
            }

            Spacer(minLength: 0)
        }
    }

    private func accentDot(_ accent: AccentColor) -> some View {
        let selected = settings.appearance.accentID == accent.id
        return Button {
            settings.appearance.accentID = accent.id
        } label: {
            Circle()
                .fill(accent.color)
                .frame(width: 18, height: 18)
                .overlay(
                    Circle().strokeBorder(
                        Color.white.opacity(selected ? 0.95 : 0.16),
                        lineWidth: selected ? 2 : 1
                    )
                )
                .padding(2)
        }
        .buttonStyle(.plain)
        .help(accent.name)
    }

    private var position: some View {
        let screen = NotchGeometry.preferredScreen()
        let key = screen.map { NotchGeometry.displayKey(for: $0) } ?? "display-unknown"
        let measured = screen.map { NotchGeometry.current(for: $0) }
        let current = settings.adjustment(for: key)

        return VStack(alignment: .leading, spacing: 22) {
            PageHeader(
                "Position",
                // Asked of the measurement rather than repeated here. The two
                // said different things for a whole release: see
                // `NotchGeometry.positionDescription`.
                detail: (measured ?? NotchGeometry.notchless(
                    screenFrame: .zero,
                    menuBarHeight: NotchGeometry.notchlessHeight
                )).positionDescription
            )

            SettingCard {
                SettingRow(
                    "Fit",
                    detail: current.isAutomatic ? "Measured automatically." : "Adjusted by hand."
                ) {
                    Button("Reset to automatic") {
                        settings.setAdjustment(IslandAdjustment(), for: key)
                    }
                    .disabled(current.isAutomatic)
                }
            }

            // Two groups rather than four rows in a list. Moving the island and
            // resizing it are different intentions, and a heading over each
            // says which is which faster than a sentence under every slider.
            SettingCard {
                SettingGroupLabel("Move")
                adjustmentSlider(
                    "Sideways",
                    value: adjustmentBinding(key, \.horizontal),
                    range: IslandAdjustment.horizontalRange
                )
                adjustmentSlider(
                    "Down",
                    value: adjustmentBinding(key, \.vertical),
                    range: IslandAdjustment.verticalRange
                )
            }

            SettingCard {
                SettingGroupLabel("Size")
                adjustmentSlider(
                    "Width",
                    value: adjustmentBinding(key, \.width),
                    range: IslandAdjustment.widthRange
                )
                adjustmentSlider(
                    "Height",
                    value: adjustmentBinding(key, \.height),
                    range: IslandAdjustment.heightRange
                )
            }

            Text("Remembered per display.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Spacer(minLength: 0)
        }
    }

    /// Keeps a slider's value whole without asking it for a `step`.
    ///
    /// macOS draws one tick mark under a stepped slider for every step in its
    /// range. Over the sideways range that is 481 of them, which renders as a
    /// solid bar beneath the track and reads as a rendering fault rather than a
    /// scale — the shorter ranges gave it away by showing the individual dashes.
    /// Rounding here keeps the numbers whole and leaves the track clean.
    private func whole(_ binding: Binding<Double>) -> Binding<Double> {
        Binding(
            get: { binding.wrappedValue.rounded() },
            set: { binding.wrappedValue = $0.rounded() }
        )
    }

    /// One adjustment: a short name, its value, and a full-width track.
    ///
    /// The old shape put a name and a sentence of explanation on the left and
    /// the slider in whatever space was left on the right — so four of them
    /// stacked gave four paragraphs and four stubs of track crushed against the
    /// edge, on a page that is nothing but sliders. The words were the problem:
    /// "Move sideways" needs no sentence under it, and "Currently 12 pt" is a
    /// value, not prose.
    ///
    /// So the name and the value share one line, and the track gets the whole
    /// width below them. Nothing is lost — the number is still there, and it is
    /// easier to read where it is now.
    private func adjustmentSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.88))
                Spacer(minLength: 8)
                Text("\(Int(value.wrappedValue)) pt")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(
                        Int(value.wrappedValue) == 0
                            ? .white.opacity(0.35)
                            : settings.accent.color
                    )
                    .monospacedDigit()
            }
            Slider(value: whole(value), in: range)
                .frame(maxWidth: .infinity)
                .controlSize(.small)
        }
        .padding(.vertical, 2)
    }

    private func adjustmentBinding(
        _ key: String,
        _ path: WritableKeyPath<IslandAdjustment, Double>
    ) -> Binding<Double> {
        Binding(
            get: { settings.adjustment(for: key)[keyPath: path] },
            set: { newValue in
                var adjustment = settings.adjustment(for: key)
                adjustment[keyPath: path] = newValue
                settings.setAdjustment(adjustment, for: key)
            }
        )
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(
                "Privacy",
                detail: "Everything stays on this Mac."
            )

            // Four words that are each their own answer, before any prose.
            //
            // This page was five dense paragraphs stacked in one card, and the
            // effect of putting every reassurance next to every other one is
            // that none of them lands — a wall of text about privacy reads as
            // something to skip, which is the opposite of the point. The things
            // that are simply NONE are said as one word each, because that is
            // the whole answer and anything added to it is dilution.
            HStack(spacing: 8) {
                PrivacyNone("Accounts", "nothing to sign in to")
                PrivacyNone("Analytics", "nothing counted")
            }
            HStack(spacing: 8) {
                // "Files written — None — settings only" used to be here, and
                // it stopped being an absolute the day the panel grew a button
                // that updates the notch hook: pressing it writes a file
                // belonging to another program. An almost-absolute in this grid
                // costs every other tile its credibility, so what it writes is
                // said in full below and this tile is one that is still simply
                // none — no location framework is linked into the app at all.
                PrivacyNone("Location", "never asked for")
                PrivacyNone("Audio", "never listened to")
            }

            SettingCard {
                // Network is NOT in the None grid above, and that is the point.
                // It used to be, reading "Network — None — no requests at all",
                // which was false: covers are downloaded, as they always were.
                // The grid's whole meaning is that the format is reserved for
                // absolutes, so an almost-absolute put there costs every other
                // tile its credibility.
                PrivacyLine(
                    "What it writes",
                    "Its own settings, in the usual place for them, and nothing else — except when you press Update on the notice that the notch hook is out of date. That runs the installer this app ships, which copies the hook into ~/.hashnotch and adds its entries to ~/.claude/settings.json, keeping a backup of that file first. Nothing else the app does writes anything outside its own settings, and it never writes to a file it reads."
                )
                SettingDivider()
                PrivacyLine(
                    "The one request it makes",
                    "Fetching the cover for what's playing, over HTTPS, only from the image servers of the services you allow on the General page, size-capped, and refused if a redirect would lead elsewhere. Turn both off and nothing touches the network at all. Nothing about you is ever sent anywhere."
                )
                SettingDivider()
                PrivacyLine(
                    "Nothing runs until you say so",
                    "On a new install the indicator readers wait until you accept the opening window."
                )
                SettingDivider()
                PrivacyLine(
                    "Off means off",
                    "An indicator switched off is never started — it reads nothing and asks for nothing. Switching one off stops the work, not just the display."
                )
                SettingDivider()
                PrivacyLine(
                    "Per-app network history",
                    "Naming the programs that used the most data reads which programs you run, which is a fact about you rather than about the Mac — so it has its own switch on the General page, and off means the tool that answers it is never run. It is Apple's own nettop, the one Activity Monitor uses: it asks for byte totals per program and gets no address, site or port back, so this app cannot see where any of it went. What it records — program names and byte counts — never leaves the Mac, and switching it off deletes it."
                )
                SettingDivider()
                PrivacyLine(
                    "Local activity and token counts",
                    "The activity strip shows labels posted by local apps and scripts. The token indicator counts tokens by source from local logs and usage snapshots. HashNotch reads these files and keeps token totals in preferences."
                )
                SettingDivider()
                PrivacyLine(
                    "Your focus week",
                    "The focus cycle keeps the last seven days: a date, the time you spent focused and how many rounds you finished — never what you were working on, which this app has no way of knowing. It stays on this Mac, and the Focus page deletes it with one button."
                )
            }

            // Every permission macOS can put in front of you, in the order you
            // are likely to meet them.
            //
            // Written as one row each rather than as prose, because the three
            // questions somebody actually has are always the same — when am I
            // asked, why, and what breaks if I say no — and a paragraph makes
            // you hunt for all three. The last question is the one usually left
            // out, and it is the one that decides whether saying no feels safe.
            SectionLabel("What macOS may ask you")

            SettingCard {
                PermissionRow(
                    icon: "music.note",
                    name: "Control Spotify or Apple Music",
                    asked: "First time you press play, pause or skip on one of their tracks.",
                    why: "A paused Spotify or Music hands back the system's media session, and only its own controls can start it again.",
                    ifDenied: "Only those buttons, only for those two apps. Every other player carries on."
                )
                SettingDivider()
                PermissionRow(
                    icon: "square.on.square",
                    name: "Control your browser",
                    asked: "Older systems only, and only if a web video is playing with no picture yet.",
                    why: "To read the playing tab's address for its thumbnail. The tab list never leaves the helper; only that one address returns.",
                    ifDenied: "A web video shows a plain tile. Nothing else changes."
                )
                SettingDivider()
                PermissionRow(
                    icon: "folder",
                    name: "Your Downloads folder",
                    asked: "First time the download notice looks there.",
                    why: "To read file names, so the notch can say when a download finishes.",
                    ifDenied: "No download notice. Nothing else is affected, and switching Downloads off stops it looking at all."
                )
                SettingDivider()
                PermissionRow(
                    icon: "bell",
                    name: "Notifications",
                    asked: "First time you start a timer or a focus stretch.",
                    why: "To post a banner when either one ends, even with the screen asleep.",
                    ifDenied: "Both still chime, and the timer still shows \"Time's up\" at the notch."
                )
                SettingDivider()
                PermissionRow(
                    icon: "accessibility",
                    name: "Accessibility",
                    asked: "Only if you switch on \"Control video in your browser\". It is off until you do.",
                    why: "The keyboard's play, next and previous keys are the only way to reach a browser video, and macOS gates those three keys behind this.",
                    ifDenied: "The buttons still work for Spotify and Apple Music. Three key presses are all it is ever used for; it never reads a keystroke."
                )
            }

            SectionLabel("What it never asks for")

            SettingCard {
                PrivacyLine(
                    "Screen Recording, Input Monitoring, Full Disk Access",
                    "Never requested, under any setting. If macOS ever shows you a request for one of these in this app's name, something is wrong and you should not grant it."
                )
                SettingDivider()
                PrivacyLine(
                    "The microphone",
                    "The app holds no microphone permission and could not use one. It asks macOS a yes-or-no question — does this app have an input stream open — and nothing is ever listened to, recorded or transcribed."
                )
            }

            SectionLabel("Terms")

            SettingCard {
                PrivacyLine(
                    "Your licence",
                    "HashNotch is free software under the GNU General Public License, version 3 or later. You may use it for anything, read all of it, change it, and pass it on. Anything you distribute that is built on it must stay free too, with its source available."
                )
                SettingDivider()
                PrivacyLine(
                    "No warranty",
                    "It is provided as is, with no warranty of any kind. You run it at your own risk, and the author is not liable for any loss or damage arising from its use — as set out in sections 15 and 16 of the licence."
                )
                SettingDivider()
                PrivacyLine(
                    "What it is not for",
                    "The readings are for your information only. Do not rely on them where being wrong would be dangerous or costly — the temperatures, battery figures and token counts are read from your Mac and other tools, and none of them are guaranteed to be accurate or available."
                )
                SettingDivider()
                PrivacyLine(
                    "Your data is yours",
                    "There is no account, no server and no collection, so there is nothing for anyone to hand over, sell, lose or be compelled to produce. That is a property of the design rather than a promise about conduct, and you can confirm it by reading the source."
                )
                SettingDivider()
                PrivacyLine(
                    "Other people's names",
                    "Apple, Spotify, YouTube and every other product named in this app belong to their owners. They are named to say what works with what, and none of them endorse or are connected with this app."
                )
            }

            Text("Every line on this page is checkable by reading the source. The full detail is in SECURITY.md, and the licence in full is in the LICENSE file beside it.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }

    // MARK: Bindings

    private func enabledBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { settings.features[id]?.enabled ?? true },
            set: { value in settings.update(id) { $0.enabled = value } }
        )
    }

    private func styleBinding(_ id: String) -> Binding<String> {
        Binding(
            get: { settings.features[id]?.styleID ?? "default" },
            set: { value in settings.update(id) { $0.styleID = value } }
        )
    }

    private var loginDetail: String {
        // Ask WHY it is unavailable rather than assuming.
        //
        // This used to answer every unavailable case with "available once Hash
        // D Island is running from your Applications folder" — which is the
        // right answer for a bare binary and a false one on macOS 12, where the
        // app IS in Applications and opening at login genuinely cannot work
        // because the system interface for it did not exist yet. Telling
        // somebody to do a thing they have already done is the worst kind of
        // explanation: it costs them the attempt and teaches them not to
        // believe the next message.
        if let reason = loginItem.unavailableReason {
            return reason
        }
        if loginItem.needsApproval {
            return "macOS is waiting for you to allow this in System Settings."
        }
        return "Comes back every time you start your Mac."
    }

    /// One service's covers, on or off. Writing it also updates the policy the
    /// downloader runs on, so the switch and what the network actually does can
    /// never drift apart.
    private func artworkBinding(_ service: ArtworkService) -> Binding<Bool> {
        Binding(
            get: { settings.isArtworkEnabled(service) },
            set: { value in
                settings.setArtworkEnabled(service, value)
                ArtworkPolicy.setEnabledServices(settings.enabledArtworkServiceIDs)
            }
        )
    }

    /// Turning it on asks macOS for the permission at that moment, which is
    /// the only moment the request makes sense — an app that asks at launch for
    /// something it may never do is an app people say no to.
    ///
    /// The panel and this window go first, and that is not politeness. Both sit
    /// above the ordinary window level, so the Accessibility dialog opened
    /// BEHIND them: the switch was flipped, nothing appeared to happen, and the
    /// thing waiting for an answer was underneath the window it was asked from.
    ///
    /// The short wait is for the same reason the opening window waits — asking
    /// a window to close only starts a fade, and it is on screen throughout.
    /// Long enough for both to be gone, short enough to read as one action.
    private var mediaKeysBinding: Binding<Bool> {
        Binding(
            get: { settings.canPressMediaKeys },
            set: { value in
                settings.canPressMediaKeys = value
                if value {
                    onDismissAll()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        MediaControl.requestPermission()
                    }
                }
            }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            // Read the OS's actual login-item state, not our stored copy — the
            // user can also change it in System Settings behind our back.
            get: { loginItem.isSupported ? loginItem.isEnabled : settings.launchAtLogin },
            set: { value in
                // Writing it is a deliberate act, once, so the round trip it
                // costs is one nobody is waiting on a drawn frame for. The
                // kept answer is brought back in line straight after.
                let ok = LoginItem.setEnabled(value)
                settings.launchAtLogin = ok ? value : loginItem.isEnabled
                loginItem.refresh()
            }
        )
    }
}

/// A row whose button undoes something, and asks once before it does.
///
/// The confirmation is the row itself changing rather than a dialog, because
/// this window is borderless and floats beside the island — putting a sheet on
/// it means a second surface hovering over the first, for a question with two
/// words of context. Here the button is replaced in place by "Cancel" and a
/// confirm, so the question is asked exactly where the answer will land.
///
/// The reset is never one click away, even though the appearance one is cheap
/// to undo by hand. Someone who has spent time arranging their island should
/// not be able to lose it by clicking slightly the wrong thing.
private struct ResetRow: View {
    let title: String
    let detail: String
    let confirmLabel: String
    let action: () -> Void

    @State private var asking = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            SettingRow(title, detail: detail) {
                if !asking {
                    Button("Reset") { asking = true }
                        .buttonStyle(.bordered)
                }
            }
            // The question gets a line of its own under the description. Beside
            // it, two buttons took the row's room from the words and the
            // confirm button's own label was cut short — "Reset appear…" on the
            // one button whose words matter most, in a window that narrows to
            // stay beside the panel.
            if asking {
                HStack(spacing: 6) {
                    Button("Cancel") { asking = false }
                        .buttonStyle(.bordered)
                    Button(confirmLabel) {
                        asking = false
                        action()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                }
                .fixedSize()
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: asking)
    }
}

/// Drops one indicator onto another to reorder the list.
private struct ReorderDrop: DropDelegate {
    let target: String
    let order: [String]
    @Binding var dragging: String?
    /// How the row put down comes back to itself. The same spring the move ran
    /// on, so letting go is the end of one movement rather than a cut.
    let settle: Animation
    let apply: ([String]) -> Void

    func dropEntered(info: DropInfo) {
        guard let source = dragging, source != target else { return }
        apply(SettingsReorder.moving(source, before: target, in: order))
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        withAnimation(settle) { dragging = nil }
        return true
    }
}

/// Catches a drag that ended anywhere other than on a row.
///
/// `performDrop` is the only place the held id was cleared, and it only runs
/// when a drag lands ON a row. Let go over the gap between two rows, over the
/// tabs, or outside the window, and nothing ran — so the id stayed set for
/// the rest of the session. The row it named stayed dimmed, and every later
/// hover over any row fired a reorder against that stale id, which is what made
/// the settings window appear to freeze after reordering indicators.
///
/// This sits behind the whole list and accepts whatever the rows did not.
private struct ReorderCancel: DropDelegate {
    @Binding var dragging: String?
    let settle: Animation

    func performDrop(info: DropInfo) -> Bool {
        withAnimation(settle) { dragging = nil }
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .cancel) }
}

/// How the reordering moves, kept apart from the view so it can be checked.
///
/// One spring, scaled by the two things every other animation in this app is
/// scaled by: what the person asked for under Motion, and what this macOS can
/// draw in time. A settings window that ignored the Motion setting would be the
/// one place in the app that does.
public enum ReorderMotion {
    /// Seconds the move takes at Standard motion on a current system. The
    /// Motion setting moves it either side of this.
    ///
    /// Short enough that the list is never something you wait for, long enough
    /// that the eye can follow one row past another. Rows that arrive too
    /// quickly stop reading as having moved and start reading as having
    /// swapped, which tells you the order changed but not how.
    public static let baseResponse: Double = 0.34

    /// Just short of critical damping: a row arrives with the smallest
    /// suggestion of weight and does not bounce past its place. A list that
    /// bounces looks like a toy, and this one is a list of settings.
    public static let damping: Double = 0.86

    public static func response(
        for motion: AppearanceSettings.Motion,
        on generation: SystemGeneration = .current
    ) -> Double {
        baseResponse * motion.responseScale * generation.motionScale
    }
}

/// The reordering itself, kept apart from the view so it can be checked.
public enum SettingsReorder {
    /// `source` lifted out of the list and dropped at `target`'s position.
    /// Unknown ids leave the order untouched rather than corrupting it.
    public static func moving(_ source: String, before target: String, in order: [String]) -> [String] {
        guard source != target,
              let from = order.firstIndex(of: source),
              let to = order.firstIndex(of: target)
        else { return order }

        var ids = order
        ids.remove(at: from)
        ids.insert(source, at: to)
        return ids
    }
}

// MARK: Small building blocks

/// Published so a feature that supplies its own settings page can build it out
/// of the same pieces the window's own pages are built from. A page that looks
/// like a stranger inside the window is worse than no page.
public struct PageHeader: View {
    let title: String
    let detail: String

    public init(_ title: String, detail: String) {
        self.title = title
        self.detail = detail
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 19, weight: .semibold, design: .rounded))
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

public struct SettingCard<Content: View>: View {
    @ViewBuilder var content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(14)
            .background(
                // Raised a little off the window, the way the menu bar panel's
                // tiles are: lit along the top edge, resting on a soft shadow.
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.13), Color.white.opacity(0.04)],
                                    startPoint: .top, endPoint: .bottom),
                                lineWidth: 1)
                    )
                    .background(OuterShadow(
                        shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                        color: .black.opacity(0.35), radius: 4, y: 2))
            )
    }
}

public struct SettingRow<Control: View>: View {
    let title: String
    let detail: String
    @ViewBuilder var control: Control

    /// Whether the control sits below the label rather than beside it.
    ///
    /// Beside is right for a switch, which is small and reads as part of the
    /// same line. It is wrong for a slider or a row of choices: the column here
    /// is about 270 points wide, and a 220-point control beside a label leaves
    /// the label 40 points to live in. Those go underneath, full width, where
    /// they have room and line up with each other down the page.
    ///
    /// **The rule, since this has now been got wrong twice:** anything wider
    /// than about 120 points must be stacked. A control with a fixed width wins
    /// the space outright, and the label does not merely wrap — it runs out of
    /// room to wrap between words and starts breaking them mid-word, so "Accent
    /// colour" comes out as "Accen / t colour". `minimumLabelWidth` below makes
    /// that fail visibly rather than quietly.
    let stacked: Bool

    public init(
        _ title: String,
        detail: String,
        stacked: Bool = false,
        @ViewBuilder control: () -> Control
    ) {
        self.title = title
        self.detail = detail
        self.stacked = stacked
        self.control = control()
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 12.5, weight: .medium))
            Text(detail)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                // Explanations are sentences, and sentences need leading. Set
                // solid they read as a wall and the eye skips them, which is
                // the opposite of what an explanation is for.
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    public var body: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 11) {
                    label
                    control.frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                HStack(alignment: .center, spacing: 16) {
                    label
                        // The words come first. Without this a control that can
                        // stretch takes what it likes and the label is left
                        // breaking mid-word to fit whatever remains.
                        .layoutPriority(1)
                        .frame(minWidth: settingRowMinimumLabelWidth, alignment: .leading)
                    Spacer(minLength: 8)
                    control
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 9)
    }

}

/// The least room a label may have beside its control before the pairing is
/// simply wrong and the row should be stacked instead. Enough for two words of
/// the title at this size, so a squeeze shows up as a row that overflows its
/// card rather than as text quietly shredded between letters.
///
/// File scope rather than a member: `SettingRow` is generic over its control,
/// and a generic type cannot hold a stored static.
private let settingRowMinimumLabelWidth: CGFloat = 150

/// A quiet heading between cards, so a long page reads as a few short lists
/// rather than one unbroken column of reassurance.
private struct SectionLabel: View {
    let text: String

    public init(_ text: String) { self.text = text }

    public var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.white.opacity(0.42))
            .padding(.top, 4)
    }
}

/// One macOS permission, answered in the three parts anybody actually wants.
///
/// When am I asked, why, and what breaks if I say no. Prose makes you hunt for
/// all three and usually omits the last, which is the one that decides whether
/// refusing feels safe — so it is given its own line, in its own colour, on
/// every row. A permission page that only argues for saying yes is a page
/// nobody believes.
private struct PermissionRow: View {
    let icon: String
    let name: String
    let asked: String
    let why: String
    let ifDenied: String

    public var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // The icon sits beside the NAME only, not beside the whole row.
            // Indenting three paragraphs past it cost a fifth of the column,
            // and this column is about 285 points wide.
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 19, height: 19)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(0.07))
                    )
                Text(name)
                    .font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 0)
            }
            .padding(.bottom, 1)

            labelled("Asked", asked, tint: .white.opacity(0.5))
            labelled("For", why, tint: .white.opacity(0.5))
            labelled("If you refuse", ifDenied, tint: .green.opacity(0.9))
        }
    }

    /// The label reads as a lead-in to the sentence rather than a column beside
    /// it, so the text keeps the full width of the card.
    ///
    /// It was a fixed 68-point label with the text in what remained, which is a
    /// perfectly good shape in a wide window and a bad one here: it left about
    /// 200 points for prose, so every line broke after three or four words and
    /// each permission grew into a tall grey ribbon. Concatenated `Text` flows
    /// as one paragraph — the label is simply its first word, set apart by
    /// weight and colour instead of by position.
    private func labelled(_ label: String, _ text: String, tint: Color) -> some View {
        // Built as one attributed string rather than two concatenated `Text`s:
        // styling a `Text` with `foregroundStyle` needs macOS 14, and the older
        // `foregroundColor` is deprecated loudly enough to fail the build's
        // no-warnings gate. `AttributedString` does the same job from macOS 12.
        var head = AttributedString(label.uppercased() + "  ")
        head.font = .system(size: 9, weight: .bold)
        head.foregroundColor = tint
        var rest = AttributedString(text)
        rest.font = .system(size: 10.5)
        rest.foregroundColor = .secondary

        return Text(head + rest)
            .lineSpacing(1.5)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PrivacyLine: View {
    let title: String
    let detail: String

    public init(_ title: String, _ detail: String) {
        self.title = title
        self.detail = detail
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 11))
                .foregroundStyle(.green)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12, weight: .medium))
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
    }
}

public struct SettingDivider: View {
    public init() {}

    public var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(height: 1)
            // A hairline with nothing either side of it does not separate
            // anything; it just draws a line through a wall of text.
            .padding(.vertical, 2)
    }
}

private extension View {
    /// `scrollIndicators(.never)` where it exists, and nothing where it does
    /// not. Kept as one modifier so the call site reads as intent rather than
    /// as a version check in the middle of a layout.
    @ViewBuilder
    func hideScrollIndicatorsIfPossible() -> some View {
        if #available(macOS 13, *) {
            self.scrollIndicators(.never)
        } else {
            self
        }
    }

    /// Starts a reorder, carrying `preview` under the pointer where macOS can
    /// be told what to carry, and the system's own snapshot of the row where it
    /// cannot. Monterey has no `onDrag(_:preview:)`, and a drag that works
    /// while looking plainer is the right thing to lose there.
    @ViewBuilder
    func dragToReorder<Preview: View>(
        _ data: @escaping () -> NSItemProvider,
        @ViewBuilder preview: () -> Preview
    ) -> some View {
        if #available(macOS 13, *) {
            self.onDrag(data, preview: preview)
        } else {
            self.onDrag(data)
        }
    }
}

private extension SettingsView {
    /// Says what the sliders currently amount to, including the case where they
    /// amount to nothing — turning the lines off is a preference, not a fault,
    /// and the row should say so rather than describing a line that is not there.
    var separatorDetail: String {
        let thickness = settings.appearance.separatorThickness
        guard thickness > 0, settings.appearance.separatorOpacity > 0 else {
            return "Off — the indicators run together."
        }
        let percent = Int((settings.appearance.separatorOpacity * 100).rounded())
        return String(format: "%.1f pt at %d%% between each indicator.", thickness, percent)
    }
}

/// A single-word answer, for the things that are simply none.
///
/// The word carries it. A tile that says "None" in the accent colour, with four
/// words under it saying what of, is read in the time it takes to glance —
/// where the same fact inside a paragraph is read by nobody. Reserved for
/// claims that really are absolute, so the format itself means something.
struct PrivacyNone: View {
    let title: String
    let detail: String

    public init(_ title: String, _ detail: String) {
        self.title = title
        self.detail = detail
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
            Text("None")
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(detail)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.42))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.045))
        )
    }
}

/// A heading and the card it names, as one piece.
///
/// Laid out as siblings on the page, a heading got the page's full gap above
/// AND below it, so it sat exactly halfway between two cards and belonged to
/// neither. Held together, the heading is close to its own card and a full gap
/// from the one before.
public struct SettingSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    public init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // In by a few points, so the heading lines up with the rounded
            // card below it rather than with its outer edge.
            SettingGroupLabel(title).padding(.leading, 4)
            SettingCard { content }
        }
    }
}

/// An on/off setting, drawn as the switch macOS's own settings use.
///
/// SwiftUI's default on the Mac is a checkbox, which is right in a form and
/// wrong beside a sentence: a small square box at the end of a line reads as
/// something to tick, not something that is on. One shared piece, so every
/// switch in the window is the same size.
public struct SettingSwitch: View {
    @Binding var isOn: Bool

    public init(isOn: Binding<Bool>) { self._isOn = isOn }

    public var body: some View {
        Toggle("", isOn: $isOn)
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
    }
}

/// A quiet heading inside a card, for when a group of controls needs naming but
/// does not need a sentence.
public struct SettingGroupLabel: View {
    let text: String

    public init(_ text: String) { self.text = text }

    public var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9, weight: .semibold))
            .kerning(1.0)
            .foregroundStyle(.white.opacity(0.4))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 2)
    }
}


/// Which pages the features bring to the settings window.
///
/// A free function rather than a line inside the view, so the rule can be
/// checked. It was `.first` for a long time, which meant a second feature's page
/// vanished without a word — and nothing could have caught that, because the
/// rule lived inside a `View` where no check can reach it.
package enum SettingsTabs {
    // The strip's own measurements, named here so the rule below is about the
    // real numbers rather than about numbers that look like them.
    package static let horizontalPadding: CGFloat = 12
    package static let spacing: CGFloat = 4
    package static let labelSize: CGFloat = 11
    package static let iconSize: CGFloat = 12
    package static let iconLabelGap: CGFloat = 5
    /// Padding either side of the named tab's icon and label.
    package static let selectedPadding: CGFloat = 11
    /// The least an icon-only tab may be squeezed to: still a comfortable
    /// target for a pointer.
    package static let iconTabWidth: CGFloat = 28

    /// How wide the strip needs to be with `selectedLabelWidth` showing on one
    /// tab and the other `count - 1` as icons at their narrowest.
    ///
    /// The window narrows to stay beside the panel, so this is what decides
    /// whether a page's name can be shown at all. A label that will not fit is
    /// not truncated with an ellipsis here — it pushes the strip wider than the
    /// window, which is why the checks hold it against the narrowest width the
    /// window may take, for every page's name.
    package static func requiredWidth(tabs count: Int, selectedLabelWidth: CGFloat) -> CGFloat {
        guard count > 0 else { return 0 }
        let named = selectedPadding * 2 + (iconSize + 4) + iconLabelGap + selectedLabelWidth
        let icons = CGFloat(count - 1) * iconTabWidth
        return horizontalPadding * 2 + spacing * CGFloat(count - 1) + named + icons
    }

    /// Every tab title the window would show, fixed pages first.
    package static func allTitles(features: [FeatureDescriptor]) -> [String] {
        SettingsView.Section.allCases.filter { $0 != .supplied }.map(\.title)
            + suppliedTitles(features)
    }

    package static func supplied(by features: [FeatureDescriptor]) -> [FeatureSettingsPage] {
        features.compactMap(\.page)
    }

    package static func suppliedTitles(_ features: [FeatureDescriptor]) -> [String] {
        supplied(by: features).map(\.title)
    }
}
