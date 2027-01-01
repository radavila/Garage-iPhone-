import SwiftData
import XCTest
@testable import Garage

/// Same tables as Android `OnboardingParityTest`.
@MainActor
final class OnboardingTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func tearDown() {
        container = nil
    }

    // MARK: - Seeding and gate

    func testFreshInstallSeedsCatalogButWaitsForSetupBeforeGymsAndWeek() throws {
        container = try GarageModelContainer.make(inMemory: true, skipOnboarding: false)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<EquipmentCatalogItem>()), 24)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Movement>()), 46)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MovementSubstitution>()), 45)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Gym>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Workout>()), 0)
        XCTAssertFalse(try OnboardingService.hasCompletedOnboarding(context: context))

        try WeekPlanSeeder.ensureCurrentWeek(context: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Workout>()), 0, "No week before setup finishes")
    }

    func testSkipSeedsSampleGymsAndTheDefaultWeek() throws {
        container = try GarageModelContainer.make(inMemory: true, skipOnboarding: false)

        try OnboardingService.skip(context: context)

        let gyms = try context.fetch(FetchDescriptor<Gym>())
        XCTAssertEqual(Set(gyms.map(\.name)), ["Home Garage", "Hotel Downtown", "Travel Box"])
        let settings = try settings()
        XCTAssertTrue(settings.hasCompletedOnboarding)
        XCTAssertEqual(gyms.first { $0.id == settings.activeGymId }?.name, "Home Garage")
        XCTAssertEqual(settings.methodology, .generalConditioning)
        XCTAssertEqual(settings.trainingDaysPerWeek, 0)
        XCTAssertEqual(try currentWeek().count, 7)
    }

    func testExistingUsersAreMarkedCompleteOnUpgrade() throws {
        container = try GarageModelContainer.make(inMemory: true)
        let settings = try settings()
        settings.onboardingCompletedAt = nil
        try context.save()

        try SeedData.seedIfNeeded(context: context)

        XCTAssertTrue(settings.hasCompletedOnboarding)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Gym>()), 3, "Upgrade never adds gyms")
    }

    func testEmptyStoreIsNotMarkedComplete() throws {
        container = try GarageModelContainer.make(inMemory: true, skipOnboarding: false)
        XCTAssertFalse(try OnboardingService.markExistingUsersComplete(context: context))
        XCTAssertFalse(try settings().hasCompletedOnboarding)
    }

    // MARK: - Finish

    func testFinishCreatesExactlyOneActiveGymAndGeneratesTheWeek() throws {
        container = try GarageModelContainer.make(inMemory: true, skipOnboarding: false)
        var choices = OnboardingChoices()
        choices.methodology = .strength
        choices.fitnessLevel = .starting
        choices.gymName = "  Basement  "
        choices.selectTemplate(.hotelGym)
        choices.trainingDaysPerWeek = 3
        choices.timeBias = .shorter

        let gym = try OnboardingService.finish(choices, context: context)

        let gyms = try context.fetch(FetchDescriptor<Gym>())
        XCTAssertEqual(gyms.count, 1)
        XCTAssertEqual(gym.name, "Basement")
        XCTAssertTrue(gym.isDefault)
        let settings = try settings()
        XCTAssertEqual(settings.activeGymId, gym.id)
        XCTAssertTrue(settings.hasCompletedOnboarding)
        XCTAssertEqual(settings.methodology, .strength)
        XCTAssertEqual(settings.fitnessLevel, .starting)
        XCTAssertEqual(settings.trainingDaysPerWeek, 3)
        XCTAssertEqual(settings.defaultTimeBias, .shorter)

        let week = try currentWeek()
        XCTAssertEqual(week.count, 7)
        let training = week.filter { !$0.isRestDay }
        XCTAssertEqual(training.count, 3)
        XCTAssertTrue(training.allSatisfy { !$0.slots.isEmpty })
        XCTAssertTrue(week.allSatisfy { $0.timeBiasValue == .shorter && $0.fitnessLevel == .starting })
        XCTAssertEqual(week.map(\.title), ["Lower Strength", "Rest", "Upper Strength", "Rest", "Lower Volume", "Rest", "Rest"])
    }

    func testEquipmentCheckDecidesTheGymInventory() throws {
        container = try GarageModelContainer.make(inMemory: true, skipOnboarding: false)
        var choices = OnboardingChoices()
        choices.selectTemplate(.fullGarageGym)
        choices.equipmentKeys.remove("rower")
        choices.equipmentKeys.remove("barbell")
        choices.equipmentKeys.insert("ski_erg")

        let gym = try OnboardingService.finish(choices, context: context)

        let enabled = gym.inventoryProfile.enabledKeys
        XCTAssertEqual(enabled, choices.equipmentKeys)
        XCTAssertFalse(enabled.contains("rower"))
        XCTAssertTrue(enabled.contains("ski_erg"))
    }

    func testEmptyGymNameFallsBackToTemplateLabel() throws {
        container = try GarageModelContainer.make(inMemory: true, skipOnboarding: false)
        var choices = OnboardingChoices()
        choices.selectTemplate(.bodyweightOnly)
        let gym = try OnboardingService.finish(choices, context: context)
        XCTAssertEqual(gym.name, "Bodyweight only")
    }

    func testRunSetupAgainReusesAnExistingGym() throws {
        container = try GarageModelContainer.make(inMemory: true)
        let hotel = try XCTUnwrap(context.fetch(FetchDescriptor<Gym>()).first { $0.name == "Hotel Downtown" })
        var choices = OnboardingChoices()
        choices.existingGymId = hotel.id
        choices.trainingDaysPerWeek = 4

        try OnboardingService.finish(choices, context: context)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Gym>()), 3)
        XCTAssertEqual(try settings().activeGymId, hotel.id)
        XCTAssertEqual(try currentWeek().filter { !$0.isRestDay }.count, 4)
    }

    // MARK: - Days-per-week rule

    func testDaysPerWeekProducesThatManyTrainingDaysForEveryMethodology() {
        for methodology in TrainingMethodology.allCases {
            for days in [2, 3, 4, 5, 6] {
                let titles = WeekPlanGenerator.scheduledDayTitles(methodology: methodology, trainingDaysPerWeek: days)
                XCTAssertEqual(titles.count, 7)
                XCTAssertEqual(titles.filter { $0 != "Rest" }.count, days, "\(methodology) at \(days) days")
                XCTAssertEqual(Set(titles.filter { $0 != "Rest" }).count, days, "No blueprint day repeats")
            }
        }
    }

    func testZeroDaysKeepsTheBuiltInWeekExactly() {
        for methodology in TrainingMethodology.allCases {
            for offset in 0..<7 {
                XCTAssertEqual(
                    TrainingDaySchedule.blueprintIndex(offset: offset, daysPerWeek: 0, methodology: methodology),
                    offset
                )
            }
            XCTAssertEqual(
                WeekPlanGenerator.scheduledDayTitles(methodology: methodology, trainingDaysPerWeek: 0),
                WeekPlanGenerator.scheduledDayTitles(methodology: methodology, trainingDaysPerWeek: 6),
                "Six days is the built-in week"
            )
        }
        XCTAssertEqual(
            WeekPlanGenerator.scheduledDayTitles(methodology: .generalConditioning, trainingDaysPerWeek: 0),
            ["Full Body Mix", "Upper Push", "Engine", "Full Body", "Pull Focus", "Rest", "Easy Aerobic"]
        )
    }

    func testScheduleTableMatchesAndroid() {
        XCTAssertEqual(TrainingDaySchedule.trainingOffsets(daysPerWeek: 2), [0, 3])
        XCTAssertEqual(TrainingDaySchedule.trainingOffsets(daysPerWeek: 3), [0, 2, 4])
        XCTAssertEqual(TrainingDaySchedule.trainingOffsets(daysPerWeek: 4), [0, 1, 3, 4])
        XCTAssertEqual(TrainingDaySchedule.trainingOffsets(daysPerWeek: 5), [0, 1, 3, 4, 6])
        XCTAssertEqual(TrainingDaySchedule.trainingOffsets(daysPerWeek: 6), [0, 1, 2, 3, 4, 6])
        XCTAssertEqual(TrainingDaySchedule.clamp(1), 2)
        XCTAssertEqual(TrainingDaySchedule.clamp(9), 6)
        XCTAssertEqual(
            WeekPlanGenerator.scheduledDayTitles(methodology: .generalConditioning, trainingDaysPerWeek: 2),
            ["Full Body Mix", "Rest", "Rest", "Engine", "Rest", "Rest", "Rest"]
        )
        XCTAssertEqual(
            WeekPlanGenerator.scheduledDayTitles(methodology: .endurance, trainingDaysPerWeek: 5),
            ["Long Aerobic", "Strength Support", "Rest", "Threshold Mix", "Aerobic + Core", "Rest", "Long Easy"]
        )
    }

    func testSetupCopyUsesDescriptiveLabelsOnly() {
        let copy = TrainingMethodology.allCases.map(\.goalSummary)
            + TimeBias.allCases.flatMap { [$0.sessionLengthLabel, $0.sessionLengthDetail] }
        for line in copy {
            XCTAssertFalse(line.lowercased().contains("crossfit"), line)
        }
        XCTAssertEqual(TimeBias.allCases.map(\.sessionLengthLabel), ["Shorter sessions", "As planned", "Longer sessions"])
    }

    // MARK: - Helpers

    private func settings() throws -> UserSettings {
        try WorkoutPlanWriter.fetchSettings(context: context)
    }

    private func currentWeek() throws -> [Workout] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let daysFromMonday = (calendar.component(.weekday, from: today) + 5) % 7
        let start = calendar.date(byAdding: .day, value: -daysFromMonday, to: today)!
        let end = calendar.date(byAdding: .day, value: 7, to: start)!
        return try context.fetch(
            FetchDescriptor<Workout>(
                predicate: #Predicate { $0.scheduledDate >= start && $0.scheduledDate < end },
                sortBy: [SortDescriptor(\.scheduledDate)]
            )
        )
    }
}
