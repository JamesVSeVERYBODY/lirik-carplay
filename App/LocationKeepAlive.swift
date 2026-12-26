import CoreLocation
import Observation

/// iOS refuses Live Activity updates from an app that is only running because it plays background audio
/// (liveactivitiesd: "Process is only playing background media so is forbidden to update activity").
/// Running for location as well lifts that. Accuracy is the lowest there is, and the positions are ignored.
@MainActor @Observable
final class LocationKeepAlive: NSObject, @preconcurrency CLLocationManagerDelegate {
    private(set) var isDenied = false
    private(set) var isRunning = false

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var isWanted = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        // Otherwise iOS stops the updates, and suspends the app, when the car stands still.
        manager.pausesLocationUpdatesAutomatically = false
    }

    /// Call while the app is on screen. iOS doesn't allow it to begin in the background.
    func start() {
        isWanted = true
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()  // The delegate continues once it's answered.
        } else {
            refresh()
        }
    }

    func stop() {
        isWanted = false
        refresh()
    }

    private func refresh() {
        let status = manager.authorizationStatus
        isDenied = status == .denied || status == .restricted
        let shouldRun = isWanted && (status == .authorizedWhenInUse || status == .authorizedAlways)
        guard shouldRun != isRunning else { return }
        isRunning = shouldRun
        manager.allowsBackgroundLocationUpdates = shouldRun
        if shouldRun { manager.startUpdatingLocation() } else { manager.stopUpdatingLocation() }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { refresh() }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
