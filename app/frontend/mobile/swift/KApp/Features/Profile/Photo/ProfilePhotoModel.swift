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
    struct Picture: Identifiable {
        let id = UUID()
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
    /// The picker is bringing a picture over (one that lives in iCloud may take a while). The person can give up on it.
    private(set) var picking = false
    private(set) var account: String?

    private let store: LocalAvatar
    private let read: @Sendable (URL) -> PictureResult
    private let loadPhoto: @Sendable (LocalAvatar, String) -> CGImage?
    private var epoch = 0
    private var choice = 0
    /// Moves when a save or a removal ends: a read that began before it may hold what was there before, so it is dropped. Not
    /// `choice`: choosing another picture must not throw away the read of the photo that is on the phone.
    private var written = 0

    init(
        store: LocalAvatar,
        read: @escaping @Sendable (URL) -> PictureResult = { PictureReader.read($0) },
        loadPhoto: @escaping @Sendable (LocalAvatar, String) -> CGImage? = { $0.photo(userId: $1) }
    ) {
        self.store = store
        self.read = read
        self.loadPhoto = loadPhoto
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
        picking = false
        loading = Task { await self.reload() }
    }

    /// Waits for the account's photo to be read after `useAccount`.
    func loaded() async { await loading?.value }

    private var loading: Task<Void, Never>?

    /// Reads the account's photo again, off the main thread.
    func reload() async {
        guard let id = account else { image = nil; return }
        let mine = epoch, version = written, store = store, load = loadPhoto
        let loaded = await Task.detached { load(store, id) }.value
        guard mine == epoch, version == written else { return }
        image = loaded
    }

    /// The person chose a picture: this is its turn, taken **before** it is brought over, since that can take long. If another is
    /// chosen meanwhile, or the sheet is closed, or the person gives up, the turn is old and what arrives for it is thrown away.
    func beginPick() -> Int {
        choice += 1
        problem = nil
        busy = true
        picking = true
        return choice
    }

    /// Gives up on a picture that is still being brought over.
    func cancelPick() {
        guard picking else { return }
        choice += 1
        picking = false
        busy = false
    }

    /// The sheet is gone, whichever way: a picture on its way is dropped, what was being adjusted is forgotten and so is any notice,
    /// so opening it again never shows what was there before. A save or a removal under way goes on and ends by itself.
    func closed() {
        cancelPick()
        if !busy { adjusting = nil }
        problem = nil
    }

    /// The picker could not hand the picture over at all.
    func pickFailed(turn: Int) {
        guard turn == choice else { return }
        busy = false
        picking = false
        problem = .picture(.unreadable)
    }

    /// A picture came back from the picker, as a file, for `turn`: it is read (reduced, upright), then Ajustar opens on it or the
    /// person is told why it cannot be used. The file is the picker's copy, and is deleted here either way, a late one included.
    func pick(_ url: URL, turn: Int? = nil) async {
        defer { try? FileManager.default.removeItem(at: url) }
        guard let id = account else { return }
        let mine: Int
        if let turn {
            guard turn == choice else { return }
            mine = turn
        } else {
            mine = beginPick()
        }
        let mineEpoch = epoch, read = read
        let result = await Task.detached { read(url) }.value
        guard mine == choice, mineEpoch == epoch else { return }
        busy = false
        picking = false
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

    /// Ajustar's Guardar: crops as framed and keeps both files, off the main thread. Ajustar stays open, with its picture, until the
    /// files are written: if they could not be, the person retries or cancels from where they were.
    func save(_ crop: AvatarCrop) async {
        guard let picture = adjusting, picture.account == account, !busy else { return }
        choice += 1
        let mine = choice, mineEpoch = epoch, store = store
        problem = nil
        busy = true
        let saved: CGImage? = await Task.detached {
            guard let photo = LocalAvatar.crop(picture.image, square: crop.sourceSquare()),
                  store.save(userId: picture.account, photo: photo, original: picture.image) else { return nil }
            return photo
        }.value
        // Another account is on screen now: what was written is in its own files and nothing here is touched.
        guard mineEpoch == epoch else { return }
        written += 1
        // What is on disk for the account on screen always shows; `choice` only decides what the person is doing now.
        if let saved { image = saved }
        if mine == choice {
            busy = false
            if saved != nil { adjusting = nil } else { problem = .couldNotSave }
        }
        if saved == nil { await reload() }
    }

    /// Quitar foto: both files. When they could not be deleted the person is told, and what is on disk is read again.
    func remove() async {
        guard let id = account else { return }
        choice += 1
        let mine = choice, mineEpoch = epoch, store = store
        problem = nil
        busy = true
        let gone = await Task.detached { store.remove(userId: id) }.value
        guard mineEpoch == epoch else { return }
        written += 1
        if gone { image = nil }
        if mine == choice {
            busy = false
            if !gone { problem = .couldNotRemove }
        }
        if !gone { await reload() }
    }

    func dismissProblem() { problem = nil }
}
