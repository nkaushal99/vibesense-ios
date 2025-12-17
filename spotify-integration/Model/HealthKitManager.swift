import Foundation
import HealthKit

final class HealthKitManager {
    private let healthStore = HKHealthStore()
    private var anchor: HKQueryAnchor?
    private var query: HKAnchoredObjectQuery?
    private var workoutAnchor: HKQueryAnchor?
    private var workoutQuery: HKAnchoredObjectQuery?

    var onHeartRate: ((Double, Date) -> Void)?
    var onError: ((Error) -> Void)?
    var onWorkoutType: ((String?) -> Void)?
    var latestHRV: Double?
    var latestRestingHR: Double?
    var latestWorkoutType: String?

    func startHeartRateStreaming() async throws {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw NSError(domain: "HealthKit", code: -1, userInfo: [NSLocalizedDescriptionKey: "Health data not available on this device"])
        }

        let heartRateType = HKQuantityType.quantityType(forIdentifier: .heartRate)!
        let hrvType = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!
        let restingType = HKQuantityType.quantityType(forIdentifier: .restingHeartRate)!
        let workoutType = HKObjectType.workoutType()
        try await healthStore.requestAuthorization(toShare: [], read: [heartRateType, hrvType, restingType, workoutType])

        DispatchQueue.main.async { [weak self] in
            self?.beginQuery(for: heartRateType)
            self?.beginWorkoutQuery()
        }

        await fetchLatestHRV(hrvType)
        await fetchLatestRestingHR(restingType)
        await fetchLatestWorkoutType()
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

    private func beginWorkoutQuery() {
        let workoutType = HKObjectType.workoutType()
        let predicate = HKQuery.predicateForSamples(withStart: Date().addingTimeInterval(-86400), end: nil, options: .strictStartDate)

        let handler: (HKAnchoredObjectQuery, [HKSample]?, [HKDeletedObject]?, HKQueryAnchor?, Error?) -> Void = { [weak self] _, samples, _, newAnchor, error in
            DispatchQueue.main.async {
                self?.workoutAnchor = newAnchor
                self?.processWorkouts(samples: samples, error: error)
            }
        }

        workoutQuery = HKAnchoredObjectQuery(type: workoutType, predicate: predicate, anchor: workoutAnchor, limit: HKObjectQueryNoLimit, resultsHandler: handler)
        workoutQuery?.updateHandler = handler

        if let workoutQuery = workoutQuery {
            healthStore.execute(workoutQuery)
        }
    }

    private func processWorkouts(samples: [HKSample]?, error: Error?) {
        if let error = error {
            onError?(error)
            return
        }

        guard let workouts = samples as? [HKWorkout] else { return }
        guard let latest = workouts.sorted(by: { $0.startDate > $1.startDate }).first else { return }

        let typeName = Self.workoutDisplayName(for: latest.workoutActivityType)
        latestWorkoutType = typeName
        onWorkoutType?(typeName)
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

    private func fetchLatestWorkoutType() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let workoutType = HKObjectType.workoutType()
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)
            let query = HKSampleQuery(sampleType: workoutType, predicate: nil, limit: 1, sortDescriptors: [sort]) { [weak self] _, samples, error in
                defer { continuation.resume() }

                guard let self = self else { return }
                if let error = error {
                    self.onError?(error)
                    return
                }
                guard let workout = samples?.first as? HKWorkout else { return }

                let typeName = Self.workoutDisplayName(for: workout.workoutActivityType)
                DispatchQueue.main.async {
                    self.latestWorkoutType = typeName
                    self.onWorkoutType?(typeName)
                }
            }
            self.healthStore.execute(query)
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

    private static func workoutDisplayName(for type: HKWorkoutActivityType) -> String {
        switch type {
        case .running: return "running"
        case .walking: return "walking"
        case .cycling: return "cycling"
        case .yoga: return "yoga"
        case .traditionalStrengthTraining: return "strength_training"
        case .highIntensityIntervalTraining: return "hiit"
        case .hiking: return "hiking"
        case .swimming: return "swimming"
        case .rowing: return "rowing"
        case .pilates: return "pilates"
        case .mixedCardio: return "mixed_cardio"
        case .functionalStrengthTraining: return "functional_strength"
        default: return "other"
        }
    }
}
