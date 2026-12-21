//
//  DamageCapture.swift
//  RentnKing — Equipment, Damages (2026-12-18)
//
//  Taking photos and videos of damage and parts: the camera, or several at once from the
//  photo library. A photo keeps enough detail to read a part label; a video is at most 30
//  seconds from the camera and is made smaller before it is kept. The time it was taken stays
//  with it.
//
//  A file taken here waits in a protected folder until the form is saved. Saving hands it to
//  the Sync Engine; cancelling deletes it.
//

import AVFoundation
import PhotosUI
import UIKit

struct DamageCapturedFile: Equatable {
    let id = UUID()
    let url: URL
    let isVideo: Bool
    let capturedAt: Date
    var thumbnailJPEG: Data?
    var width: Int?
    var height: Int?
    var durationSeconds: Double?
}

/// Makes the file Kabba gets from what the camera or the library gave.
enum DamageCapture {

    /// Part numbers and serial plates must stay readable.
    static let photoQuality: CGFloat = 0.85
    static let longestVideo: TimeInterval = 30
    private static let longestSide: CGFloat = 4032

    /// Nil until the server said something else.
    static var limits: DamageUploadLimits { DamageFeature.current.options?.upload ?? DamageUploadLimits(photoMaxBytes: 40 * 1024 * 1024, videoMaxBytes: 500 * 1024 * 1024) }

    enum Problem: LocalizedError {
        case unreadable, tooLarge, noSpace

        var errorDescription: String? {
            switch self {
            case .unreadable: return "This phone could not read one of the files. Take it again or choose another one."
            case .tooLarge: return "This video is too large for Kabba. Record or choose a shorter one."
            case .noSpace: return "This phone could not keep the file. Is it full?"
            }
        }
    }

    static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DamageCapture", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        return url
    }

    /// A photo from the camera.
    static func photo(_ image: UIImage, capturedAt: Date = Date()) throws -> DamageCapturedFile {
        guard let data = image.jpegData(compressionQuality: photoQuality) else { throw Problem.unreadable }
        return try photo(jpeg: data, pixels: CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale), capturedAt: capturedAt)
    }

    /// A photo file from the library, in any format the phone can show.
    static func photo(file: URL) throws -> DamageCapturedFile {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let image = DamagePicture.decoded(file, pixels: longestSide),
              let data = image.jpegData(compressionQuality: photoQuality) else { throw Problem.unreadable }
        return try photo(jpeg: data, pixels: image.size, capturedAt: takenAt(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]) ?? Date())
    }

    private static func photo(jpeg: Data, pixels: CGSize, capturedAt: Date) throws -> DamageCapturedFile {
        let url = try folder().appendingPathComponent(UUID().uuidString + ".jpg")
        do { try jpeg.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) } catch { throw Problem.noSpace }
        let small = DamagePicture.decoded(url, pixels: 640)?.jpegData(compressionQuality: 0.7)
        return DamageCapturedFile(url: url, isVideo: false, capturedAt: capturedAt, thumbnailJPEG: small, width: Int(pixels.width), height: Int(pixels.height))
    }

    /// When the photo was taken, from the photo itself. Its clock has no time zone unless it says so.
    static func takenAt(_ properties: [String: Any]?, now: Date = Date()) -> Date? {
        guard let exif = properties?[kCGImagePropertyExifDictionary as String] as? [String: Any],
              let text = exif[kCGImagePropertyExifDateTimeOriginal as String] as? String else { return nil }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        let offset = exif["OffsetTimeOriginal"] as? String
        format.dateFormat = offset == nil ? "yyyy:MM:dd HH:mm:ss" : "yyyy:MM:dd HH:mm:ssXXXXX"
        // A camera with a wrong clock must not send a date in the future.
        return format.date(from: text + (offset ?? "")).flatMap { $0 <= now.addingTimeInterval(60) ? $0 : nil }
    }

    /// A video from the camera or the library, made smaller and checked to its last picture
    /// (VideoPreparation). `file` is left as it is. `done` is on the main queue.
    static func video(file: URL, fromCamera: Bool, done: @escaping (Result<DamageCapturedFile, Error>) -> Void) {
        let finish: (Result<DamageCapturedFile, Error>) -> Void = { result in DispatchQueue.main.async { done(result) } }
        let target: URL
        do { target = try folder().appendingPathComponent(UUID().uuidString + ".mp4") } catch { return finish(.failure(Problem.noSpace)) }
        let taken = fromCamera ? Date() : (AVURLAsset(url: file).creationDate?.dateValue ?? Date())
        VideoPreparation.prepare(file, as: .mp4, to: target) { result in
            if case .failure(let problem) = result { return finish(.failure(problem)) }
            let size = (try? target.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            guard Int64(size) <= limits.videoMaxBytes else {
                try? FileManager.default.removeItem(at: target)
                return finish(.failure(Problem.tooLarge))
            }
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: target.path)
            let made = AVURLAsset(url: target), track = made.tracks(withMediaType: .video).first
            let shape = track.map { $0.naturalSize.applying($0.preferredTransform) }
            finish(.success(DamageCapturedFile(url: target, isVideo: true, capturedAt: min(taken, Date()),
                                               thumbnailJPEG: DamagePicture.frame(target)?.jpegData(compressionQuality: 0.7),
                                               width: shape.map { Int(abs($0.width)) }, height: shape.map { Int(abs($0.height)) },
                                               durationSeconds: made.duration.seconds.isFinite ? made.duration.seconds : nil)))
        }
    }

    /// Files of a form that never was saved, because the app was closed.
    static func deleteLeftovers(olderThan age: TimeInterval = 24 * 3600) {
        guard let folder = try? folder() else { return }
        for url in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? [] {
            let made = (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? Date()
            if Date().timeIntervalSince(made) > age { try? FileManager.default.removeItem(at: url) }
        }
    }

    static func delete(_ files: [DamageCapturedFile]) { files.forEach { try? FileManager.default.removeItem(at: $0.url) } }
}

// MARK: - The box on a form

/// "Required: photos and video": the buttons, what was taken, and the reason when something is missing.
final class DamageCaptureBox: UIView, UIImagePickerControllerDelegate, UINavigationControllerDelegate, PHPickerViewControllerDelegate {

    private(set) var files: [DamageCapturedFile] = [] { didSet { refresh() } }
    private weak var host: UIViewController?
    private let heading = UILabel.light(size: 14, weight: .bold)
    private let hint = UILabel.light(size: 12, color: LightTheme.secondaryText)
    private let grid = UIStackView.light(spacing: 8)
    private let waiting = UILabel.light("Preparing…", size: 12, weight: .medium, color: LightTheme.activeText)
    private var preparing = 0 { didSet { waiting.isHidden = preparing == 0 } }
    var onChange: (() -> Void)?

    var hasPhoto: Bool { files.contains { !$0.isVideo } }
    var hasVideo: Bool { files.contains(where: \.isVideo) }
    /// A video that is still being made smaller is not ready to be saved.
    var isPreparing: Bool { preparing > 0 }

    init(host: UIViewController) {
        self.host = host
        super.init(frame: .zero)
        backgroundColor = LightTheme.panel
        layer.cornerRadius = LightTheme.cornerRadius
        layer.borderWidth = 1
        layer.borderColor = LightTheme.panelBorder.cgColor
        heading.accessibilityTraits = .header
        waiting.isHidden = true
        let buttons = LightButtonRow([
            LightButton("Take photo", size: 12, identifier: "damage.capture.photo") { [weak self] in self?.camera(video: false) },
            LightButton("Record video", size: 12, identifier: "damage.capture.video") { [weak self] in self?.camera(video: true) },
            LightButton("From library", size: 12, identifier: "damage.capture.library") { [weak self] in self?.library() },
        ])
        let stack = UIStackView.light([heading, hint, buttons, waiting, grid], spacing: 8)
        stack.pin(to: self, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))
        refresh()
        DamageCapture.deleteLeftovers()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func say(_ title: String, _ words: String) {
        heading.text = title
        hint.text = words
    }

    /// What was saved leaves the form; what could not be saved stays on it.
    func keep(only rest: [DamageCapturedFile]) {
        DamageCapture.delete(files.filter { !rest.contains($0) })
        files = rest
    }

    /// The form is done with the files (saved, or given up).
    func clear() {
        DamageCapture.delete(files)
        files = []
    }

    // MARK: What was taken

    private func refresh() {
        grid.removeAllArranged()
        for start in stride(from: 0, to: files.count, by: 3) {
            let row = UIStackView.light(axis: .horizontal, spacing: 8, alignment: .top, distribution: .fillEqually)
            for index in start..<(start + 3) { row.addArrangedSubview(index < files.count ? tile(files[index], index + 1) : UIView()) }
            grid.addArrangedSubview(row)
        }
        grid.isHidden = files.isEmpty
        onChange?()
    }

    private func tile(_ file: DamageCapturedFile, _ number: Int) -> UIView {
        let what = file.isVideo ? "Video" : "Photo"
        let picture = UIImageView(image: file.thumbnailJPEG.flatMap(UIImage.init(data:)))
        picture.contentMode = .scaleAspectFill
        picture.clipsToBounds = true
        picture.layer.cornerRadius = LightTheme.cornerRadius
        picture.backgroundColor = LightTheme.thumbnail
        picture.heightAnchor.constraint(equalToConstant: 82).isActive = true
        picture.isAccessibilityElement = true
        picture.accessibilityLabel = "\(what) \(number)" + (file.durationSeconds.map { ", \(Int($0.rounded())) seconds" } ?? "")
        picture.accessibilityIdentifier = "damage.capture.file.\(number)"
        if file.isVideo {
            let sign = UIImageView(image: UIImage(systemName: "play.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 24)))
            sign.tintColor = .white
            sign.translatesAutoresizingMaskIntoConstraints = false
            picture.addSubview(sign)
            NSLayoutConstraint.activate([sign.centerXAnchor.constraint(equalTo: picture.centerXAnchor), sign.centerYAnchor.constraint(equalTo: picture.centerYAnchor)])
        }
        let remove = LightButton("Remove", size: 12) { [weak self] in
            DamageCapture.delete([file])
            self?.files.removeAll { $0 == file }
        }
        remove.accessibilityLabel = "Remove \(what.lowercased()) \(number)"
        return UIStackView.light([picture, remove], spacing: 4)
    }

    private func add(_ file: DamageCapturedFile) { files.append(file) }

    private func fail(_ error: Error) {
        guard let host else { return }
        LightAlert.show(on: host, message: (error as? LocalizedError)?.errorDescription ?? DamageCapture.Problem.unreadable.errorDescription!)
    }

    // MARK: Camera

    private func camera(video: Bool) {
        guard let host else { return }
        host.view.endEditing(true)
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            return LightAlert.show(on: host, message: "This device has no camera. Choose from the library instead.")
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted:
            LightAlert.show(on: host, title: "Kabba may not use the camera", message: "Allow it in Settings, then come back. What you entered stays here.", actions: [
                .init(title: "Cancel", style: .cancel),
                .init(title: "Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } },
            ])
        default:
            let picker = UIImagePickerController()
            picker.sourceType = .camera
            picker.mediaTypes = [video ? "public.movie" : "public.image"]
            if video {
                picker.videoMaximumDuration = DamageCapture.longestVideo
                picker.videoQuality = .typeHigh
            }
            picker.delegate = self
            host.present(picker, animated: true)
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { picker.dismiss(animated: true) }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        let image = info[.originalImage] as? UIImage, movie = info[.mediaURL] as? URL
        picker.dismiss(animated: true)
        if let movie {
            prepare(movie, fromCamera: true)
        } else if let image {
            do { add(try DamageCapture.photo(image)) } catch { fail(error) }
        }
    }

    private func prepare(_ movie: URL, fromCamera: Bool) {
        preparing += 1
        DamageCapture.video(file: movie, fromCamera: fromCamera) { [weak self] result in
            guard let self else {
                // The form is gone, and the recording with it.
                try? FileManager.default.removeItem(at: movie)
                if case .success(let file) = result { DamageCapture.delete([file]) }
                return
            }
            self.preparing -= 1
            switch result {
            case .success(let file):
                try? FileManager.default.removeItem(at: movie)
                self.add(file)
            case .failure(let problem as VideoPreparation.Problem) where problem.mayWorkAgain:
                self.offerAgain(movie, fromCamera: fromCamera, problem)
            case .failure(let error):
                try? FileManager.default.removeItem(at: movie)
                self.fail(error)
            }
        }
    }

    /// The recording is fine and still here; only its smaller copy failed.
    private func offerAgain(_ movie: URL, fromCamera: Bool, _ problem: VideoPreparation.Problem) {
        guard let host else { return }
        LightAlert.show(on: host, title: "The video is not ready", message: problem.errorDescription!, actions: [
            .init(title: "Delete recording", style: .destructive) { try? FileManager.default.removeItem(at: movie) },
            .init(title: "Try again") { [weak self] in self?.prepare(movie, fromCamera: fromCamera) },
        ])
    }

    // MARK: Library

    private func library() {
        guard let host else { return }
        host.view.endEditing(true)
        // Apple's own picker: it runs outside the app and shows it only what was chosen.
        var settings = PHPickerConfiguration()
        settings.selectionLimit = 10
        settings.filter = .any(of: [.images, .videos])
        settings.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: settings)
        picker.delegate = self
        picker.overrideUserInterfaceStyle = .light
        host.present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        for result in results {
            let isVideo = result.itemProvider.hasItemConformingToTypeIdentifier(UTType.movie.identifier)
            preparing += 1
            result.itemProvider.loadFileRepresentation(forTypeIdentifier: (isVideo ? UTType.movie : UTType.image).identifier) { [weak self] url, _ in
                // The file is only lent for the length of this call.
                let outcome = Result<(URL?, DamageCapturedFile?), Error> {
                    guard let url else { throw DamageCapture.Problem.unreadable }
                    guard isVideo else { return (nil, try DamageCapture.photo(file: url)) }
                    let copy = try DamageCapture.folder().appendingPathComponent(UUID().uuidString + "." + url.pathExtension)
                    try FileManager.default.copyItem(at: url, to: copy)
                    return (copy, nil)
                }
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.preparing -= 1
                    switch outcome {
                    case .success((let movie?, _)): self.prepare(movie, fromCamera: false)
                    case .success((_, let photo?)): self.add(photo)
                    case .success: break
                    case .failure(let error): self.fail(error)
                    }
                }
            }
        }
    }
}
