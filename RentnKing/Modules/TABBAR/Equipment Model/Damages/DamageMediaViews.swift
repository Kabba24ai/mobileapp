//
//  DamageMediaViews.swift
//  RentnKing — Equipment, Damages (2026-12-18)
//
//  Photos and videos of a machine: the small picture, all of them on one page, and one of
//  them large (a photo can be zoomed, a video played).
//

import AVKit
import UIKit

/// A photo or video that Kabba has, or that is still on this phone.
enum DamageShot {
    case kabba(DamageMedia, context: String)
    case phone(DamageSyncItem, context: String)

    var isVideo: Bool {
        switch self {
        case .kabba(let media, _): return media.isVideo
        case .phone(let item, _): return item.kind == .video
        }
    }

    var key: String {
        switch self {
        case .kabba(let media, _): return media.id
        case .phone(let item, _): return "phone-\(item.id)"
        }
    }

    var title: String {
        switch self {
        case .kabba(let media, _): return media.purpose?.label ?? (media.source == "return" ? "Return photo" : (media.isVideo ? "Video" : "Photo"))
        case .phone(let item, _): return item.kind == .video ? "Video" : "Photo"
        }
    }

    var caption: String? {
        switch self {
        case .kabba(let media, _): return media.caption
        case .phone(let item, _): return item.caption
        }
    }

    var context: String {
        switch self { case .kabba(_, let context), .phone(_, let context): return context }
    }

    /// Who and when; for a file on this phone, how far it is.
    var facts: String {
        switch self {
        case .kabba(let media, _):
            return [media.capturedByName ?? media.byName, DamageDates.moment(media.takenAt)].compactMap { $0 }.joined(separator: " · ")
        case .phone(let item, _):
            return "\(DamageWords.state(item.status)) · \(DamageDates.moment(item.capturedAt))"
        }
    }

    var spoken: String {
        ([isVideo ? "Video" : "Photo", title == "Video" || title == "Photo" ? nil : title, caption, context, facts] as [String?])
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// The small picture. A video without one shows a play sign.
final class DamageThumbnailView: UIView {

    private let image = UIImageView()
    private let sign = UIImageView()
    private var shown = ""
    private var job: DamageFileLoader.Job?

    init(height: CGFloat = 82) {
        super.init(frame: .zero)
        backgroundColor = LightTheme.thumbnail
        layer.cornerRadius = LightTheme.cornerRadius
        clipsToBounds = true
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.pin(to: self)
        sign.tintColor = LightTheme.secondaryText
        sign.contentMode = .center
        sign.translatesAutoresizingMaskIntoConstraints = false
        addSubview(sign)
        NSLayoutConstraint.activate([heightAnchor.constraint(equalToConstant: height),
                                     sign.centerXAnchor.constraint(equalTo: centerXAnchor), sign.centerYAnchor.constraint(equalTo: centerYAnchor)])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    deinit { job?.cancel() }

    func show(_ shot: DamageShot) {
        shown = shot.key
        image.image = nil
        job?.cancel()
        mark(shot.isVideo ? "play.circle.fill" : "photo")
        switch shot {
        case .kabba(let media, _):
            // A video without a small picture is not downloaded just to show one.
            guard !media.isVideo || media.thumbnailUrl != nil else { return }
            job = DamageFileLoader.shared.load(media, thumbnail: true) { [weak self] result in
                guard case .success(let url) = result else { return }
                self?.show(url, shot)
            }
        case .phone(let item, _):
            guard let url = item.thumbnailURL ?? (item.kind == .photo ? item.fileURL : nil) else { return }
            show(url, shot)
        }
    }

    private func show(_ url: URL, _ shot: DamageShot) {
        DamagePicture.small(url, key: shot.key) { [weak self] picture in
            guard let self, self.shown == shot.key, let picture else { return }
            self.image.image = picture
            self.sign.isHidden = !shot.isVideo
            self.sign.tintColor = .white
        }
    }

    private func mark(_ name: String) {
        sign.isHidden = false
        sign.tintColor = LightTheme.secondaryText
        sign.image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 26, weight: .regular))
    }
}

/// Two small pictures in a row (more on an iPad), each with what it shows.
final class DamageGalleryGrid: UIStackView {

    convenience init(_ shots: [DamageShot], onOpen: @escaping (Int) -> Void) {
        self.init(frame: .zero)
        axis = .vertical
        spacing = 9
        let columns = UIDevice.current.userInterfaceIdiom == .pad ? 4 : 2
        for start in stride(from: 0, to: shots.count, by: columns) {
            let row = UIStackView.light(axis: .horizontal, spacing: 9, alignment: .top, distribution: .fillEqually)
            for index in start..<(start + columns) {
                row.addArrangedSubview(index < shots.count ? DamageGalleryTile(shots[index]) { onOpen(index) } : UIView())
            }
            addArrangedSubview(row)
        }
    }
}

private final class DamageGalleryTile: UIControl {

    private let action: () -> Void

    init(_ shot: DamageShot, action: @escaping () -> Void) {
        self.action = action
        super.init(frame: .zero)
        let picture = DamageThumbnailView()
        picture.show(shot)
        let words = UIStackView.light([UILabel.light(shot.title, size: 12, weight: .bold)], spacing: 2)
        if let caption = shot.caption, !caption.isEmpty { words.addArrangedSubview(UILabel.light(caption, size: 12)) }
        words.addArrangedSubview(UILabel.light(shot.context, size: 11, color: LightTheme.secondaryText))
        words.addArrangedSubview(UILabel.light(shot.facts, size: 11, color: LightTheme.secondaryText))
        let all = UIStackView.light([picture, words], spacing: 6)
        all.isUserInteractionEnabled = false
        all.pin(to: self)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = shot.spoken
        accessibilityIdentifier = "damage.media.\(shot.key)"
        addTarget(self, action: #selector(pressed), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }
    @objc private func pressed() { action() }
}

/// View media: of one damage, or everything of the machine.
final class DamageGalleryViewController: LightPageViewController {

    private let subtitle: String
    private let shots: [DamageShot]
    private let onAdd: (() -> Void)?

    init(subtitle: String, shots: [DamageShot], onAdd: (() -> Void)?) {
        self.subtitle = subtitle
        self.shots = shots
        self.onAdd = onAdd
        super.init(title: "Media")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let name = UILabel.light(subtitle, size: 15, weight: .bold)
        name.accessibilityTraits = .header
        stack.addArrangedSubview(name)
        stack.addArrangedSubview(UILabel.light(DamageWords.mediaSummary(photos: shots.filter { !$0.isVideo }.count, videos: shots.filter(\.isVideo).count), size: 12, color: LightTheme.secondaryText))
        if let onAdd {
            stack.addArrangedSubview(LightButton("Add media", style: .primary, identifier: "damage.gallery.add") { [weak self] in
                self?.leaveThen(onAdd)
            })
        }
        if shots.isEmpty {
            stack.addArrangedSubview(UILabel.light("No media attached yet.", size: 14, color: LightTheme.secondaryText))
        } else {
            stack.addArrangedSubview(DamageGalleryGrid(shots) { [weak self] index in
                guard let self else { return }
                self.navigationController?.pushViewController(DamageViewerViewController(self.shots, at: index), animated: true)
            })
        }
    }

    private func leaveThen(_ action: () -> Void) {
        navigationController?.popViewController(animated: false)
        action()
    }
}

// MARK: - One of them, large

final class DamageViewerViewController: LightPageViewController, UIPageViewControllerDataSource, UIPageViewControllerDelegate {

    private let shots: [DamageShot]
    private var index: Int
    private let pages = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
    private let words = UIStackView.light(spacing: 2)

    init(_ shots: [DamageShot], at index: Int) {
        self.shots = shots
        self.index = index
        super.init(title: "Media")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        scroll.isHidden = true
        pages.dataSource = self
        pages.delegate = self
        pages.setViewControllers([page(index)], direction: .forward, animated: false)
        addChild(pages)
        let box = UIView()
        box.backgroundColor = LightTheme.card
        words.pin(to: box, insets: UIEdgeInsets(top: 12, left: LightTheme.margin, bottom: 12, right: LightTheme.margin))
        for part in [pages.view!, box] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        let floor = UIView()      // white under the words, down to the edge of the screen
        floor.backgroundColor = LightTheme.card
        floor.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(floor)
        NSLayoutConstraint.activate([
            pages.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            pages.view.leadingAnchor.constraint(equalTo: view.leadingAnchor), pages.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pages.view.bottomAnchor.constraint(equalTo: box.topAnchor),
            box.leadingAnchor.constraint(equalTo: view.leadingAnchor), box.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            box.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            floor.topAnchor.constraint(equalTo: box.bottomAnchor), floor.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            floor.leadingAnchor.constraint(equalTo: view.leadingAnchor), floor.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        pages.didMove(toParent: self)
        describe()
    }

    private func page(_ index: Int) -> UIViewController {
        let page = DamageShotViewController(shots[index])
        page.index = index
        return page
    }

    private func describe() {
        let shot = shots[index]
        navigationItem.title = "\(shot.isVideo ? "Video" : "Photo") \(index + 1) of \(shots.count)"
        words.removeAllArranged()
        words.addArrangedSubview(UILabel.light(shot.title, size: 15, weight: .bold))
        if let caption = shot.caption, !caption.isEmpty { words.addArrangedSubview(UILabel.light(caption, size: 14)) }
        for line in [shot.context, shot.facts] where !line.isEmpty { words.addArrangedSubview(UILabel.light(line, size: 12, color: LightTheme.secondaryText)) }
    }

    func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
        guard let at = (viewController as? DamageShotViewController)?.index, at > 0 else { return nil }
        return page(at - 1)
    }

    func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
        guard let at = (viewController as? DamageShotViewController)?.index, at + 1 < shots.count else { return nil }
        return page(at + 1)
    }

    func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
        guard completed, let at = (pageViewController.viewControllers?.first as? DamageShotViewController)?.index else { return }
        index = at
        describe()
    }
}

private final class DamageShotViewController: UIViewController, UIScrollViewDelegate {

    var index = 0
    private let shot: DamageShot
    private let zoom = UIScrollView()
    private let picture = UIImageView()
    private let message = LightEmptyView()
    private let progress = UIProgressView(progressViewStyle: .default)
    private var job: DamageFileLoader.Job?
    private var player: AVPlayerViewController?

    init(_ shot: DamageShot) {
        self.shot = shot
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    deinit { job?.cancel() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = LightTheme.thumbnail
        zoom.delegate = self
        zoom.maximumZoomScale = 6
        zoom.showsVerticalScrollIndicator = false
        zoom.showsHorizontalScrollIndicator = false
        zoom.contentInsetAdjustmentBehavior = .never
        zoom.pin(to: view)
        picture.contentMode = .scaleAspectFit
        picture.isAccessibilityElement = true
        picture.accessibilityLabel = shot.spoken
        picture.accessibilityTraits = .image
        picture.accessibilityIdentifier = "damage.viewer.photo"
        picture.isUserInteractionEnabled = true
        zoom.addSubview(picture)
        let twice = UITapGestureRecognizer(target: self, action: #selector(tappedTwice))
        twice.numberOfTapsRequired = 2
        picture.addGestureRecognizer(twice)

        progress.progressTintColor = LightTheme.teal
        progress.trackTintColor = LightTheme.divider
        progress.accessibilityLabel = "Loading"
        for part in [message, progress] as [UIView] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        NSLayoutConstraint.activate([
            message.centerYAnchor.constraint(equalTo: view.centerYAnchor), message.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            message.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            progress.centerYAnchor.constraint(equalTo: view.centerYAnchor), progress.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            progress.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.6),
        ])
        load()
    }

    private func load() {
        message.show(nil)
        switch shot {
        case .phone(let item, _):
            progress.isHidden = true
            guard let url = item.fileURL else { return message.show("This file is no longer on this phone.") }
            open(url)
        case .kabba(let media, _):
            progress.isHidden = false
            progress.progress = 0.05
            job = DamageFileLoader.shared.load(media, progress: { [weak self] done in self?.progress.progress = Float(max(0.05, done)) }) { [weak self] result in
                guard let self else { return }
                self.progress.isHidden = true
                switch result {
                case .success(let url): self.open(url)
                case .failure(let error): self.message.show(error.statusCode == 404 ? "This file is not in Kabba any more." : DamageWords.failure(error)) { [weak self] in self?.load() }
                }
            }
        }
    }

    private func open(_ url: URL) {
        if shot.isVideo { return play(url) }
        DispatchQueue.global(qos: .userInitiated).async {
            // Large enough to read a label when zoomed in, small enough for an older phone.
            let image = DamagePicture.decoded(url, pixels: 4096)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard let image else { return self.message.show("This phone cannot show this photo.") }
                self.picture.image = image
                self.fit()
            }
        }
    }

    private func play(_ url: URL) {
        let player = AVPlayerViewController()
        player.player = AVPlayer(url: url)
        player.view.backgroundColor = LightTheme.thumbnail
        addChild(player)
        player.view.pin(to: view)
        player.view.accessibilityIdentifier = "damage.viewer.video"
        player.didMove(toParent: self)
        self.player = player
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        player?.player?.pause()
    }

    private var fitted = CGSize.zero

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if fitted != zoom.bounds.size { fit() }
    }

    private func fit() {
        guard picture.image != nil, zoom.bounds.width > 0 else { return }
        fitted = zoom.bounds.size
        zoom.zoomScale = 1
        picture.frame = zoom.bounds
        zoom.contentSize = zoom.bounds.size
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture.image == nil ? nil : picture }

    @objc private func tappedTwice(_ tap: UITapGestureRecognizer) {
        guard zoom.zoomScale < 1.5 else { return zoom.setZoomScale(1, animated: true) }
        let at = tap.location(in: picture), size = CGSize(width: zoom.bounds.width / 3, height: zoom.bounds.height / 3)
        zoom.zoom(to: CGRect(x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height), animated: true)
    }
}
