// 文件说明: 综合当前 Profile 与原生界面线索识别当前 Space。
// 按优先级选择唯一结果；缺失或歧义继续降级，并记录每个来源的结论。
import Foundation

struct SpaceEvidence {
    var selectedSpaceIDs: [String] = []
    var spaceButtonName: String?
    var profileName: String?
    var selectedTabTitle: String?
}

struct SpaceResolution {
    var spaceID: String?
    var diagnostics: String
}

enum SpaceResolver {
    static func resolve(_ snapshot: BrowserSnapshot, evidence: SpaceEvidence) -> SpaceResolution {
        let profiles = snapshot.profiles
        let matchingProfiles = profiles.filter { $0.name == evidence.profileName }
        let spaces = matchingProfiles.isEmpty ? profiles.flatMap(\.spaces) : matchingProfiles.flatMap(\.spaces)
        var notes: [String] = []
        var resolvedID: String?
        var resolvedSource: String?
        var uniqueEvidenceIDs = Set<String>()

        func record(_ source: String, matches: [BrowserSpace], unavailable: String? = nil) {
            if let unavailable {
                notes.append("\(source): \(unavailable)")
            } else if matches.isEmpty {
                notes.append("\(source): 没有对应 Space")
            } else if matches.count > 1 {
                notes.append("\(source): \(matches.count) 个候选，无法唯一确定")
            } else {
                let id = matches[0].id
                uniqueEvidenceIDs.insert(id)
                notes.append("\(source): 唯一候选 id=\(id)")
                if resolvedID == nil {
                    resolvedID = id
                    resolvedSource = source
                }
            }
        }

        func recordName(_ source: String, _ name: String?) {
            guard let name, !name.isEmpty else {
                record(source, matches: [], unavailable: "未提供名称")
                return
            }
            record(source, matches: spaces.filter { $0.name == name })
        }

        if evidence.profileName == nil {
            notes.append("个人资料菜单: 没有唯一勾选项，使用全部 Profile")
        } else if matchingProfiles.isEmpty {
            notes.append("个人资料菜单: 名称未匹配到 Profile，使用全部 Profile")
        } else {
            notes.append("个人资料菜单: 匹配 \(matchingProfiles.count) 个 Profile，限定 \(spaces.count) 个 Space")
        }
        record("原生选中状态", matches: spaces.filter { evidence.selectedSpaceIDs.contains($0.id) },
               unavailable: evidence.selectedSpaceIDs.isEmpty ? "没有选中 ID" : nil)
        recordName("Space 按钮", evidence.spaceButtonName)
        record("Profile 唯一空间", matches: matchingProfiles.count == 1 ? spaces : [],
               unavailable: matchingProfiles.count == 1 ? nil : "当前 Profile 不能唯一确定")
        let allSpaces = profiles.flatMap(\.spaces)
        record("全局唯一空间", matches: allSpaces.count == 1 ? allSpaces : [],
               unavailable: allSpaces.count == 1 ? nil : "列表中的 Space 总数不是一个")
        if matchingProfiles.count != 1 {
            record("标签标题", matches: [], unavailable: "当前 Profile 不能唯一确定")
        } else if let title = evidence.selectedTabTitle, !title.isEmpty {
            record("标签标题", matches: spaces.filter { space in
                space.recentTabTitles.contains { !$0.isEmpty && (title == $0 || title.hasPrefix($0 + " - ")) }
            })
        } else {
            record("标签标题", matches: [], unavailable: "没有唯一选中的标签标题")
        }
        if uniqueEvidenceIDs.count > 1 {
            notes.append("结果: 来源冲突，候选 ID=\(uniqueEvidenceIDs.sorted().joined(separator: ","))，保持现有高亮")
            return SpaceResolution(spaceID: nil, diagnostics: notes.joined(separator: "\n"))
        }
        notes.append(resolvedSource.map { "结果: 使用\($0)，id=\(resolvedID!)" } ?? "结果: 无法唯一确定，保持现有高亮")
        return SpaceResolution(spaceID: resolvedID, diagnostics: notes.joined(separator: "\n"))
    }
}
