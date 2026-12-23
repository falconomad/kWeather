import CoreLocation

/// Finds the phone once, then names the place. Create and use it on the main thread.
final class LocationService: NSObject, CLLocationManagerDelegate {
    enum Outcome {
        case found(Place)
        case denied
        case failed
    }

    var onResult: ((Outcome) -> Void)?
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func request() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: onResult?(.denied)
        default: manager.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        // Also called at launch, before anyone has asked for a location.
        guard onResult != nil, manager.authorizationStatus != .notDetermined else { return }
        request()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        CLGeocoder().reverseGeocodeLocation(location) { [weak self] marks, _ in
            let mark = marks?.first
            let place = Place(name: mark?.locality ?? mark?.name ?? "Current location",
                              detail: mark?.country ?? "",
                              latitude: location.coordinate.latitude,
                              longitude: location.coordinate.longitude,
                              isCurrent: true)
            DispatchQueue.main.async { self?.onResult?(.found(place)) }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        onResult?(.failed)
    }
}
