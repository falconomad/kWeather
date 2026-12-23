import MapKit
import Observation

/// Apple's worldwide place search, with suggestions while typing.
@Observable
final class PlaceSearch: NSObject, MKLocalSearchCompleterDelegate {
    private(set) var results: [MKLocalSearchCompletion] = []
    private(set) var failed = false
    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = .address
    }

    func update(_ text: String) {
        failed = false
        let query = text.trimmingCharacters(in: .whitespaces)
        if query.isEmpty { completer.cancel(); results = [] } else { completer.queryFragment = query }
    }

    func place(for completion: MKLocalSearchCompletion) async -> Place? {
        let search = MKLocalSearch(request: MKLocalSearch.Request(completion: completion))
        guard let item = try? await search.start().mapItems.first else { return nil }
        let mark = item.placemark
        return Place(name: mark.locality ?? completion.title,
                     detail: [mark.administrativeArea, mark.country].compactMap { $0 }.joined(separator: ", "),
                     latitude: mark.coordinate.latitude, longitude: mark.coordinate.longitude)
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) { results = completer.results }
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) { failed = true }
}
