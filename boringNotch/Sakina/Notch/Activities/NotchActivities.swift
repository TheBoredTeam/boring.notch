import SakinaKit

@MainActor
enum NotchActivities {
    static func start() {
        let music = MusicActivity()
        let face = FaceActivity()
        let contents: [any NotchActivityContent] = [
            PowerActivity(), HUDActivity(), AdhanActivity(), music, SongTitleActivity(), face, DhikrActivity(),
        ]
        contents.forEach(NotchSlotController.shared.register)
        music.start()
        face.start()
    }
}
