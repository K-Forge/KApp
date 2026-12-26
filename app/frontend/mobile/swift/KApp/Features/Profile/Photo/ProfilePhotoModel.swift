import CoreGraphics
import Foundation
import Observation

/// The signed-in account's profile photo (#459): what is shown, the picture being adjusted, and what went wrong.
///
/// Reading, cropping, encoding and writing all happen off the main thread, and four things are never allowed:
/// - the photo of another account is shown (`useAccount` forgets the image at once, before anything is read);
/// - an old answer overwrites a newer choice (every choice takes a number; an answer with an old one is dropped);
/// - a picture chosen for one account is saved for another (an account change drops what was being adjusted);
/// - the picture or where it came from is written anywhere but the account's own two files.
@Observable
@MainActor
final class ProfilePhotoModel {
    /// The whole picture being adjusted, and the account that chose it.
    struct Picture {
        let image: CGImage
        let account: String
    }

    enum Problem: Equatable {
        case picture(PictureProblem)
        case couldNotSave
        /// The photo is a personal one: when it could not be deleted the person is told, never left believing it is gone.
        case couldNotRemove
    }

    /// The photo of the account on screen: nil when it has none (or while it is being read).
    private(set) var image: CGImage?
    private(set) var adjusting: Picture?
    private(set) var problem: Problem?
    /// A picture is being read, saved or deleted.
    private(set) var busy = false
    private(set) var account: String?

    private let store: LocalAvatar
    private let read: @Sendable (URL) -> PictureResult
    private var epoch = 0
    private var choice = 0

    init(store: LocalAvatar, read: @escaping @Sendable (URL) -> PictureResult = { PictureReader.read($0) }) {
        self.store = store
        self.read = read
    }

    var hasPhoto: Bool { image != nil }

    /// Whose photo this is. A different account starts from nothing: the old image and anything half done are forgotten before the
    /// new account's photo is read.
    func useAccount(_ id: String?) {
        guard id != account else { return }
        account = id
        epoch += 1
        choice += 1
        image = nil
        adjusting = nil
        problem = nil
        busy = false
        loading = Task { await self.reload() }
    }

    /// Waits for the account's photo to be read after `useAccount`.
    func loaded() async { await loading?.value }

    private var loading: Task<Void, Never>?

    /// Reads the account's photo again, off the main thread.
    func reload() async {
        guard let id = account else { image = nil; return }
        let mine = epoch, store = store
        let loaded = await Task.detached { store.photo(userId: id) }.value
        guard mine == epoch else { return }
        image = loaded
    }

    /// A picture came back from the picker, as a file: it is read (reduced, upright), then Ajustar opens on it or the person is told
    /// why it cannot be used. The file is the picker's copy, and is deleted here either way.
    func pick(_ url: URL) async {
        defer { try? FileManager.default.removeItem(at: url) }
        guard let id = account else { return }
        choice += 1
        let mine = choice, mineEpoch = epoch, read = read
        problem = nil
        busy = true
        let result = await Task.detached { read(url) }.value
        guard mine == choice, mineEpoch == epoch else { return }
        busy = false
        switch result {
        case .picture(let picture): adjusting = Picture(image: picture, account: id)
        case .problem(let why): problem = .picture(why)
        }
    }

    /// Ajustar again, from the whole picture the current photo was cropped from.
    func adjustAgain() async {
        guard let id = account else { return }
        choice += 1
        let mine = choice, mineEpoch = epoch, store = store
        problem = nil
        busy = true
        let original = await Task.detached { store.original(userId: id) }.value
        guard mine == choice, mineEpoch == epoch else { return }
        busy = false
        if let original { adjusting = Picture(image: original, account: id) } else { problem = .picture(.unreadable) }
    }

    func cancelAdjust() {
        choice += 1
        adjusting = nil
        busy = false
    }

    /// Ajustar's Guardar: crops as framed and keeps both files, off the main thread.
    func save(_ crop: AvatarCrop) async {
        guard let picture = adjusting, picture.account == account else { return }
        choice += 1
        let mine = choice, mineEpoch = epoch, store = store
        adjusting = nil
        busy = true
        let saved: CGImage? = await Task.detached {
            guard let photo = LocalAvatar.crop(picture.image, square: crop.sourceSquare()),
                  store.save(userId: picture.account, photo: photo, original: picture.image) else { return nil }
            return photo
        }.value
        // The account may have changed while it was written: it is in its own files, but it is not what is on screen now.
        guard mine == choice, mineEpoch == epoch else { return }
        busy = false
        if let saved { image = saved } else { problem = .couldNotSave }
    }

    /// Quitar foto: both files. When they could not be deleted the person is told, and what is on disk is read again.
    func remove() async {
        guard let id = account else { return }
        choice += 1
        let mine = choice, mineEpoch = epoch, store = store
        problem = nil
        busy = true
        let gone = await Task.detached { store.remove(userId: id) }.value
        guard mine == choice, mineEpoch == epoch else { return }
        busy = false
        if gone { image = nil } else {
            problem = .couldNotRemove
            await reload()
        }
    }

    func dismissProblem() { problem = nil }
}
