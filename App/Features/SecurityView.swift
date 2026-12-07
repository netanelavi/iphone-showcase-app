import HealthKit
import LocalAuthentication
import SwiftUI

struct HealthSnapshot {
    var steps: Double?
    var energy: Double?
    var heartRate: Double?
}

enum HealthReader {
    static func load() async -> HealthSnapshot? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let store = HKHealthStore()
        let types: Set<HKObjectType> = [
            HKQuantityType(.stepCount), HKQuantityType(.activeEnergyBurned), HKQuantityType(.heartRate),
        ]
        do { try await store.requestAuthorization(toShare: [], read: types) } catch { return nil }
        return HealthSnapshot(
            steps: await sum(store, .stepCount, .count()),
            energy: await sum(store, .activeEnergyBurned, .kilocalorie()),
            heartRate: await latest(store, .heartRate, HKUnit.count().unitDivided(by: .minute()))
        )
    }

    private static func sum(_ store: HKHealthStore, _ id: HKQuantityTypeIdentifier, _ unit: HKUnit) async -> Double? {
        await withCheckedContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(
                withStart: Calendar.current.startOfDay(for: Date()), end: Date())
            let query = HKStatisticsQuery(quantityType: HKQuantityType(id), quantitySamplePredicate: predicate,
                                          options: .cumulativeSum) { _, stats, _ in
                continuation.resume(returning: stats?.sumQuantity()?.doubleValue(for: unit))
            }
            store.execute(query)
        }
    }

    private static func latest(_ store: HKHealthStore, _ id: HKQuantityTypeIdentifier, _ unit: HKUnit) async -> Double? {
        await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(sampleType: HKQuantityType(id), predicate: nil, limit: 1,
                                      sortDescriptors: [sort]) { _, samples, _ in
                let sample = samples?.first as? HKQuantitySample
                continuation.resume(returning: sample?.quantity.doubleValue(for: unit))
            }
            store.execute(query)
        }
    }
}

struct SecurityView: View {
    @State private var authResult = "לא נבדק"
    @State private var biometry = ""
    @State private var health: HealthSnapshot?
    @State private var healthStatus = "לא נטען"

    var body: some View {
        List {
            Section("Face ID") {
                StatRow(title: "סוג", value: biometry.isEmpty ? "—" : biometry)
                StatRow(title: "תוצאה", value: authResult)
                Button("אמת עם Face ID") { Task { await authenticate() } }
            }
            Section("בריאות") {
                Button("טען נתוני בריאות") { Task { await loadHealth() } }
                if let health {
                    StatRow(title: "צעדים היום", value: health.steps.map { String(Int($0)) } ?? "אין נתון")
                    StatRow(title: "אנרגיה פעילה", value: health.energy.map { String(format: "%.0f קק״ל", $0) } ?? "אין נתון")
                    StatRow(title: "דופק אחרון", value: health.heartRate.map { String(format: "%.0f", $0) } ?? "אין נתון")
                } else {
                    Text(healthStatus).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("אבטחה ובריאות")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func authenticate() async {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            authResult = "לא זמין"
            return
        }
        biometry = context.biometryType == .faceID ? "Face ID" : "אחר"
        do {
            let ok = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                                      localizedReason: "הדגמת אימות")
            authResult = ok ? "אומת" : "נכשל"
        } catch {
            authResult = "בוטל או נכשל"
        }
    }

    private func loadHealth() async {
        healthStatus = "טוען..."
        health = await HealthReader.load()
        if health == nil { healthStatus = "לא זמין או שאין הרשאה" }
    }
}
