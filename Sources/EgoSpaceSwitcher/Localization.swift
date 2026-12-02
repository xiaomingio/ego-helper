// 文件说明: 统一选择中英文界面语言，保存用户覆盖值并格式化界面文案。
// 系统首选语言为简体或繁体中文时默认中文，其余默认英文。
import Foundation

enum AppLanguage: String, CaseIterable {
    case chinese = "zh-Hans"
    case english = "en"

    var title: String { self == .chinese ? "中文" : "English" }

    static func resolve(saved: String?, preferredLanguages: [String]) -> AppLanguage {
        if let saved, let language = AppLanguage(rawValue: saved) { return language }
        let system = preferredLanguages.first?.lowercased().replacingOccurrences(of: "_", with: "-") ?? ""
        return system == "zh" || system.hasPrefix("zh-") ? .chinese : .english
    }

    static func current(defaults: UserDefaults = .standard) -> AppLanguage {
        resolve(saved: defaults.string(forKey: "language"), preferredLanguages: Locale.preferredLanguages)
    }

    func save(in defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: "language")
    }
}

struct LocalizedText: ExpressibleByStringInterpolation {
    let key: String
    let arguments: [String]

    init(_ key: String) { self.key = key; arguments = [] }
    init(stringLiteral value: String) { self.init(value) }
    init(stringInterpolation: StringInterpolation) {
        key = stringInterpolation.key
        arguments = stringInterpolation.arguments
    }

    struct StringInterpolation: StringInterpolationProtocol {
        var key = ""
        var arguments: [String] = []
        init(literalCapacity: Int, interpolationCount: Int) {
            key.reserveCapacity(literalCapacity)
            arguments.reserveCapacity(interpolationCount)
        }
        mutating func appendLiteral(_ literal: String) { key += literal }
        mutating func appendInterpolation<T>(_ value: T) {
            key += "%@"
            arguments.append(String(describing: value))
        }
    }
}

enum L10n {
    static func text(_ text: LocalizedText, language: AppLanguage = .current()) -> String {
        let translated = language == .english ? english[text.key] ?? text.key : text.key
        guard !text.arguments.isEmpty else { return translated }
        return String(format: translated, arguments: text.arguments)
    }

    private static let english: [String: String] = [
        " · 需要辅助功能权限": " · Accessibility permission required",
        "%@（右键新建 Space）": "%@ (right-click to create a Space)",
        "%@（点击折叠/展开）": "%@ (click to collapse or expand)",
        "Agent 控制": "Agent Controlled",
        "人工接管": "Handed Off to User",
        "Ego Browser 未运行。": "Ego Browser is not running.",
        "Ego Space Switcher · %@ 个 Profile": "Ego Space Switcher · %@ Profiles",
        "Ego Space Switcher · Ego Browser 未运行": "Ego Space Switcher · Ego Browser is not running",
        "Ego Lite 连接失败。请打开浏览器后重试。": "Could not connect to Ego Lite. Open the browser and try again.",
        "Ego 没有可用窗口，请先打开浏览器窗口。": "No Ego window is available. Open a browser window first.",
        "Space 切换未完成，请重试。": "The Space switch did not complete. Try again.",
        "Space 已创建，列表暂未更新，请刷新后切换。": "The Space was created. Refresh the list to switch to it.",
        "Space 已创建，自动切换失败。请点击新 Space 切换。": "The Space was created. Click it to switch.",
        "Space 总数": "Total Spaces",
        "Space 按钮未接受切换操作，请重试。": "The Space button did not accept the action. Try again.",
        "上移": "Move Up",
        "下移": "Move Down",
        "中": "Medium",
        "中等": "Medium",
        "为浮层留出位置": "Make Room for Panels",
        "允许辅助功能…": "Allow Accessibility…",
        "关闭 %@": "Close %@",
        "关闭 Space": "Close Space",
        "关闭“%@”的所有 Space？": "Close all Spaces in “%@”?",
        "关闭所有 Space…": "Close All Spaces…",
        "关闭所有 Space？": "Close all Spaces?",
        "关闭此 Profile 的所有 Space…": "Close All Spaces in This Profile…",
        "关闭结果未确认，请刷新列表检查后再重试。": "Closure could not be confirmed. Refresh the list before trying again.",
        "切换目标仍在关闭范围内，未执行关闭。请刷新后重试。": "The destination is also marked for closure. Nothing was closed. Refresh and try again.",
        "刷新 Spaces": "Refresh Spaces",
        "取消": "Cancel",
        "在 %@ 中新建 Space": "New Space in %@",
        "大": "Large",
        "始终显示": "Always Show",
        "字体大小": "Font Size",
        "开机启动": "Launch at Login",
        "宽": "Wide",
        "宽度 %@ pt": "Width %@ pt",
        "将关闭全部 %@ 个 Space 及其中的标签页，随后进入一个新的空白 Space。": "All %@ Spaces and their tabs will close. A new blank Space will remain open.",
        "将关闭此 Profile 下的 %@ 个 Space 及其中的标签页。": "This will close all %@ Spaces and their tabs in this Profile.",
        "小": "Small",
        "展开": "Expand",
        "已关闭 %@ 个 Space，还有 %@ 个未关闭，可能有任务正在运行。请稍后重试。": "Closed %@ Spaces. %@ could not be closed and may have running tasks. Try again later.",
        "找不到 Ego 的“打开空间”按钮，请更新 Ego 后重试。": "Could not find Ego’s Open Spaces button. Update Ego and try again.",
        "找不到可切换的剩余 Space，未执行关闭。请刷新后重试。": "No remaining Space was found to switch to. Nothing was closed. Refresh and try again.",
        "找不到用于新建 Space 的 Profile，请刷新后重试。": "Could not find a Profile for the new Space. Refresh and try again.",
        "折叠": "Collapse",
        "新 Space 暂未出现在列表中，未执行关闭。请刷新后重试。": "The new Space has not appeared in the list. Nothing was closed. Refresh and try again.",
        "新建结果未确认，请刷新列表检查后再重试。": "Creation could not be confirmed. Refresh the list before trying again.",
        "无法关闭所选 Space，请刷新后重试。": "Could not close the selected Spaces. Refresh and try again.",
        "无法切换到这个 Space，请将 Ego 窗口移到前台后重试。": "Could not switch to this Space. Bring the Ego window to the front and try again.",
        "无法打开空间概览。": "Could not open the Space overview.",
        "无法确认目标卡片的位置，请刷新后重试。": "Could not identify the target Space card. Refresh and try again.",
        "无法读取 Space 列表，请更新 Ego Lite 后重试。": "Could not read the Space list. Update Ego Lite and try again.",
        "无法调整 Ego 窗口，请手动为侧栏留出位置。": "Could not resize the Ego window. Make room for the panel manually.",
        "无法更新开机启动设置：%@": "Could not update Launch at Login: %@",
        "显示时机": "Show Panels",
        "未找到 Ego Lite 命令行工具。请先打开 Ego Lite 并安装 ego-browser。": "Ego Lite’s command-line tool was not found. Open Ego Lite and install ego-browser.",
        "未找到 ego-browser，请先打开 Ego Lite。": "ego-browser was not found. Open Ego Lite first.",
        "未找到这个 Space，请刷新后重试。": "This Space was not found. Refresh and try again.",
        "未能确认新的空白 Space，未执行关闭。请刷新后重试。": "The new blank Space could not be confirmed. Nothing was closed. Refresh and try again.",
        "查看错误": "View Error",
        "浮层宽度": "Panel Width",
        "浮层高度": "Panel Height",
        "点击折叠/展开 · 拖动调整 %@ 的顺序": "Click to collapse or expand · Drag to reorder %@",
        "空闲 Profile (%@)": "Idle Profiles (%@)",
        "空间卡片与列表未能对应，请刷新后重试。": "The Space cards could not be matched to the list. Refresh and try again.",
        "窄": "Narrow",
        "窗口激活时显示": "When Window Is Active",
        "语言": "Language",
        "请允许辅助功能后再为侧栏留出位置。": "Allow Accessibility access to make room for the panel.",
        "请在系统设置 → 隐私与安全性 → 辅助功能中允许 Ego Space Switcher。": "Allow Ego Space Switcher in System Settings → Privacy & Security → Accessibility.",
        "请在系统设置的“辅助功能”中允许 Ego Space Switcher。": "Allow Ego Space Switcher in System Settings → Accessibility.",
        "请在系统设置 → 通用 → 登录项中允许 Ego Space Switcher 开机启动。": "Allow Ego Space Switcher in System Settings → General → Login Items.",
        "跟随浏览器高度": "Match Browser Height",
        "进入保留的 Space 失败，未执行关闭。请手动切换后重试。": "Could not switch to the remaining Space. Nothing was closed. Switch manually and try again.",
        "退出 Ego Space Switcher": "Quit Ego Space Switcher",
        "适应内容": "Fit Content",
        "重试": "Retry",
        "随后进入一个新的空白 Space。": " A new blank Space will remain open.",
    ]
}
