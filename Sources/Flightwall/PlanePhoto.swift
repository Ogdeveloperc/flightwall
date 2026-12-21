import AppKit
import SwiftUI

struct PlanePhoto: Equatable, Sendable {
    let hex: String
    let thumbnail: URL
    let link: URL
    let photographer: String
}

/// Looks up one Planespotters photo per aircraft. API answers are cached in memory for up to 24 hours,
/// as the terms allow. Image bytes are never stored: the view below loads them and drops them again.
@MainActor
final class PlanePhotoLookup {
    private struct Response: Decodable {
        struct Item: Decodable {
            struct Thumbnail: Decodable { let src: String }
            let thumbnail_large: Thumbnail
            let link: String
            let photographer: String
        }
        let photos: [Item]?
    }

    private struct Entry {
        let expiresAt: Date
        let photo: PlanePhoto?
    }

    private var entries: [String: Entry] = [:]
    private var inFlight = false
    private var nextRequest = Date.distantPast

    /// One session for all image loads; it keeps nothing on disk.
    static let imageSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    /// Planespotters asks every non-browser client for a descriptive User-Agent with a contact.
    static var userAgent: String? {
        guard let contact = UserDefaults.standard.string(forKey: "photoContact")?
            .trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty else { return nil }
        return "Flightwall/0.1 (personal macOS flight display; \(contact))"
    }

    static func isEligible(_ hex: String) -> Bool {
        hex.utf8.count == 6 && hex.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) || (65...70).contains($0) }
    }

    func cached(_ hex: String, at now: Date) -> PlanePhoto?? {
        guard let entry = entries[hex], entry.expiresAt > now else { return nil }
        return .some(entry.photo)
    }

    func request(_ hex: String, at now: Date, onUpdate: @escaping @MainActor () -> Void) {
        guard Self.isEligible(hex), let agent = Self.userAgent, cached(hex, at: now) == nil,
              !inFlight, now >= nextRequest else { return }
        inFlight = true
        nextRequest = now.addingTimeInterval(3)
        Task {
            defer { inFlight = false }
            var request = URLRequest(url: URL(string: "https://api.planespotters.net/pub/photos/hex/\(hex.uppercased())")!, timeoutInterval: 8)
            request.setValue(agent, forHTTPHeaderField: "User-Agent")
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode
                if status == 429 || status == 403 {
                    nextRequest = .now.addingTimeInterval(300)
                    return
                }
                let item = status == 200 ? (try? JSONDecoder().decode(Response.self, from: data))?.photos?.first : nil
                let photo = item.flatMap { item -> PlanePhoto? in
                    guard let thumbnail = URL(string: item.thumbnail_large.src), let link = URL(string: item.link),
                          thumbnail.scheme == "https", link.scheme == "https" else { return nil }
                    return PlanePhoto(hex: hex, thumbnail: thumbnail, link: link, photographer: item.photographer)
                }
                entries[hex] = Entry(expiresAt: .now.addingTimeInterval(photo == nil ? 3_600 : 86_400), photo: photo)
                onUpdate()
            } catch {
                nextRequest = .now.addingTimeInterval(60)
            }
        }
    }
}

/// Shows the photo as a link to its Planespotters page with the photographer credited beside it.
struct PlanePhotoView: View {
    let photo: PlanePhoto
    @State private var image: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Link(destination: photo.link) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(.quaternary)
                    if let image {
                        Image(nsImage: image).resizable().scaledToFill()
                    }
                }
                .frame(height: 110)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .help(L("Planespotters.net'te aç"))
            HStack(spacing: 4) {
                Text(L("Foto: %@", photo.photographer))
                Spacer(minLength: 4)
                Link("Planespotters", destination: photo.link)
            }
            .font(.system(size: 9))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .task(id: photo.thumbnail) { await load() }
        .onDisappear { image = nil }
        .accessibilityElement(children: .contain)
    }

    private func load() async {
        guard let agent = PlanePhotoLookup.userAgent else { return }
        var request = URLRequest(url: photo.thumbnail, timeoutInterval: 10)
        request.setValue(agent, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await PlanePhotoLookup.imageSession.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return }
        image = NSImage(data: data)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
