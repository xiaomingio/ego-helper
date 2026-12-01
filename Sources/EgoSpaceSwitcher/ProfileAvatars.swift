// 文件说明: 只读 Ego Lite 的 Profile 头像配置，复用本机头像图片。
// 内置头像文件名对应 Chromium profile_avatar_icon_util.cc 的资源表。
import Foundation

struct ProfileAvatars {
    private struct State: Decodable {
        let profile: Profiles
        struct Profiles: Decodable {
            let info_cache: [String: Entry]
        }
        struct Entry: Decodable {
            let avatar_icon: String?
            let use_gaia_picture: Bool?
        }
    }

    private let root = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Citro Labs/ego lite")

    func urls() -> [String: URL] {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("Local State")),
              let state = try? JSONDecoder().decode(State.self, from: data) else { return [:] }
        var result: [String: URL] = [:]
        for (id, entry) in state.profile.info_cache {
            guard id == "Default" || (id.hasPrefix("Profile ") && !id.contains("/")) else { continue }
            let directory = root.appendingPathComponent(id, isDirectory: true)
            var candidates: [URL] = []
            if entry.use_gaia_picture == true {
                candidates = [".ego_localized_profile_display_avatar.png", "Google Profile Picture.png", "Edge Profile Picture.png"]
                    .map { directory.appendingPathComponent($0) }
            }
            if let resource = entry.avatar_icon?.components(separatedBy: "IDR_PROFILE_AVATAR_").last,
               let index = Int(resource), let filename = Self.filenames[index] {
                candidates.append(root.appendingPathComponent("Avatars").appendingPathComponent(filename))
            }
            result[id] = candidates.first { FileManager.default.isReadableFile(atPath: $0.path) }
        }
        return result
    }

    private static let filenames: [Int: String] = [
        0: "avatar_generic.png",
        1: "avatar_generic_aqua.png",
        2: "avatar_generic_blue.png",
        3: "avatar_generic_green.png",
        4: "avatar_generic_orange.png",
        5: "avatar_generic_purple.png",
        6: "avatar_generic_red.png",
        7: "avatar_generic_yellow.png",
        8: "avatar_secret_agent.png",
        9: "avatar_superhero.png",
        10: "avatar_volley_ball.png",
        11: "avatar_businessman.png",
        12: "avatar_ninja.png",
        13: "avatar_alien.png",
        14: "avatar_awesome.png",
        15: "avatar_flower.png",
        16: "avatar_pizza.png",
        17: "avatar_soccer.png",
        18: "avatar_burger.png",
        19: "avatar_cat.png",
        20: "avatar_cupcake.png",
        21: "avatar_dog.png",
        22: "avatar_horse.png",
        23: "avatar_margarita.png",
        24: "avatar_note.png",
        25: "avatar_sun_cloud.png",
        27: "avatar_origami_cat.png",
        28: "avatar_origami_corgi.png",
        29: "avatar_origami_dragon.png",
        30: "avatar_origami_elephant.png",
        31: "avatar_origami_fox.png",
        32: "avatar_origami_monkey.png",
        33: "avatar_origami_panda.png",
        34: "avatar_origami_penguin.png",
        35: "avatar_origami_pinkbutterfly.png",
        36: "avatar_origami_rabbit.png",
        37: "avatar_origami_unicorn.png",
        38: "avatar_illustration_basketball.png",
        39: "avatar_illustration_bike.png",
        40: "avatar_illustration_bird.png",
        41: "avatar_illustration_cheese.png",
        42: "avatar_illustration_football.png",
        43: "avatar_illustration_ramen.png",
        44: "avatar_illustration_sunglasses.png",
        45: "avatar_illustration_sushi.png",
        46: "avatar_illustration_tamagotchi.png",
        47: "avatar_illustration_vinyl.png",
        48: "avatar_abstract_avocado.png",
        49: "avatar_abstract_cappuccino.png",
        50: "avatar_abstract_icecream.png",
        51: "avatar_abstract_icewater.png",
        52: "avatar_abstract_melon.png",
        53: "avatar_abstract_onigiri.png",
        54: "avatar_abstract_pizza.png",
        55: "avatar_abstract_sandwich.png",
    ]
}
