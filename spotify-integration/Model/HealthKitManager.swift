import Foundation
import HealthKit

final class HealthKitManager {
    private let healthStore = HKHealthStore()
    private var anchor: HKQueryAnchor?
    private var query: HKAnchoredObjectQuery?

    var onHeartRate: ((Double, Date) -> Void)?
    var onError: ((Error) -> Void)?
    var latestHRV: Double?
    var latestRestingHR: Double?

    func startHeartRateStreaming() async throws {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw NSError(domain: "HealthKit", code: -1, userInfo: [NSLocalizedDescriptionKey: "Health data not available on this device"])
        }

        let heartRateType = HKQuantityType.quantityType(forIdentifier: .heartRate)!
        let hrvType = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!
        let restingType = HKQuantityType.quantityType(forIdentifier: .restingHeartRate)!
        try await healthStore.requestAuthorization(toShare: [], read: [heartRateType, hrvType, restingType])

        DispatchQueue.main.async { [weak self] in
            self?.beginQuery(for: heartRateType)
        }

        await fetchLatestHRV(hrvType)
        await fetchLatestRestingHR(restingType)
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

    private func fetchLatestHRV(_ type: HKQuantityType) async {
        let unit = HKUnit.secondUnit(with: .milli)
        if let value = await latestQuantitySample(for: type, unit: unit) {
            latestHRV = value
        }
    }

    private func fetchLatestRestingHR(_ type: HKQuantityType) async {
        let unit = HKUnit.count().unitDivided(by: HKUnit.minute())
        if let value = await latestQuantitySample(for: type, unit: unit) {
            latestRestingHR = value
        }
    }

    private func latestQuantitySample(for type: HKQuantityType, unit: HKUnit) async -> Double? {
        await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)
            let query = HKSampleQuery(sampleType: type, predicate: nil, limit: 1, sortDescriptors: [sort]) { _, samples, error in
                if let error = error {
                    self.onError?(error)
                    continuation.resume(returning: nil)
                    return
                }
                guard let quantitySample = samples?.first as? HKQuantitySample else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: quantitySample.quantity.doubleValue(for: unit))
            }
            healthStore.execute(query)
        }
    }
}
