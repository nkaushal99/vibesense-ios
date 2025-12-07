import Foundation
import HealthKit

final class HealthKitManager {
    private let healthStore = HKHealthStore()
    private var anchor: HKQueryAnchor?
    private var query: HKAnchoredObjectQuery?

    var onHeartRate: ((Double, Date) -> Void)?
    var onError: ((Error) -> Void)?

    func startHeartRateStreaming() async throws {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw NSError(domain: "HealthKit", code: -1, userInfo: [NSLocalizedDescriptionKey: "Health data not available on this device"])
        }

        let heartRateType = HKQuantityType.quantityType(forIdentifier: .heartRate)!
        try await healthStore.requestAuthorization(toShare: [], read: [heartRateType])

        DispatchQueue.main.async { [weak self] in
            self?.beginQuery(for: heartRateType)
        }
    }

    private func beginQuery(for type: HKQuantityType) {
        let predicate = HKQuery.predicateForSamples(withStart: Date().addingTimeInterval(-3600), end: nil, options: .strictStartDate)
        query = HKAnchoredObjectQuery(type: type, predicate: predicate, anchor: anchor, limit: HKObjectQueryNoLimit) { [weak self] _, samples, _, newAnchor, error in
            DispatchQueue.main.async {
                self?.anchor = newAnchor
                self?.process(samples: samples, error: error)
            }
        }

        query?.updateHandler = { [weak self] _, samples, _, newAnchor, error in
            DispatchQueue.main.async {
                self?.anchor = newAnchor
                self?.process(samples: samples, error: error)
            }
        }

        if let query = query {
            healthStore.execute(query)
        }
    }

    private func process(samples: [HKSample]?, error: Error?) {
        if let error = error {
            onError?(error)
            return
        }

        guard let quantitySamples = samples as? [HKQuantitySample] else { return }
        let unit = HKUnit.count().unitDivided(by: HKUnit.minute())

        for sample in quantitySamples {
            let bpm = sample.quantity.doubleValue(for: unit)
            onHeartRate?(bpm, sample.endDate)
        }
    }
}
