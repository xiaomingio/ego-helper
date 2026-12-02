// 文件说明: 按 Profile 展示 Ego Lite Spaces，维护高亮并提供切换、新建和关闭入口。
import SwiftUI

enum SpaceOwnership: String, Equatable {
    case user
    case agent
    case agentDelegatedToUser

    init(rawOwnership: String?) {
        switch rawOwnership {
        case "agent": self = .agent
        case "agentDelegatedToUser": self = .agentDelegatedToUser
        default: self = .user
        }
    }

    var statusLabel: String? {
        switch self {
        case .user: return nil
        case .agent: return L10n.text("Agent 控制")
        case .agentDelegatedToUser: return L10n.text("人工接管")
        }
    }
}

struct BrowserSpace: Identifiable, Equatable {
    let id: String
    let name: String
    var ownership: SpaceOwnership = .user
    var recentTabTitles: [String] = []
}

struct BrowserProfile: Identifiable, Equatable {
    let id: String
    let name: String
    var spaces: [BrowserSpace]
    var avatarURL: URL? = nil
}

struct BrowserSnapshot: Equatable {
    var profiles: [BrowserProfile]
    var activeSpaceID: String?

    func removingSpaces(_ ids: Set<String>) -> BrowserSnapshot {
        var next = self
        for index in next.profiles.indices {
            next.profiles[index].spaces.removeAll { ids.contains($0.id) }
        }
        if let activeSpaceID, ids.contains(activeSpaceID) {
            next.activeSpaceID = nil
        }
        return next
    }

    func wouldBeEmpty(afterClosing ids: Set<String>) -> Bool {
        profiles.allSatisfy { $0.spaces.allSatisfy { ids.contains($0.id) } }
    }

    func firstSpace(preferredProfileID: String?, excluding ids: Set<String> = []) -> BrowserSpace? {
        if let preferredProfileID,
           let first = profiles.first(where: { $0.id == preferredProfileID })?.spaces.first(where: { !ids.contains($0.id) }) {
            return first
        }
        return profiles.lazy.compactMap { $0.spaces.first(where: { !ids.contains($0.id) }) }.first
    }
}

enum PanelWidthMode: String, CaseIterable {
    case compact
    case medium
    case wide

    var width: CGFloat {
        switch self {
        case .compact: return 28
        case .medium: return 120
        case .wide: return 160
        }
    }

    var title: String {
        switch self {
        case .compact: return L10n.text("窄")
        case .medium: return L10n.text("中等")
        case .wide: return L10n.text("宽")
        }
    }

}

enum PanelFontScale: String, CaseIterable {
    case small
    case medium
    case large

    var title: String {
        switch self {
        case .small: return L10n.text("小")
        case .medium: return L10n.text("中")
        case .large: return L10n.text("大")
        }
    }

    var scale: CGFloat {
        switch self {
        case .small: return 1.0
        case .medium: return 1.18
        case .large: return 1.36
        }
    }

    var rowScale: CGFloat {
        switch self {
        case .small: return 1.0
        case .medium: return 1.15
        case .large: return 1.30
        }
    }

}

enum PanelHeightMode: String, CaseIterable {
    case content
    case browser

    var title: String { self == .content ? L10n.text("适应内容") : L10n.text("跟随浏览器高度") }

    func height(contentHeight: CGFloat, browserHeight: CGFloat) -> CGFloat {
        let limit = max(0, browserHeight)
        return self == .browser ? limit : min(max(contentHeight, 80), limit)
    }
}

@MainActor
final class SpaceModel: ObservableObject {
    @Published var language = AppLanguage.current() {
        didSet { language.save() }
    }
    @Published var snapshot: BrowserSnapshot?
    @Published var error: String?
    @Published var busy = false
    @Published var switchingSpaceID: String? {
        didSet {
            if let switchingSpaceID {
                selectSpace(switchingSpaceID)
            }
        }
    }
    // 点击使旧的异步读取失效，避免切换前的结果覆盖本次目标。
    private(set) var selectionRevision: UInt64 = 0
    // 展示位置保留最近一次点击或唯一识别结果，与本轮实际识别结果分开。
    @Published private(set) var highlightedSpaceID: String?
    @Published var canInteract = false
    private var nativeCreation: (existingIDs: Set<String>, deadline: Date)?

    func expectNativeCreation(existingIDs: Set<String>) {
        selectionRevision += 1
        nativeCreation = (existingIDs, Date().addingTimeInterval(30))
    }

    func cancelNativeCreation() {
        nativeCreation = nil
    }

    func invalidatePendingReads() {
        selectionRevision += 1
    }

    func removeSpaces(_ ids: Set<String>) {
        cancelNativeCreation()
        invalidatePendingReads()
        guard let snapshot else { return }
        apply(snapshot.removingSpaces(ids))
    }

    func selectSpace(_ id: String) {
        guard snapshot?.profiles.contains(where: { $0.spaces.contains(where: { $0.id == id }) }) == true else { return }
        cancelNativeCreation()
        selectionRevision += 1
        highlightedSpaceID = id
    }
    @Published var pinned = (UserDefaults.standard.object(forKey: "pinned") as? Bool ?? true) {
        didSet {
            UserDefaults.standard.set(pinned, forKey: "pinned")
            onPinnedChange(pinned)
        }
    }
    @Published var reserveSpace = UserDefaults.standard.bool(forKey: "reserveSpace") {
        didSet {
            UserDefaults.standard.set(reserveSpace, forKey: "reserveSpace")
            onLayoutChange()
        }
    }
    static let widthRange: ClosedRange<CGFloat> = 28...320
    @Published private(set) var panelWidth: CGFloat = {
        let saved = UserDefaults.standard.double(forKey: "panelWidth")
        let preset = PanelWidthMode(rawValue: UserDefaults.standard.string(forKey: "panelWidthMode") ?? "") ?? .medium
        return saved > 0 ? min(max(saved, widthRange.lowerBound), widthRange.upperBound) : preset.width
    }() {
        didSet {
            UserDefaults.standard.set(panelWidth, forKey: "panelWidth")
            onLayoutChange()
        }
    }
    @Published var heightMode = PanelHeightMode(
        rawValue: UserDefaults.standard.string(forKey: "panelHeightMode") ?? ""
    ) ?? .content {
        didSet {
            UserDefaults.standard.set(heightMode.rawValue, forKey: "panelHeightMode")
            onLayoutChange()
        }
    }
    @Published var fontScale = PanelFontScale(
        rawValue: UserDefaults.standard.string(forKey: "panelFontScale") ?? ""
    ) ?? .small {
        didSet {
            UserDefaults.standard.set(fontScale.rawValue, forKey: "panelFontScale")
            onLayoutChange()
        }
    }
    @Published var collapsedProfileIDs: Set<String> = Set(
        UserDefaults.standard.stringArray(forKey: "collapsedProfileIDs") ?? []
    ) {
        didSet { UserDefaults.standard.set(Array(collapsedProfileIDs), forKey: "collapsedProfileIDs") }
    }
    @Published var showEmptyProfiles = false

    var menuHeaderHeight: CGFloat = 0
    var menuListHeight: CGFloat = 0

    var measuredContentHeight: CGFloat? {
        didSet {
            if oldValue != measuredContentHeight {
                onLayoutChange()
            }
        }
    }

    var activate: (BrowserSpace) -> Void = { _ in }
    var create: (BrowserProfile) -> Void = { _ in }
    var close: (BrowserSpace) -> Void = { _ in }
    var closeProfile: (BrowserProfile) -> Void = { _ in }
    var refresh: () -> Void = {}
    var onLayoutChange: () -> Void = {}
    var onPinnedChange: (Bool) -> Void = { _ in }
    private let profileOrder: ProfileOrder
    private let dragSession = UUID().uuidString

    init(profileOrder: ProfileOrder = ProfileOrder()) {
        self.profileOrder = profileOrder
    }

    var isCompact: Bool { panelWidth < 100 }

    func setPanelWidth(_ value: CGFloat) {
        let adjusted = min(max(value.rounded(), Self.widthRange.lowerBound), Self.widthRange.upperBound)
        if adjusted != panelWidth { panelWidth = adjusted }
    }

    func toggleCollapse(_ profileID: String) {
        if collapsedProfileIDs.contains(profileID) {
            collapsedProfileIDs.remove(profileID)
        } else {
            collapsedProfileIDs.insert(profileID)
        }
    }

    var estimatedContentHeight: CGFloat {
        guard let snapshot else { return 120 }
        let rs = fontScale.rowScale
        let nonEmpty = snapshot.profiles.filter { !$0.spaces.isEmpty }
        let empty = snapshot.profiles.filter { $0.spaces.isEmpty }
        var height: CGFloat = (isCompact ? 24 : 53) * rs
        for (index, profile) in nonEmpty.enumerated() {
            height += (isCompact ? 26 : 30) * rs
            if !collapsedProfileIDs.contains(profile.id) {
                height += CGFloat(profile.spaces.count) * (28 * rs)
            }
            if index < nonEmpty.count - 1 {
                height += 6
            }
        }
        if !empty.isEmpty {
            if !nonEmpty.isEmpty {
                height += 6
                height += 24 * rs
            }
            if showEmptyProfiles || nonEmpty.isEmpty {
                height += CGFloat(empty.count) * (26 * rs)
            }
        }
        if error != nil { height += isCompact ? 26 * rs : 68 }
        return max(height, 80)
    }

    func apply(_ next: BrowserSnapshot) {
        var next = next
        next.profiles = profileOrder.arranged(next.profiles)
        if switchingSpaceID == nil, let observedID = next.activeSpaceID {
            highlightedSpaceID = observedID
        }
        if let highlightedSpaceID,
           !next.profiles.contains(where: { $0.spaces.contains(where: { $0.id == highlightedSpaceID }) }) {
            self.highlightedSpaceID = nil
        }
        snapshot = next
        if let creation = nativeCreation {
            let added = next.profiles.flatMap(\.spaces).filter { !creation.existingIDs.contains($0.id) }
            if Date() >= creation.deadline || added.count > 1 {
                cancelNativeCreation()
            } else if let created = added.first {
                // 先更新列表，selectSpace 才能校验并选中新 ID；新建目标优先于旧界面线索。
                selectSpace(created.id)
            }
        }
    }

    func reorder(profileID: String, beforeID: String?) {
        guard let snapshot,
              snapshot.profiles.contains(where: { $0.id == profileID }),
              beforeID == nil || snapshot.profiles.contains(where: { $0.id == beforeID }),
              profileOrder.move(profileID: profileID, beforeID: beforeID) else { return }
        apply(snapshot)
    }

    func dragPayload(for profileID: String) -> String {
        "ego-space-switcher-profile:\(dragSession):\(profileID)"
    }

    func acceptDrop(_ payloads: [String], beforeID: String?) -> Bool {
        let prefix = "ego-space-switcher-profile:\(dragSession):"
        guard payloads.count == 1, let payload = payloads.first, payload.hasPrefix(prefix),
              let snapshot else { return false }
        let id = String(payload.dropFirst(prefix.count))
        guard snapshot.profiles.contains(where: { $0.id == id }), id != beforeID,
              beforeID == nil || snapshot.profiles.contains(where: { $0.id == beforeID }) else { return false }
        reorder(profileID: id, beforeID: beforeID)
        return true
    }

    func move(_ profileID: String, by offset: Int) {
        guard let profiles = snapshot?.profiles,
              let index = profiles.firstIndex(where: { $0.id == profileID }),
              profiles.indices.contains(index + offset) else { return }
        let beforeIndex = offset < 0 ? index + offset : index + offset + 1
        reorder(profileID: profileID, beforeID: profiles.indices.contains(beforeIndex) ? profiles[beforeIndex].id : nil)
    }
}

struct SpaceList: View {
    @ObservedObject var model: SpaceModel
    @State private var dropProfileID: String?
    @State private var headerHeight: CGFloat = 0
    @State private var listHeight: CGFloat = 0
    @State private var errorHeight: CGFloat = 0
    @State private var showErrorDetails = false

    private var fontScale: PanelFontScale { model.fontScale }

    var body: some View {
        VStack(spacing: 0) {
            header
                .contentShape(Rectangle())
                .background(HeightReader(height: $headerHeight))
            Divider()
            if let snapshot = model.snapshot {
                let nonEmptyProfiles = snapshot.profiles.filter { !$0.spaces.isEmpty }
                let emptyProfiles = snapshot.profiles.filter { $0.spaces.isEmpty }
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(nonEmptyProfiles) { profile in
                            profileGroup(profile, activeID: model.highlightedSpaceID)
                        }
                        if !emptyProfiles.isEmpty {
                            emptyProfilesSection(
                                emptyProfiles,
                                compact: model.isCompact,
                                alwaysExpanded: nonEmptyProfiles.isEmpty
                            )
                                .overlay(alignment: .top) {
                                    if dropProfileID == "__end__" {
                                        Capsule().fill(Color.accentColor).frame(height: 2)
                                            .allowsHitTesting(false)
                                    }
                                }
                                .dropDestination(for: String.self) { payloads, _ in
                                    model.acceptDrop(payloads, beforeID: nil)
                                } isTargeted: { targeted in
                                    if targeted { dropProfileID = "__end__" }
                                    else if dropProfileID == "__end__" { dropProfileID = nil }
                                }
                        } else if !nonEmptyProfiles.isEmpty {
                            ProfileDropTarget { model.acceptDrop($0, beforeID: nil) }
                        }
                    }
                    .padding(model.isCompact ? 2 : 7)
                    .background(ScrollAppearance())
                    .background(HeightReader(height: $listHeight))
                }
                .scrollIndicators(.automatic)
            } else if model.error == nil {
                ProgressView().controlSize(.small).padding(16)
                Spacer(minLength: 0)
            }
            if let error = model.error {
                VStack(spacing: 0) {
                    if model.snapshot != nil { Divider() }
                    HStack(spacing: 4) {
                        Button { showErrorDetails.toggle() } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                                if !model.isCompact { Text(L10n.text("查看错误")).lineLimit(1) }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 26 * fontScale.rowScale)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RowStyle(active: false))
                        .help(error)
                        .accessibilityLabel(error)
                        .popover(isPresented: $showErrorDetails, arrowEdge: .trailing) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(error).fixedSize(horizontal: false, vertical: true)
                                Button(L10n.text("重试"), action: model.refresh).disabled(model.busy)
                            }
                            .padding(12)
                            .frame(width: 260)
                        }
                        if !model.isCompact {
                            Button(action: model.refresh) { Image(systemName: "arrow.clockwise") }
                                .buttonStyle(.borderless)
                                .help(L10n.text("重试")).accessibilityLabel(L10n.text("重试")).disabled(model.busy)
                        }
                    }
                    .font(.system(size: 11 * fontScale.scale))
                    .padding(.horizontal, model.isCompact ? 1 : 7)
                }
                .background(HeightReader(height: $errorHeight))
            }
        }
        .onChange(of: model.isCompact) { _, _ in updateMeasuredHeight() }
        .onChange(of: headerHeight) { _, _ in updateMeasuredHeight() }
        .onChange(of: listHeight) { _, _ in updateMeasuredHeight() }
        .onChange(of: errorHeight) { _, _ in updateMeasuredHeight() }
        .onChange(of: model.error) { _, newValue in
            if newValue == nil { errorHeight = 0; showErrorDetails = false }
            updateMeasuredHeight()
        }
        .id(model.language)
        .frame(width: model.panelWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: model.isCompact ? 9 : 13))
        .overlay {
            RoundedRectangle(cornerRadius: model.isCompact ? 9 : 13)
                .strokeBorder(.primary.opacity(0.12))
                .allowsHitTesting(false)
        }

    }

    private func updateMeasuredHeight() {
        model.menuHeaderHeight = headerHeight + 1
        model.menuListHeight = listHeight
        guard model.snapshot != nil, listHeight > 0 else {
            model.measuredContentHeight = nil
            return
        }
        let divider: CGFloat = 1
        let total = ceil(headerHeight + divider + listHeight + (model.error != nil ? errorHeight : 0))
        model.measuredContentHeight = total
    }

    private var header: some View {
        let fs = fontScale.scale
        return HStack(spacing: 4) {
            if !model.isCompact {
                Text("Spaces").font(.system(size: 13 * fs, weight: .semibold))
                Spacer(minLength: 0)
            }
            if let snapshot = model.snapshot {
                Text(snapshot.profiles.reduce(0) { $0 + $1.spaces.count }.formatted())
                    .font(.system(size: 10 * fs, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .accessibilityLabel(L10n.text("Space 总数"))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, model.isCompact ? 2 : 7)
        .padding(.vertical, model.isCompact ? 5 : 8)
    }

    private func profileGroup(_ profile: BrowserProfile, activeID: String?) -> some View {
        let collapsed = model.collapsedProfileIDs.contains(profile.id)
        let isCompact = model.isCompact
        return VStack(alignment: isCompact ? .center : .leading, spacing: 2) {
            ProfileHeaderRow(
                profile: profile,
                compact: isCompact,
                fontScale: fontScale,
                collapsed: collapsed,
                canInteract: model.canInteract && !model.busy,
                isFirst: model.snapshot?.profiles.first?.id == profile.id,
                isLast: model.snapshot?.profiles.last?.id == profile.id,
                dragPayload: model.dragPayload(for: profile.id),
                onToggleCollapse: { model.toggleCollapse(profile.id) },
                onCreate: { model.create(profile) },
                onCloseAll: { model.closeProfile(profile) },
                onMoveUp: { model.move(profile.id, by: -1) },
                onMoveDown: { model.move(profile.id, by: 1) }
            )
            .overlay(alignment: .top) {
                if dropProfileID == profile.id {
                    Capsule().fill(Color.accentColor).frame(height: 2)
                        .allowsHitTesting(false)
                }
            }
            .dropDestination(for: String.self) { payloads, _ in
                model.acceptDrop(payloads, beforeID: profile.id)
            } isTargeted: { targeted in
                if targeted { dropProfileID = profile.id }
                else if dropProfileID == profile.id { dropProfileID = nil }
            }

            if !collapsed {
                ForEach(profile.spaces) { space in
                    SpaceRowView(
                        space: space,
                        compact: isCompact,
                        fontScale: fontScale,
                        active: space.id == activeID,
                        disabled: model.busy || !model.canInteract,
                        onActivate: { model.activate(space) },
                        onClose: { model.close(space) }
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: isCompact ? .center : .leading)
        .padding(isCompact ? 1 : 4)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.035))
        )
    }

    private func emptyProfilesSection(_ profiles: [BrowserProfile], compact: Bool, alwaysExpanded: Bool) -> some View {
        let expanded = alwaysExpanded || model.showEmptyProfiles
        let fs = fontScale.scale
        let rs = fontScale.rowScale
        return VStack(alignment: compact ? .center : .leading, spacing: 2) {
            if !alwaysExpanded {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        model.showEmptyProfiles.toggle()
                    }
                } label: {
                    if compact {
                        HStack(spacing: 2) {
                            Spacer(minLength: 0)
                            Image(systemName: expanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 8 * fs, weight: .semibold))
                            Text("\(profiles.count)")
                                .font(.system(size: 10 * fs, weight: .medium).monospacedDigit())
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(.secondary)
                        .frame(height: 24 * rs)
                        .contentShape(Rectangle())
                    } else {
                        HStack(spacing: 4) {
                            Image(systemName: expanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 8 * fs, weight: .semibold))
                                .frame(width: 10 * rs)
                            Text(L10n.text("空闲 Profile (\(profiles.count))"))
                                .font(.system(size: 10.5 * fs, weight: .medium))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .frame(height: 24 * rs)
                        .contentShape(Rectangle())
                    }
                }
                .buttonStyle(RowStyle(active: false))
                .help(L10n.text("空闲 Profile (\(profiles.count))"))
            }

            if expanded {
                ForEach(profiles) { profile in
                    EmptyProfileRow(
                        profile: profile,
                        compact: compact,
                        fontScale: fontScale,
                        canInteract: model.canInteract && !model.busy,
                        onCreate: { model.create(profile) }
                    )
                }
            }
        }
    }
}

private struct ProfileHeaderRow: View {
    let profile: BrowserProfile
    let compact: Bool
    let fontScale: PanelFontScale
    let collapsed: Bool
    let canInteract: Bool
    let isFirst: Bool
    let isLast: Bool
    let dragPayload: String
    let onToggleCollapse: () -> Void
    let onCreate: () -> Void
    let onCloseAll: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void

    @State private var hovered = false

    var body: some View {
        let fs = fontScale.scale
        let rs = fontScale.rowScale
        return HStack(spacing: 4) {
            Button(action: onToggleCollapse) {
                if compact {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        ProfileAvatar(url: profile.avatarURL, size: 16 * rs)
                            .opacity(collapsed ? 0.6 : 1)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 22 * rs)
                    .contentShape(Rectangle())
                } else {
                    HStack(spacing: 5) {
                        ProfileAvatar(url: profile.avatarURL, size: 14 * rs)
                        Text(profile.name)
                            .font(.system(size: 10.5 * fs, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if collapsed {
                            Text("\(profile.spaces.count)")
                                .font(.system(size: 9.5 * fs, weight: .medium).monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                        Spacer(minLength: 0)
                        if hovered || collapsed {
                            Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                                .font(.system(size: 8 * fs, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.leading, 3)
                    .frame(height: 22 * rs)
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .draggable(dragPayload)
            .help(compact ? L10n.text("\(profile.name)（点击折叠/展开）") : L10n.text("点击折叠/展开 · 拖动调整 \(profile.name) 的顺序"))
            .contextMenu {
                Button(collapsed ? L10n.text("展开") : L10n.text("折叠"), action: onToggleCollapse)
                Button(L10n.text("在 \(profile.name) 中新建 Space"), action: onCreate).disabled(!canInteract)
                Button(L10n.text("关闭此 Profile 的所有 Space…"), role: .destructive, action: onCloseAll)
                    .disabled(!canInteract || profile.spaces.isEmpty)
                Divider()
                Button(L10n.text("上移"), action: onMoveUp).disabled(isFirst)
                Button(L10n.text("下移"), action: onMoveDown).disabled(isLast)
            }
            .accessibilityAction(named: Text(L10n.text("上移")), onMoveUp)
            .accessibilityAction(named: Text(L10n.text("下移")), onMoveDown)

            if hovered && !compact {
                Button(action: onCreate) {
                    Image(systemName: "plus")
                        .font(.system(size: 10 * fs, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20 * rs, height: 22 * rs)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowStyle(active: false))
                .help(L10n.text("在 \(profile.name) 中新建 Space"))
                .accessibilityLabel(L10n.text("在 \(profile.name) 中新建 Space"))
                .disabled(!canInteract)
                .transition(.opacity)
            }
        }
        .onHover { hovered = $0 }
    }
}

private struct EmptyProfileRow: View {
    let profile: BrowserProfile
    let compact: Bool
    let fontScale: PanelFontScale
    let canInteract: Bool
    let onCreate: () -> Void

    @State private var hovered = false

    var body: some View {
        let fs = fontScale.scale
        let rs = fontScale.rowScale
        return HStack(spacing: compact ? 0 : 5) {
            if compact {
                Spacer(minLength: 0)
                ProfileAvatar(url: profile.avatarURL, size: 16 * rs)
                Spacer(minLength: 0)
            } else {
                ProfileAvatar(url: profile.avatarURL, size: 14 * rs)
                Text(profile.name)
                    .font(.system(size: 10.5 * fs))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if hovered {
                    Button(action: onCreate) {
                        Image(systemName: "plus")
                            .font(.system(size: 10 * fs, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 20 * rs, height: 22 * rs)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowStyle(active: false))
                    .help(L10n.text("在 \(profile.name) 中新建 Space"))
                    .accessibilityLabel(L10n.text("在 \(profile.name) 中新建 Space"))
                    .disabled(!canInteract)
                }
            }
        }
        .padding(.horizontal, compact ? 0 : 5)
        .frame(height: 24 * rs)
        .contentShape(Rectangle())
        .background {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.primary.opacity(hovered ? 0.05 : 0))
        }
        .help(compact ? L10n.text("\(profile.name)（右键新建 Space）") : profile.name)
        .contextMenu {
            Button(L10n.text("在 \(profile.name) 中新建 Space"), action: onCreate).disabled(!canInteract)
        }
        .onHover { hovered = $0 }
    }
}

private struct SpaceRowView: View {
    let space: BrowserSpace
    let compact: Bool
    let fontScale: PanelFontScale
    let active: Bool
    let disabled: Bool
    let onActivate: () -> Void
    let onClose: () -> Void

    @State private var hovered = false

    private var compactBadgeText: String {
        let trimmed = space.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "S" }
        // 若名称形如 "Space 12"，优先提取末尾数字或首字符，便于极简模式区分。
        if let digits = trimmed.split(separator: " ").last, digits.allSatisfy(\.isNumber), digits.count <= 2 {
            return String(digits)
        }
        return String(trimmed.prefix(1)).uppercased()
    }

    private var rowForegroundColor: Color {
        switch space.ownership {
        case .user:
            return active ? Color.primary : Color.primary.opacity(0.85)
        case .agent:
            return Color(nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(srgbRed: 0.42, green: 0.62, blue: 0.90, alpha: 1)
                    : NSColor(srgbRed: 0.11, green: 0.31, blue: 0.72, alpha: 1)
            })
        case .agentDelegatedToUser:
            return Color(nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(srgbRed: 0.88, green: 0.42, blue: 0.40, alpha: 1)
                    : NSColor(srgbRed: 0.70, green: 0.14, blue: 0.14, alpha: 1)
            })
        }
    }

    private var rowHelpText: String {
        if let status = space.ownership.statusLabel {
            return "\(space.name) · \(status)"
        }
        return space.name
    }

    var body: some View {
        let fs = fontScale.scale
        let rs = fontScale.rowScale
        return HStack(spacing: 0) {
            Button(action: onActivate) {
                if compact {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Text(compactBadgeText)
                            .font(.system(size: 11 * fs, weight: active ? .bold : .medium).monospacedDigit())
                            .foregroundStyle(rowForegroundColor)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 26 * rs)
                    .contentShape(Rectangle())
                } else {
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(active ? Color.primary.opacity(0.75) : Color.clear)
                            .frame(width: 2.5, height: 12 * rs)
                        Text(space.name)
                            .font(.system(size: 11.5 * fs, weight: active ? .semibold : .regular))
                            .foregroundStyle(rowForegroundColor)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 5)
                    .padding(.trailing, hovered ? 2 : 6)
                    .frame(height: 26 * rs)
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .help(rowHelpText)
            .accessibilityLabel(rowHelpText)
            .accessibilityAddTraits(active ? .isSelected : [])
            .contextMenu {
                if !disabled {
                    Button(L10n.text("关闭 \(space.name)"), action: onClose)
                }
            }

            if hovered && !disabled && !compact {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5 * fs, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20 * rs, height: 26 * rs)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowStyle(active: false))
                .help(L10n.text("关闭 \(space.name)"))
                .accessibilityLabel(L10n.text("关闭 \(space.name)"))
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 6)
                .fill(
                    active
                        ? Color.primary.opacity(0.11)
                        : (hovered && !disabled ? Color.primary.opacity(0.06) : Color.clear)
                )
        }
        .overlay {
            if active {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color.primary.opacity(0.20), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .onHover { hovered = $0 }
        .disabled(disabled)
    }
}

private struct HeightReader: View {
    @Binding var height: CGFloat

    var body: some View {
        GeometryReader { proxy in
            Color.clear
                .onAppear { height = proxy.size.height }
                .onChange(of: proxy.size.height) { _, newValue in height = newValue }
        }
    }
}

private struct ProfileAvatar: View {
    let url: URL?
    var size: CGFloat = 14
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle").resizable().scaledToFit()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: url) {
            image = url.flatMap { NSImage(contentsOf: $0) }
        }
    }
}

private struct ScrollAppearance: NSViewRepresentable {
    func makeNSView(context: Context) -> ScrollAppearanceView {
        ScrollAppearanceView()
    }

    func updateNSView(_ view: ScrollAppearanceView, context: Context) {
        view.configure()
    }

    final class ScrollAppearanceView: NSView {
        private var scrollMonitor: Any?
        private var hideWork: DispatchWorkItem?
        private weak var configuredScroll: NSScrollView?

        deinit {
            if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
            hideWork?.cancel()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            configure()
        }

        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            configure()
        }

        func configure() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let scroll = self.enclosingScrollView,
                      self.configuredScroll !== scroll else { return }
                self.configuredScroll = scroll
                scroll.scrollerStyle = .overlay
                scroll.autohidesScrollers = true
                scroll.hasVerticalScroller = false
                if let monitor = self.scrollMonitor { NSEvent.removeMonitor(monitor) }
                self.scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self, weak scroll] event in
                    guard let self, let scroll, event.window === scroll.window,
                          scroll.bounds.contains(scroll.convert(event.locationInWindow, from: nil)) else { return event }
                    guard let document = scroll.documentView,
                          document.frame.height > scroll.contentView.bounds.height else { return event }
                    scroll.hasVerticalScroller = true
                    scroll.verticalScroller?.controlSize = .mini
                    scroll.flashScrollers()
                    self.hideWork?.cancel()
                    let hide = DispatchWorkItem { [weak scroll] in scroll?.hasVerticalScroller = false }
                    self.hideWork = hide
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: hide)
                    return event
                }
            }
        }
    }
}

private struct ProfileDropTarget: View {
    let accept: ([String]) -> Bool
    @State private var targeted = false

    var body: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(targeted ? Color.accentColor.opacity(0.35) : Color.clear)
            .frame(height: 10)
            .contentShape(Rectangle())
            .dropDestination(for: String.self) { payloads, _ in accept(payloads) }
                isTargeted: { targeted = $0 }
            .accessibilityHidden(true)
    }
}

private struct RowStyle: ButtonStyle {
    let active: Bool

    func makeBody(configuration: Configuration) -> some View {
        RowBody(configuration: configuration, active: active)
    }

    private struct RowBody: View {
        let configuration: Configuration
        let active: Bool
        @State private var hovered = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .background {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(active ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.06))
                        .opacity(active || (enabled && hovered) ? 1 : 0)
                }
                .opacity(configuration.isPressed ? 0.66 : 1)
                .onHover { hovered = $0 }
        }
    }
}
