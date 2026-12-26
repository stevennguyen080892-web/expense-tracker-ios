import Foundation
import MapKit

/// Place suggestions while typing, backed by `MKLocalSearchCompleter`.
/// Needs no location permission: suggestions come from Apple Maps search.
final class LocationSearchService: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    struct Suggestion: Identifiable, Hashable {
        let id = UUID()
        let title: String
        let subtitle: String
        fileprivate let completion: MKLocalSearchCompletion

        /// Text stored in the expense when the suggestion is picked.
        var displayName: String {
            subtitle.isEmpty ? title : "\(title), \(subtitle)"
        }
    }

    @Published private(set) var suggestions: [Suggestion] = []

    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func update(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            clear()
            return
        }
        completer.queryFragment = trimmed
    }

    func clear() {
        completer.cancel()
        suggestions = []
    }

    /// Looks up the coordinate of a picked suggestion. Returns `nil` offline or on failure,
    /// in which case only the text is kept.
    func coordinate(for suggestion: Suggestion) async -> CLLocationCoordinate2D? {
        let request = MKLocalSearch.Request(completion: suggestion.completion)
        do {
            let response = try await MKLocalSearch(request: request).start()
            return response.mapItems.first?.placemark.coordinate
        } catch {
            return nil
        }
    }

    // MARK: - MKLocalSearchCompleterDelegate (called on the main thread)

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        suggestions = completer.results.prefix(5).map {
            Suggestion(title: $0.title, subtitle: $0.subtitle, completion: $0)
        }
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        suggestions = []
    }
}
