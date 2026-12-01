// 文件说明: 按稳定 Profile ID 保存侧栏顺序，并保留暂时缺席的 Profile 位置。
// 新出现的 Profile 追加在已有顺序末尾；刷新数据不会重排用户顺序。
import Foundation

final class ProfileOrder {
    private let defaults: UserDefaults
    private var ids: [String]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var seen = Set<String>()
        ids = (defaults.stringArray(forKey: "profileOrder") ?? []).filter { seen.insert($0).inserted }
    }

    func arranged(_ profiles: [BrowserProfile]) -> [BrowserProfile] {
        let known = Set(ids)
        let additions = profiles.map(\.id).filter { !known.contains($0) }
        if !additions.isEmpty {
            ids.append(contentsOf: additions)
            save()
        }
        let ranks = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($0.element, $0.offset) })
        return profiles.sorted { ranks[$0.id, default: Int.max] < ranks[$1.id, default: Int.max] }
    }

    @discardableResult
    func move(profileID: String, beforeID: String?) -> Bool {
        guard let current = ids.firstIndex(of: profileID), profileID != beforeID,
              beforeID.map({ ids.contains($0) }) ?? true else { return false }
        ids.remove(at: current)
        if let beforeID, let target = ids.firstIndex(of: beforeID) {
            ids.insert(profileID, at: target)
        } else {
            ids.append(profileID)
        }
        save()
        return true
    }

    private func save() {
        defaults.set(ids, forKey: "profileOrder")
    }
}
