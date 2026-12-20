//
//  DamageFiles.swift
//  RentnKing — Equipment, Damages (2026-12-18)
//
//  Damage photos and videos are private: Kabba gives them only to somebody who is signed in.
//  This asks for them with the session, shows small pictures quickly, and keeps what was
//  opened (files, and the last story of a machine) protected on this phone.
//
//  What is kept belongs to one person at one company. Somebody else signing in removes it.
//

import AVFoundation
import ImageIO
import UIKit

/// Files and answers kept on this phone, for the person who is signed in.
enum DamageCache {

    /// Seams for tests.
    static var root: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("EquipmentDamage", isDirectory: true)
    static let maximumBytes: Int64 = 400 * 1024 * 1024

    private static func ownName() -> String? {
        let who = DamageFeature.identity()
        guard let key = DamageAvailabilityMemory.key(tenant: who.tenant, userId: who.userId) else { return nil }
        return String(key.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "_" })
    }

    /// nil while nobody is signed in: nothing is kept then.
    static func directory() -> URL? {
        guard let name = ownName() else { return nil }
        let files = FileManager.default, own = root.appendingPathComponent(name, isDirectory: true)
        if !files.fileExists(atPath: own.path) {
            // Another person or company: what the previous one saw goes away.
            for other in (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] { try? files.removeItem(at: other) }
            try? files.createDirectory(at: own, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        }
        return own
    }

    static func url(_ name: String) -> URL? {
        directory()?.appendingPathComponent(String(name.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || ".-".unicodeScalars.contains($0) ? Character($0) : "_" }))
    }

    static func read(_ name: String) -> Data? { url(name).flatMap { try? Data(contentsOf: $0) } }

    static func write(_ data: Data, _ name: String) {
        guard let url = url(name) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    /// The oldest files go first when there is too much.
    static func trim() {
        guard let directory = directory() else { return }
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        var files = ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))) ?? []).compactMap { url -> (URL, Date, Int64)? in
            guard let facts = try? url.resourceValues(forKeys: keys) else { return nil }
            return (url, facts.contentModificationDate ?? .distantPast, Int64(facts.fileSize ?? 0))
        }.sorted { $0.1 < $1.1 }
        var total = files.reduce(Int64(0)) { $0 + $1.2 }
        while total > maximumBytes, let oldest = files.first {
            try? FileManager.default.removeItem(at: oldest.0)
            total -= oldest.2
            files.removeFirst()
        }
    }
}

/// Gets one file from Kabba.
final class DamageFileLoader: NSObject, URLSessionDownloadDelegate {

    static let shared = DamageFileLoader()

    final class Job {
        fileprivate var task: URLSessionDownloadTask?
        fileprivate(set) var isCancelled = false
        func cancel() { isCancelled = true; task?.cancel() }
    }

    private struct Waiting {
        let name: String
        /// The original is compared with what Kabba says about it. A small picture is not described.
        let original: DamageMedia?
        let progress: ((Double) -> Void)?
        let done: (Result<URL, APIError>) -> Void
    }

    /// Seam for tests.
    var clientProvider: () -> KabbaAPIClient? = { KabbaSync.client }
    private var waiting: [Int: Waiting] = [:]
    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
    }()

    static func name(_ media: DamageMedia, thumbnail: Bool) -> String {
        if thumbnail { return "thumb-\(media.id).jpg" }
        let end = media.mimeType?.split(separator: "/").last.map(String.init) ?? (media.isVideo ? "mp4" : "jpg")
        return "file-\(media.id)." + (["quicktime": "mov", "jpeg": "jpg", "x-m4v": "m4v"][end] ?? end)
    }

    /// The file as it is on this phone, when it was opened before.
    static func kept(_ media: DamageMedia, thumbnail: Bool = false) -> URL? {
        guard let url = DamageCache.url(name(media, thumbnail: thumbnail)), FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    /// The session goes along only to this company's own Kabba, never to another address.
    func request(_ address: String, signedIn: Bool) -> URLRequest? {
        guard let client = clientProvider(), let base = client.configuration.baseURL(),
              let url = URL(string: address, relativeTo: base)?.absoluteURL, ["http", "https"].contains(url.scheme ?? "") else { return nil }
        var request = URLRequest(url: url)
        let isOwn = url.host == base.host && url.port == base.port && url.scheme == base.scheme
        guard signedIn else { return request }
        guard isOwn else { return nil }
        client.standardHeaders().forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        return request
    }

    @discardableResult
    func load(_ media: DamageMedia, thumbnail: Bool = false, progress: ((Double) -> Void)? = nil, done: @escaping (Result<URL, APIError>) -> Void) -> Job {
        let job = Job()
        if let kept = Self.kept(media, thumbnail: thumbnail) {
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: kept.path)
            done(.success(kept))
            return job
        }
        let address = thumbnail ? (media.thumbnailUrl ?? media.url) : media.url
        guard let request = request(address, signedIn: media.needsSignIn) else {
            done(.failure(APIError(kind: .invalidRequest, message: "This file cannot be opened.")))
            return job
        }
        let task = session.downloadTask(with: request)
        let isSmall = thumbnail && media.thumbnailUrl != nil
        waiting[task.taskIdentifier] = Waiting(name: Self.name(media, thumbnail: isSmall), original: isSmall ? nil : media, progress: progress) { result in
            if !job.isCancelled { done(result) }
        }
        job.task = task
        task.resume()
        return job
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        waiting[downloadTask.taskIdentifier]?.progress?(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let job = waiting[downloadTask.taskIdentifier], let http = downloadTask.response as? HTTPURLResponse else { return }
        waiting[downloadTask.taskIdentifier] = nil
        guard (200..<300).contains(http.statusCode) else {
            let error = APIErrorClassifier.classify(statusCode: http.statusCode, body: try? Data(contentsOf: location))
            return job.done(.failure(error))
        }
        // Part of a file is never kept: it would look like all of it (2026-12-20).
        if let original = job.original, !MediaIntegrity.isWhole(location, byteSize: original.byteSize, sha256: original.sha256) {
            return job.done(.failure(APIError(kind: .transport, message: "The file did not arrive completely. Try again.", transport: .connectionLost)))
        }
        guard let target = DamageCache.url(job.name) else { return job.done(.failure(APIError(kind: .invalidRequest, message: "Sign in first."))) }
        do {
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: location, to: target)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete, .modificationDate: Date()], ofItemAtPath: target.path)
            DamageCache.trim()
            job.done(.success(target))
        } catch {
            job.done(.failure(APIError(kind: .invalidRequest, message: "This phone could not keep the file. Is it full?")))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let job = waiting.removeValue(forKey: task.taskIdentifier) else { return }
        job.done(.failure(error.map(APIErrorClassifier.transportError(from:)) ?? APIError.transport(.other, description: "No file")))
    }

    /// A redirect to another address does not take the session along.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        var request = request
        if request.url?.host != task.originalRequest?.url?.host { request.setValue(nil, forHTTPHeaderField: "Authorization") }
        completionHandler(request)
    }
}

/// Small pictures, decoded once, at the size they are shown.
enum DamagePicture {

    private static let memory: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 150
        return cache
    }()

    static func small(_ url: URL, key: String, points: CGFloat = 220, done: @escaping (UIImage?) -> Void) {
        if let image = memory.object(forKey: key as NSString) { return done(image) }
        let pixels = points * UIScreen.main.scale
        DispatchQueue.global(qos: .userInitiated).async {
            let image = decoded(url, pixels: pixels)
            DispatchQueue.main.async {
                if let image { memory.setObject(image, forKey: key as NSString) }
                done(image)
            }
        }
    }

    static func decoded(_ url: URL, pixels: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: pixels]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map(UIImage.init(cgImage:))
    }

    /// The first picture of a video on this phone.
    static func frame(_ url: URL, pixels: CGFloat = 640) -> UIImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: pixels, height: pixels)
        return (try? generator.copyCGImage(at: CMTime(seconds: 0.1, preferredTimescale: 600), actualTime: nil)).map(UIImage.init(cgImage:))
    }
}
