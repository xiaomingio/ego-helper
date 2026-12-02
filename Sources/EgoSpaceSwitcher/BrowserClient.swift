// 文件说明: 通过 Ego Lite 自带的 Node SDK 读取 Profile、创建 Space 及按 ID 批量关闭。
// 仅调用原生接口，不读取或修改浏览器的用户数据文件。
import AppKit

struct NativeProfile: Decodable {
    let id: String
    let name: String
}
struct NativeSpace: Decodable {
    let id: Int
    let name: String
    let profileId: String
    let profileName: String?
    let ownership: String?
    let recentTabTitles: [String]?
}
struct NativeSnapshot: Decodable {
    let profiles: [NativeProfile]
    let spaces: [NativeSpace]

    var snapshot: BrowserSnapshot {
        BrowserSnapshot(profiles: profiles.map { profile in
            BrowserProfile(id: profile.id, name: profile.name, spaces:
                spaces.filter { $0.profileId == profile.id }.map {
                    BrowserSpace(id: String($0.id),
                        name: $0.name.isEmpty ? "Space" : $0.name,
                        ownership: SpaceOwnership(rawOwnership: $0.ownership),
                        recentTabTitles: $0.recentTabTitles ?? [])
                })
        }, activeSpaceID: nil)
    }
}

enum BrowserError: LocalizedError {
    case unavailable(String)
    var errorDescription: String? {
        switch self { case .unavailable(let message): return L10n.text(LocalizedText(message)) }
    }
}

actor BrowserClient {
    private let executable: URL?
    private static let resultPrefix = "__EGO_SPACE_SWITCHER_RESULT__"

    @MainActor
    static var isBrowserRunning: Bool {
        runningBrowser != nil
    }

    @MainActor
    private static var runningBrowser: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.citrolabs.ego.lite")
            .first { !$0.isTerminated }
    }

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let paths = [
            home.appendingPathComponent(".local/bin/ego-browser").path,
            "/Applications/ego lite.app/Contents/Frameworks/ego Framework.framework/Versions/Current/Helpers/ego-browser"
        ]
        executable = paths.first(where: { FileManager.default.isExecutableFile(atPath: $0) })
            .map { URL(fileURLWithPath: $0) }
    }

    func read() async throws -> BrowserSnapshot {
        guard let executable else {
            throw BrowserError.unavailable("未找到 Ego Lite 命令行工具。请先打开 Ego Lite 并安装 ego-browser。")
        }
        let script = """
        const [p,s]=await Promise.all([ego.listProfiles(),ego.listTaskSpaces()]);
        return {profiles:p.profiles,spaces:s.taskSpaces};
        """
        let data = try await Self.run(executable: executable, script: script)
        do {
            var snapshot = try JSONDecoder().decode(NativeSnapshot.self, from: data).snapshot
            let avatars = ProfileAvatars().urls()
            for index in snapshot.profiles.indices {
                snapshot.profiles[index].avatarURL = avatars[snapshot.profiles[index].id]
            }
            return snapshot
        } catch {
            throw BrowserError.unavailable("无法读取 Space 列表，请更新 Ego Lite 后重试。")
        }
    }

    func create(profileID: String) async throws -> String {
        guard let executable else {
            throw BrowserError.unavailable("未找到 ego-browser，请先打开 Ego Lite。")
        }
        let encoded = try JSONEncoder().encode(profileID).base64EncodedString()
        let script = """
        const profileId=JSON.parse(Buffer.from("\(encoded)","base64").toString("utf8"));
        const names=new Set((await ego.listTaskSpaces()).taskSpaces.map(s=>s.name));
        let n=1; while(names.has("Space "+n)) n++;
        const task=await taskSpace("Space "+n,{profileId});
        await task.finish({keep:"all"});
        return {id:String(task.spaceId)};
        """
        do {
            let data = try await Self.run(executable: executable, script: script)
            struct Created: Decodable { let id: String }
            return try JSONDecoder().decode(Created.self, from: data).id
        } catch {
            throw BrowserError.unavailable("新建结果未确认，请刷新列表检查后再重试。")
        }
    }

    func close(spaceIDs: [String]) async throws -> Set<String> {
        let ids = spaceIDs.compactMap(Int.init)
        guard let executable, !ids.isEmpty, ids.count == spaceIDs.count else {
            throw BrowserError.unavailable("无法关闭所选 Space，请刷新后重试。")
        }
        let arguments = ids.map { String($0) }.joined(separator: ",")
        let script = """
        const result=await ego.deleteSpaces({ids:[\(arguments)]});
        return result;
        """
        let data = try await Self.run(executable: executable, script: script)
        struct Closed: Decodable { let deletedSpaceIds: [Int] }
        guard let result = try? JSONDecoder().decode(Closed.self, from: data) else {
            throw BrowserError.unavailable("关闭结果未确认，请刷新列表检查后再重试。")
        }
        return Set(result.deletedSpaceIds.map { String($0) }).intersection(spaceIDs)
    }

    static func decodeOutput(_ output: Data) throws -> Data {
        // 通知和诊断可能写入任一输出流；只解析命令明确标记的单行结果。
        let lines = String(decoding: output, as: UTF8.self).split(whereSeparator: \.isNewline)
        guard let result = lines.last(where: { $0.hasPrefix(resultPrefix) }) else {
            throw BrowserError.unavailable("Ego Lite 连接失败。请打开浏览器后重试。")
        }
        return Data(result.dropFirst(resultPrefix.count).utf8)
    }

    private static func run(executable: URL, script: String) async throws -> Data {
        guard let browser = await MainActor.run(body: { runningBrowser }) else {
            throw BrowserError.unavailable("Ego Browser 未运行。")
        }
        return try await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = executable
            let command = """
            const runCommand = async () => {
            \(script)
            };
            const result = await runCommand();
            console.log("\(resultPrefix)" + JSON.stringify(result));
            """
            process.arguments = ["nodejs", "-e", command]
            let output = Pipe()
            // Ego 的嵌入式 Node 将 console 输出转发到 stderr；统一收集且不透传到界面。
            process.standardOutput = output
            process.standardError = output
            // CLI 可能自动启动浏览器；只允许连接现有进程，退出时取消在途请求。
            let browserExit = DispatchSource.makeProcessSource(
                identifier: browser.processIdentifier, eventMask: .exit, queue: .global(qos: .utility))
            browserExit.setEventHandler { if process.isRunning { process.terminate() } }
            browserExit.resume()
            defer { browserExit.cancel() }
            guard !browser.isTerminated else {
                throw BrowserError.unavailable("Ego Browser 未运行。")
            }
            try process.run()
            if browser.isTerminated, process.isRunning { process.terminate() }
            let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 8, execute: watchdog)
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            watchdog.cancel()
            guard process.terminationStatus == 0 else {
                throw BrowserError.unavailable("Ego Lite 连接失败。请打开浏览器后重试。")
            }
            return try decodeOutput(data)
        }.value
    }
}
