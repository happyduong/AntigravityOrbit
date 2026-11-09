import SwiftUI
import AppKit

// MARK: - Settings Tab Enumeration
public enum SettingsTab: Int, CaseIterable {
    case accounts = 0
    case rotation = 1
    case system = 2
    case about = 3

    public var title: String {
        switch self {
        case .accounts: return L10n.tr("settings.tab_accounts").trimmingCharacters(in: .whitespaces)
        case .rotation: return L10n.tr("settings.tab_rotation").trimmingCharacters(in: .whitespaces)
        case .system: return L10n.tr("settings.tab_system").trimmingCharacters(in: .whitespaces)
        case .about: return L10n.tr("menu.about").replacingOccurrences(of: "...", with: "").trimmingCharacters(in: .whitespaces)
        }
    }

    public var icon: String {
        switch self {
        case .accounts: return "person.2.fill"
        case .rotation: return "arrow.triangle.2.circlepath"
        case .system: return "gearshape.fill"
        case .about: return "info.circle.fill"
        }
    }

    public var iconColor: Color {
        switch self {
        case .accounts: return .blue
        case .rotation: return .orange
        case .system: return .gray
        case .about: return .purple
        }
    }
}

// MARK: - Settings View Model
public class SettingsViewModel: ObservableObject {
    @Published public var selectedTab: SettingsTab = .accounts
    @Published public var accounts: [AccountStatus] = []
    @Published public var autoRotateEnabled: Bool = ConfigManager.shared.config.autoRotateEnabled
    @Published public var thresholdPercentage: Int = ConfigManager.shared.config.thresholdPercentage
    @Published public var checkIntervalSeconds: Int = ConfigManager.shared.config.checkIntervalSeconds
    @Published public var showAccountAlias: Bool = ConfigManager.shared.config.showAccountAlias
    @Published public var launchAtLogin: Bool = LaunchAtLoginManager.shared.isEnabled
    @Published public var notificationsEnabled: Bool = ConfigManager.shared.config.notificationsEnabled
    @Published public var soundEnabled: Bool = ConfigManager.shared.config.soundEnabled
    @Published public var currentLanguage: AppLanguage = LocalizationManager.shared.currentLanguage
    @Published public var hoveredAccountId: String? = nil
    @Published public var activeTooltip: String? = nil
    @Published public var spinDegree: Double = 0
    @Published public var countdownTick: Int = 0

    private var countdownTimer: Timer?

    public func startLiveCountdownTimer() {
        guard countdownTimer == nil else { return }
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.countdownTick += 1
        }
    }

    public func stopLiveCountdownTimer() {
        countdownTimer?.invalidate()
        countdownTimer = nil
    }

    deinit {
        countdownTimer?.invalidate()
    }

    // Action Closures
    public var onRefreshQuotas: (() -> Void)?
    public var onSetActiveAccount: ((String) -> Void)?
    public var onEditAlias: ((AccountStatus) -> Void)?
    public var onSelectModel: ((String, String) -> Void)?
    public var onDeleteAccount: ((AccountStatus) -> Void)?
    public var onAddBrowserOAuth: (() -> Void)?
    public var onAddFromIde: (() -> Void)?
    public var onAddFromJson: (() -> Void)?
    public var onToggleAutoRotate: (() -> Void)?
    public var onUpdateThreshold: ((Int) -> Void)?
    public var onUpdateInterval: ((Int) -> Void)?
    public var onToggleShowAlias: (() -> Void)?
    public var onToggleLaunchAtLogin: (() -> Void)?
    public var onToggleNotifications: (() -> Void)?
    public var onToggleSound: (() -> Void)?
    public var onSetLanguage: ((AppLanguage) -> Void)?
    public var onOpenDesktopApp: (() -> Void)?
    public var onOpenIde: (() -> Void)?

    public init() {
        syncFromConfig()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleLanguageChanged),
            name: .languageDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAvatarChanged),
            name: .avatarDidChange,
            object: nil
        )
    }

    @objc private func handleLanguageChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.currentLanguage = LocalizationManager.shared.currentLanguage
            self.objectWillChange.send()
        }
    }

    @objc private func handleAvatarChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.objectWillChange.send()
        }
    }

    public func syncFromConfig() {
        let cfg = ConfigManager.shared.config
        self.autoRotateEnabled = cfg.autoRotateEnabled
        self.thresholdPercentage = cfg.thresholdPercentage
        self.checkIntervalSeconds = cfg.checkIntervalSeconds
        self.showAccountAlias = cfg.showAccountAlias
        self.launchAtLogin = LaunchAtLoginManager.shared.isEnabled
        self.notificationsEnabled = cfg.notificationsEnabled
        self.soundEnabled = cfg.soundEnabled
        self.currentLanguage = LocalizationManager.shared.currentLanguage
    }

    public func updateAccounts(accounts: [AccountStatus]) {
        self.accounts = accounts
    }

    public var activeAccount: AccountStatus? {
        return accounts.first(where: { $0.isCurrent })
    }

    public var standbyAccounts: [AccountStatus] {
        return accounts.filter { !$0.isCurrent }
    }

    public var nextRotationAccount: AccountStatus? {
        guard accounts.count > 1, let active = activeAccount else { return nil }
        guard let currentIndex = accounts.firstIndex(where: { $0.id == active.id }) else { return nil }

        let threshold = thresholdPercentage
        for offset in 1..<accounts.count {
            let nextIndex = (currentIndex + offset) % accounts.count
            let candidate = accounts[nextIndex]
            let pct = candidate.gemini5hPercentage ?? candidate.remainingPercentage
            if pct > threshold {
                return candidate
            }
        }

        let nonActive = accounts.filter { $0.id != active.id }
        return nonActive.max(by: {
            ($0.gemini5hPercentage ?? $0.remainingPercentage) < ($1.gemini5hPercentage ?? $1.remainingPercentage)
        })
    }
}

// MARK: - Main Settings View (macOS Sidebar Split-View Layout)
public struct SettingsView: View {
    @ObservedObject public var viewModel: SettingsViewModel

    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        HStack(spacing: 0) {
            // Left Sidebar (~200px)
            SettingsSidebarView(viewModel: viewModel)
                .frame(width: 200)
                .background(VisualEffectBackground())

            Divider()
                .opacity(0.4)

            // Right Content Area
            SettingsContentView(viewModel: viewModel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(minWidth: 720, minHeight: 520)
    }
}

// MARK: - Sidebar View
private struct SettingsSidebarView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Header
            Text(L10n.tr("settings.sidebar_config"))
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.secondary)
                .tracking(0.8)
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 2)

            // Navigation List Items
            ForEach(SettingsTab.allCases, id: \.self) { tab in
                SidebarTabButton(
                    tab: tab,
                    isSelected: viewModel.selectedTab == tab,
                    count: tab == .accounts ? viewModel.accounts.count : nil
                ) {
                    viewModel.selectedTab = tab
                }
            }

            Spacer()
        }
    }
}

private struct SidebarTabButton: View {
    let tab: SettingsTab
    let isSelected: Bool
    let count: Int?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                // SF Symbol with Rounded Box
                ZStack {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(tab.iconColor.opacity(isSelected ? 0.9 : 0.8))
                        .frame(width: 22, height: 22)

                    Image(systemName: tab.icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                }

                Text(tab.title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(isSelected ? .white : .primary)

                Spacer()

                if let count = count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(isSelected ? Color.white.opacity(0.25) : Color.secondary.opacity(0.2))
                        .foregroundColor(isSelected ? .white : .secondary)
                        .cornerRadius(10)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isSelected ? Color.accentColor : Color.clear)
            .cornerRadius(7)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .padding(.horizontal, 8)
    }
}

// MARK: - Content View Router
private struct SettingsContentView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(spacing: 0) {
            switch viewModel.selectedTab {
            case .accounts:
                AccountsTabPane(viewModel: viewModel)
            case .rotation:
                RotationTabPane(viewModel: viewModel)
            case .system:
                SystemTabPane(viewModel: viewModel)
            case .about:
                AboutTabPane(viewModel: viewModel)
            }
        }
        .padding(20)
    }
}

// MARK: - Tab 1: Accounts Management Pane
private struct AccountsTabPane: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header Bar
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(L10n.tr("settings.tab_accounts").trimmingCharacters(in: .whitespaces))
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.primary)

                        if !viewModel.accounts.isEmpty {
                            Text("\(viewModel.accounts.count) \(L10n.tr("settings.tab_accounts").trimmingCharacters(in: .whitespaces).lowercased())")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Color.secondary.opacity(0.15))
                                .foregroundColor(.secondary)
                                .cornerRadius(5)
                        }
                    }

                    Text(L10n.tr("settings.accounts_desc"))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }

                Spacer()

                HStack(spacing: 8) {
                    // Refresh Button with Spin Animation (Synchronized with Popover)
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.6)) {
                            viewModel.spinDegree += 360
                        }
                        viewModel.onRefreshQuotas?()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10, weight: .semibold))
                                .rotationEffect(.degrees(viewModel.spinDegree))
                            Text(L10n.tr("menu.refresh_quota"))
                                .font(.system(size: 11, weight: .medium))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
                        .cornerRadius(6)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color(NSColor.separatorColor).opacity(0.4), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())

                    // Add Account Dropdown Menu
                    Menu {
                        Button(action: {
                            viewModel.onAddBrowserOAuth?()
                        }) {
                            HStack {
                                Text("🌐 \(L10n.tr("settings.btn_login_browser"))")
                            }
                        }

                        Button(action: {
                            viewModel.onAddFromIde?()
                        }) {
                            HStack {
                                Text("⚡ \(L10n.tr("settings.btn_import_ide"))")
                            }
                        }

                        Button(action: {
                            viewModel.onAddFromJson?()
                        }) {
                            HStack {
                                Text("📄 \(L10n.tr("settings.btn_import_json"))")
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                            Text(L10n.tr("settings.btn_add_account"))
                                .font(.system(size: 11.5, weight: .semibold))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.accentColor)
                        .foregroundColor(.white)
                        .cornerRadius(6)
                    }
                    .menuStyle(BorderlessButtonMenuStyle())
                    .menuIndicator(.hidden)
                }
            }

            // Options Bar (Alias Toggle & Status Legend)
            HStack {
                Toggle(isOn: Binding(
                    get: { viewModel.showAccountAlias },
                    set: { _ in viewModel.onToggleShowAlias?() }
                )) {
                    Text(L10n.tr("settings.show_alias_checkbox"))
                        .font(.system(size: 11.5))
                        .foregroundColor(.primary)
                }
                .toggleStyle(CheckboxToggleStyle())

                Spacer()

                // Status Dots Legend
                HStack(spacing: 8) {
                    HStack(spacing: 3) {
                        Circle().fill(Color.green).frame(width: 6, height: 6)
                        Text(">30%").font(.system(size: 9.5)).foregroundColor(.secondary)
                    }
                    HStack(spacing: 3) {
                        Circle().fill(Color.orange).frame(width: 6, height: 6)
                        Text("≤30%").font(.system(size: 9.5)).foregroundColor(.secondary)
                    }
                    HStack(spacing: 3) {
                        Circle().fill(Color.red).frame(width: 6, height: 6)
                        Text("≤\(viewModel.thresholdPercentage)%").font(.system(size: 9.5)).foregroundColor(.secondary)
                    }
                }
            }
            .padding(.horizontal, 2)

            // Accounts List or Empty State
            if viewModel.accounts.isEmpty {
                SettingsEmptyAccountsView(viewModel: viewModel)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        // Section 1: Active Account (Hero Card)
                        if let active = viewModel.activeAccount {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("⭐ " + L10n.tr("settings.sub_active").uppercased())
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.secondary)
                                    .tracking(0.6)
                                    .padding(.horizontal, 2)

                                SettingsActiveHeroCard(account: active, viewModel: viewModel)
                            }
                        }

                        // Section 2: Standby Accounts
                        if !viewModel.standbyAccounts.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L10n.tr("popover.standby_accounts", viewModel.standbyAccounts.count))
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.secondary)
                                    .tracking(0.6)
                                    .padding(.horizontal, 2)

                                VStack(spacing: 6) {
                                    ForEach(viewModel.standbyAccounts, id: \.id) { acc in
                                        SettingsStandbyAccountRow(account: acc, viewModel: viewModel)
                                    }
                                }
                            }
                        }

                        // Section 3: Smart Tip Card
                        HStack(alignment: .center, spacing: 8) {
                            Text("💡")
                                .font(.system(size: 12))
                            Text(L10n.tr("settings.rotation_note"))
                                .font(.system(size: 10.5))
                                .foregroundColor(.secondary)
                                .lineLimit(3)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.secondary.opacity(0.06))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color(NSColor.separatorColor).opacity(0.25), lineWidth: 0.5)
                        )
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}

// MARK: - Active Account Hero Card
private struct SettingsActiveHeroCard: View {
    let account: AccountStatus
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(spacing: 10) {
            // Top Row: Avatar, Identity, Active Badge
            HStack(spacing: 10) {
                AccountAvatarView(
                    accountId: account.id,
                    pictureUrl: account.picture,
                    displayName: account.displayName(showAlias: viewModel.showAccountAlias),
                    isCurrent: true,
                    size: 32
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(account.displayName(showAlias: viewModel.showAccountAlias))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    Text(account.displayTierName)
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.18))
                        .foregroundColor(.secondary)
                        .cornerRadius(4)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .help(account.email)

                Spacer()

                Button(action: {
                    viewModel.onEditAlias?(account)
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "pencil")
                            .font(.system(size: 9.5))
                        Text(L10n.tr("settings.btn_edit_alias").replacingOccurrences(of: "...", with: ""))
                            .font(.system(size: 10.5))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Color.secondary.opacity(0.12))
                    .cornerRadius(5)
                }
                .buttonStyle(PlainButtonStyle())
            }

            // Middle: Dual Progress Bars with Countdown Reset Time
            VStack(spacing: 8) {
                // 5-Hour Limit
                VStack(spacing: 3) {
                    HStack {
                        Text(L10n.tr("popover.5h_limit"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.primary)

                        Spacer()

                        if let countdown = PopoverUIHelper.formatCountdown(account.geminiResetTime) {
                            Text(String(format: L10n.tr("popover.reset_in"), countdown))
                                .font(.system(size: 9.5))
                                .foregroundColor(.secondary)
                        }

                        Text("\(pct5h)%")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(PopoverUIHelper.quotaColor(pct5h, threshold: viewModel.thresholdPercentage))
                    }

                    QuotaProgressBar(
                        percentage: pct5h,
                        height: 6,
                        tintColor: PopoverUIHelper.quotaColor(pct5h, threshold: viewModel.thresholdPercentage)
                    )
                }

                // Weekly Limit (if available)
                if let weekly = account.geminiWeeklyPercentage {
                    VStack(spacing: 3) {
                        HStack {
                            Text(L10n.tr("popover.weekly_limit"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.primary)

                            Spacer()

                            if let countdown = PopoverUIHelper.formatCountdown(account.geminiWeeklyResetTime) {
                                Text(String(format: L10n.tr("popover.reset_in"), countdown))
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.secondary)
                            }

                            Text("\(weekly)%")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundColor(.blue)
                        }

                        QuotaProgressBar(
                            percentage: weekly,
                            height: 6,
                            tintColor: Color.blue.opacity(0.85)
                        )
                    }
                }

                // Gemini 4 Argon Limit (if available)
                if let argon = account.geminiArgonPercentage {
                    VStack(spacing: 3) {
                        HStack {
                            Text("Gemini 4 Argon")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.primary)

                            Spacer()

                            if let countdown = PopoverUIHelper.formatCountdown(account.geminiArgonResetTime) {
                                Text(String(format: L10n.tr("popover.reset_in"), countdown))
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.secondary)
                            }

                            Text("\(argon)%")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundColor(.purple)
                        }

                        QuotaProgressBar(
                            percentage: argon,
                            height: 6,
                            tintColor: Color.purple.opacity(0.85)
                        )
                    }
                }
            }
            .padding(9)
            .background(Color(NSColor.controlBackgroundColor).opacity(0.35))
            .cornerRadius(8)

            // Bottom Row: Model Selector Menu & Edit Alias Button
            HStack {
                AccountModelSelectorMenu(account: account, onSelectModel: viewModel.onSelectModel)

                Spacer()
            }
        }
        .padding(12)
        .background(Color.green.opacity(0.05))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.green.opacity(0.4), lineWidth: 0.8)
        )
    }

    private var pct5h: Int {
        return account.gemini5hPercentage ?? account.remainingPercentage
    }
}

// MARK: - Settings Arrow Tooltip ViewModifier
private struct SettingsTooltipModifier: ViewModifier {
    let tooltipId: String
    let text: String
    let alignment: Alignment
    let offsetY: CGFloat
    @ObservedObject var viewModel: SettingsViewModel

    private var arrowDirection: TooltipArrowDirection {
        return offsetY < 0 ? .down : .up
    }

    private var arrowPosition: TooltipArrowPosition {
        if alignment == .bottomTrailing || alignment == .topTrailing || alignment == .trailing {
            return .trailing
        } else if alignment == .bottomLeading || alignment == .topLeading || alignment == .leading {
            return .leading
        } else {
            return .center
        }
    }

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.1)) {
                    if hovering {
                        viewModel.activeTooltip = tooltipId
                    } else if viewModel.activeTooltip == tooltipId {
                        viewModel.activeTooltip = nil
                    }
                }
            }
            .overlay(
                Group {
                    if viewModel.activeTooltip == tooltipId {
                        DynamicArrowTooltipView(
                            text: text,
                            arrowDirection: arrowDirection,
                            arrowPosition: arrowPosition
                        )
                        .offset(y: offsetY)
                        .transition(.opacity)
                        .zIndex(999)
                    }
                },
                alignment: alignment
            )
    }
}

private extension View {
    func settingsTooltip(
        id: String,
        text: String,
        viewModel: SettingsViewModel,
        alignment: Alignment = .bottomTrailing,
        offsetY: CGFloat = 22
    ) -> some View {
        self.modifier(
            SettingsTooltipModifier(
                tooltipId: id,
                text: text,
                alignment: alignment,
                offsetY: offsetY,
                viewModel: viewModel
            )
        )
    }
}

// MARK: - Standby Account Row Card
private struct SettingsStandbyAccountRow: View {
    let account: AccountStatus
    @ObservedObject var viewModel: SettingsViewModel

    private var isHovered: Bool {
        return viewModel.hoveredAccountId == account.id
    }

    var body: some View {
        VStack(spacing: 7) {
            // Tier 1: Identity & Primary Actions
            HStack(spacing: 8) {
                // Status Traffic Light Dot
                Text(statusDot)
                    .font(.system(size: 8))

                // Avatar
                AccountAvatarView(
                    accountId: account.id,
                    pictureUrl: account.picture,
                    displayName: account.displayName(showAlias: viewModel.showAccountAlias),
                    isCurrent: false,
                    size: 26
                )

                // Name & Tier Pill underneath
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.displayName(showAlias: viewModel.showAccountAlias))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    Text(account.displayTierName)
                        .font(.system(size: 8.5, weight: .medium))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.16))
                        .foregroundColor(.secondary)
                        .cornerRadius(4)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .help(account.email)

                Spacer(minLength: 12)

                // Action Buttons Group (Guaranteed single line, never wraps)
                HStack(spacing: 6) {
                    // Activate Button
                    Button(action: {
                        viewModel.onSetActiveAccount?(account.id)
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 9))
                            Text(L10n.tr("settings.btn_activate"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.accentColor)
                        .foregroundColor(.white)
                        .cornerRadius(5)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)

                    // Edit Alias Button
                    Button(action: {
                        viewModel.onEditAlias?(account)
                    }) {
                        Image(systemName: "pencil")
                            .font(.system(size: 10))
                            .foregroundColor(.primary)
                            .frame(width: 24, height: 24)
                            .background(Color.secondary.opacity(0.12))
                            .cornerRadius(5)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PlainButtonStyle())
                    .settingsTooltip(
                        id: "edit_\(account.id)",
                        text: L10n.tr("settings.btn_edit_alias").replacingOccurrences(of: "...", with: ""),
                        viewModel: viewModel,
                        alignment: .bottomTrailing,
                        offsetY: 22
                    )

                    // Delete Account Button
                    Button(action: {
                        viewModel.onDeleteAccount?(account)
                    }) {
                        Image(systemName: "trash")
                            .font(.system(size: 10))
                            .foregroundColor(.red)
                            .frame(width: 24, height: 24)
                            .background(Color.red.opacity(0.1))
                            .cornerRadius(5)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PlainButtonStyle())
                    .settingsTooltip(
                        id: "delete_\(account.id)",
                        text: L10n.tr("settings.btn_delete_account").replacingOccurrences(of: "🗑️ ", with: "").replacingOccurrences(of: "🗑️", with: ""),
                        viewModel: viewModel,
                        alignment: .bottomTrailing,
                        offsetY: 22
                    )
                }
                .fixedSize(horizontal: true, vertical: false)
            }

            Divider()
                .opacity(0.25)

            // Tier 2: Model Selector (Left) & Quota Metrics with Countdowns (Right)
            HStack(spacing: 8) {
                // Model Selector Menu
                AccountModelSelectorMenu(account: account, onSelectModel: viewModel.onSelectModel)

                Spacer(minLength: 10)

                // Quota Badges
                HStack(spacing: 12) {
                    // 5-Hour Quota
                    HStack(spacing: 3) {
                        Text("5h:")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)

                        Text("\(pct5h)%")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(PopoverUIHelper.quotaColor(pct5h, threshold: viewModel.thresholdPercentage))
                            .fixedSize(horizontal: true, vertical: false)

                        if let countdown = PopoverUIHelper.formatCountdown(account.geminiResetTime) {
                            Text("• \(countdown)")
                                .font(.system(size: 9))
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)

                    // Weekly Quota (if available)
                    if let weekly = account.geminiWeeklyPercentage {
                        HStack(spacing: 3) {
                            Text(L10n.tr("popover.weekly_limit") + ":")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)

                            Text("\(weekly)%")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(.blue)
                                .fixedSize(horizontal: true, vertical: false)

                            if let countdown = PopoverUIHelper.formatCountdown(account.geminiWeeklyResetTime) {
                                Text("• \(countdown)")
                                    .font(.system(size: 9))
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    // Gemini 4 Argon Quota (if available)
                    if let argon = account.geminiArgonPercentage {
                        HStack(spacing: 3) {
                            Text("Argon:")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)

                            Text("\(argon)%")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(.purple)
                                .fixedSize(horizontal: true, vertical: false)

                            if let countdown = PopoverUIHelper.formatCountdown(account.geminiArgonResetTime) {
                                Text("• \(countdown)")
                                    .font(.system(size: 9))
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(isHovered ? Color.secondary.opacity(0.1) : Color(NSColor.controlBackgroundColor).opacity(0.28))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color(NSColor.separatorColor).opacity(isHovered ? 0.6 : 0.35), lineWidth: 0.5)
        )
        .contentShape(Rectangle())
        .zIndex(isHovered ? 10 : 1)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.1)) {
                if hovering {
                    viewModel.hoveredAccountId = account.id
                } else if viewModel.hoveredAccountId == account.id {
                    viewModel.hoveredAccountId = nil
                }
            }
        }
    }

    private var pct5h: Int {
        return account.gemini5hPercentage ?? account.remainingPercentage
    }

    private var statusDot: String {
        if pct5h < 0 || pct5h <= viewModel.thresholdPercentage { return "🔴" }
        if pct5h <= 30 { return "🟡" }
        return "🟢"
    }
}

private struct SettingsEmptyAccountsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "person.crop.circle.badge.plus")
                .font(.system(size: 38))
                .foregroundColor(.secondary)

            Text(L10n.tr("settings.no_accounts_linked"))
                .font(.system(size: 14, weight: .bold))

            Text(L10n.tr("settings.no_accounts_desc"))
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            HStack(spacing: 10) {
                Button(action: {
                    viewModel.onAddBrowserOAuth?()
                }) {
                    Text(L10n.tr("settings.btn_login_browser"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.accentColor)
                        .foregroundColor(.white)
                        .cornerRadius(6)
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: {
                    viewModel.onAddFromIde?()
                }) {
                    Text(L10n.tr("settings.btn_import_ide"))
                        .font(.system(size: 11.5))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.secondary.opacity(0.15))
                        .cornerRadius(6)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.2))
        .cornerRadius(10)
    }
}

// MARK: - Tab 2: Rotation Settings Pane
private struct RotationTabPane: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr("settings.rotation_strategy"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.primary)

                Text(L10n.tr("settings.rotation_subtitle"))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            // Grouped Settings Card
            VStack(spacing: 12) {
                // Auto Rotate Switch
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("settings.auto_rotate_title"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.primary)

                        Text(L10n.tr("settings.auto_rotate_desc"))
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                    }

                    Spacer()

                    Toggle("", isOn: Binding(
                        get: { viewModel.autoRotateEnabled },
                        set: { _ in viewModel.onToggleAutoRotate?() }
                    ))
                    .toggleStyle(SwitchToggleStyle())
                    .labelsHidden()
                }

                Divider()
                    .opacity(0.5)

                // Threshold Selector
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.tr("settings.threshold_label"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primary)

                        Spacer()

                        Text("\(viewModel.thresholdPercentage)%")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(.green)
                    }

                    HStack(spacing: 6) {
                        ForEach([5, 10, 15, 20, 25], id: \.self) { val in
                            Button(action: {
                                viewModel.onUpdateThreshold?(val)
                            }) {
                                Text("\(val)%")
                                    .font(.system(size: 11, weight: viewModel.thresholdPercentage == val ? .bold : .regular, design: .monospaced))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .background(viewModel.thresholdPercentage == val ? Color.accentColor : Color.secondary.opacity(0.12))
                                    .foregroundColor(viewModel.thresholdPercentage == val ? .white : .primary)
                                    .cornerRadius(6)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }

                    Text(L10n.tr("settings.threshold_desc"))
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }

                Divider()
                    .opacity(0.5)

                // Interval Picker
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("settings.interval_label"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primary)

                        Text(L10n.tr("settings.interval_desc"))
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Picker("", selection: Binding(
                        get: { viewModel.checkIntervalSeconds },
                        set: { val in viewModel.onUpdateInterval?(val) }
                    )) {
                        Text(String(format: L10n.tr("settings.interval_seconds"), 30)).tag(30)
                        Text(String(format: L10n.tr("settings.interval_seconds"), 60)).tag(60)
                        Text(String(format: L10n.tr("settings.interval_minutes"), 2)).tag(120)
                        Text(String(format: L10n.tr("settings.interval_minutes"), 5)).tag(300)
                    }
                    .pickerStyle(MenuPickerStyle())
                    .frame(width: 160)
                }
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor).opacity(0.35))
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color(NSColor.separatorColor).opacity(0.4), lineWidth: 0.5)
            )

            // Rotation Note Card
            HStack(alignment: .center, spacing: 8) {
                Text("💡")
                    .font(.system(size: 12))
                Text(L10n.tr("settings.rotation_note"))
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .lineLimit(3)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.06))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color(NSColor.separatorColor).opacity(0.25), lineWidth: 0.5)
            )

            Spacer()
        }
    }
}

// MARK: - Tab 3: System Settings Pane
private struct SystemTabPane: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr("settings.tab_system"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.primary)

                Text(L10n.tr("settings.system_subtitle"))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            // Grouped Settings Card
            VStack(spacing: 12) {
                // Language Selection
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("settings.language_section"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.primary)

                        Text(L10n.tr("settings.language_instant_note"))
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Picker("", selection: Binding(
                        get: { viewModel.currentLanguage },
                        set: { lang in viewModel.onSetLanguage?(lang) }
                    )) {
                        ForEach(AppLanguage.allCases, id: \.self) { lang in
                            Text("\(lang.flag)  \(lang.displayName)").tag(lang)
                        }
                    }
                    .pickerStyle(MenuPickerStyle())
                    .frame(width: 170)
                }

                Divider()
                    .opacity(0.5)

                // Launch at Login Switch
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("settings.launch_at_login"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primary)

                        Text(L10n.tr("settings.launch_at_login_desc"))
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                    }

                    Spacer()

                    Toggle("", isOn: Binding(
                        get: { viewModel.launchAtLogin },
                        set: { _ in viewModel.onToggleLaunchAtLogin?() }
                    ))
                    .toggleStyle(SwitchToggleStyle())
                    .labelsHidden()
                }

                Divider()
                    .opacity(0.5)

                // Notifications Switch
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("settings.notifications_section"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primary)

                        Text(L10n.tr("settings.enable_notifications"))
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Toggle("", isOn: Binding(
                        get: { viewModel.notificationsEnabled },
                        set: { _ in viewModel.onToggleNotifications?() }
                    ))
                    .toggleStyle(SwitchToggleStyle())
                    .labelsHidden()
                }

                Divider()
                    .opacity(0.5)

                // Sound Switch
                HStack {
                    Text(L10n.tr("settings.enable_sound"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.primary)

                    Spacer()

                    Toggle("", isOn: Binding(
                        get: { viewModel.soundEnabled },
                        set: { _ in viewModel.onToggleSound?() }
                    ))
                    .toggleStyle(SwitchToggleStyle())
                    .labelsHidden()
                }
            }
            .padding(14)
            .background(Color(NSColor.controlBackgroundColor).opacity(0.35))
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color(NSColor.separatorColor).opacity(0.4), lineWidth: 0.5)
            )

            // Quick App Launchers Card
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.tr("settings.quick_links"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.secondary)
                    .tracking(0.5)

                HStack(spacing: 8) {
                    Button(action: {
                        viewModel.onOpenDesktopApp?()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.forward.app")
                            Text(L10n.tr("settings.open_app"))
                        }
                        .font(.system(size: 11))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.secondary.opacity(0.12))
                        .cornerRadius(6)
                    }
                    .buttonStyle(PlainButtonStyle())

                    Button(action: {
                        viewModel.onOpenIde?()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left.forwardslash.chevron.right")
                            Text(L10n.tr("settings.open_ide"))
                        }
                        .font(.system(size: 11))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.secondary.opacity(0.12))
                        .cornerRadius(6)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }

            Spacer()
        }
    }
}

// MARK: - Tab 4: About & Credits Pane
private struct AboutTabPane: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(spacing: 12) {
            Spacer()

            // App Icon
            if let icon = loadSettingsAppIcon() {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 72, height: 72)
                    .cornerRadius(16)
                    .shadow(radius: 6)
            } else {
                Image(systemName: "bolt.circle.fill")
                    .resizable()
                    .foregroundColor(.accentColor)
                    .frame(width: 64, height: 64)
            }

            Text("Antigravity Orbit for macOS")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.primary)

            Text(L10n.tr("about.app_version"))
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)

            Text(L10n.tr("about.app_desc"))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            // Info Card
            VStack(spacing: 6) {
                HStack {
                    Text(L10n.tr("about.author_label"))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("Happy Duong (phucduongqb@gmail.com)")
                        .fontWeight(.medium)
                }
                Divider().opacity(0.4)
                HStack {
                    Text(L10n.tr("about.license_label"))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("MIT Open Source License")
                        .font(.system(.body, design: .monospaced))
                        .foregroundColor(.green)
                }
            }
            .font(.system(size: 11))
            .padding(12)
            .frame(maxWidth: 420)
            .background(Color(NSColor.controlBackgroundColor).opacity(0.35))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color(NSColor.separatorColor).opacity(0.4), lineWidth: 0.5)
            )

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func loadSettingsAppIcon() -> NSImage? {
        if let path = Bundle.main.path(forResource: "AppIcon1024", ofType: "png"),
           let img = NSImage(contentsOfFile: path) {
            return img
        }
        if let path = Bundle.main.path(forResource: "AppIcon", ofType: "icns"),
           let img = NSImage(contentsOfFile: path) {
            return img
        }
        return NSApp.applicationIconImage
    }
}

