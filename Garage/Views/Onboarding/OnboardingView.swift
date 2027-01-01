import SwiftData
import SwiftUI

/// Five-step first-run setup: goal, experience, gym, schedule, flags. Also reopened from More.
struct OnboardingView: View {
    enum Mode {
        case firstRun
        case rerun
    }

    enum Step: Int, CaseIterable {
        case goal
        case experience
        case gym
        case schedule
        case flags
    }

    var mode: Mode = .firstRun
    var onFinished: () -> Void = {}

    @Environment(\.modelContext) private var modelContext
    @Query private var settingsRows: [UserSettings]
    @Query(sort: \Gym.name) private var gyms: [Gym]

    @State private var step: Step = ScreenshotLaunch.onboardingStep
    @State private var choices = OnboardingChoices()
    @State private var didLoadChoices = false
    @State private var confirmSkip = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            topBar
            progress
                .padding(.horizontal, 20)
                .padding(.top, 8)

            ScrollView {
                stepContent
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)

            footer
        }
        .garageScreen()
        .onAppear(perform: loadChoicesIfNeeded)
        .confirmationDialog(
            "Skip setup?",
            isPresented: $confirmSkip,
            titleVisibility: .visible
        ) {
            Button("Skip and use samples") { skip() }
            Button("Keep setting up", role: .cancel) {}
        } message: {
            Text("You’ll start with three sample gyms and a General conditioning week. Run setup again any time from More.")
        }
    }

    // MARK: - Chrome

    private var topBar: some View {
        HStack {
            if step != .goal {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { move(by: -1) }
                } label: {
                    Label("Back", systemImage: "chevron.left")
                        .font(.body.weight(.medium))
                }
                .accessibilityIdentifier("onboarding-back")
            }
            Spacer()
            Button(mode == .firstRun ? "Skip" : "Cancel") {
                if mode == .firstRun {
                    confirmSkip = true
                } else {
                    onFinished()
                }
            }
            .font(.body.weight(.medium))
            .accessibilityIdentifier("onboarding-skip")
        }
        .foregroundStyle(GarageTheme.steelBright)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .frame(height: 44)
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Step \(step.rawValue + 1) of \(Step.allCases.count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(GarageTheme.secondaryText)
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { item in
                    Capsule()
                        .fill(item.rawValue <= step.rawValue ? GarageTheme.steelBright : GarageTheme.divider)
                        .frame(height: 4)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .goal:
            OnboardingGoalStep(selection: $choices.methodology, showWelcome: mode == .firstRun)
        case .experience:
            OnboardingExperienceStep(selection: $choices.fitnessLevel)
        case .gym:
            OnboardingGymStep(
                choices: $choices,
                existingGyms: mode == .rerun ? gyms : [],
                onAddGymLocked: {
                    _ = EntitlementManager.shared.requestAddGym(existingCount: gyms.count)
                },
                canAddGym: EntitlementManager.shared.canAddGym(existingCount: gyms.count)
            )
        case .schedule:
            OnboardingScheduleStep(choices: $choices, isRerun: mode == .rerun)
        case .flags:
            OnboardingFlagsStep(selection: $choices.limitationFlags)
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(GarageTheme.mutedText)
            }
            GaragePrimaryButton(title: primaryTitle) {
                if step == .flags {
                    finish()
                } else {
                    withAnimation(.easeInOut(duration: 0.2)) { move(by: 1) }
                }
            }
            .disabled(isSaving)
            .accessibilityIdentifier("onboarding-continue")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(GarageTheme.charcoal.opacity(0.92).ignoresSafeArea(edges: .bottom))
    }

    private var primaryTitle: String {
        guard step == .flags else { return "Continue" }
        if isSaving { return "Building your week…" }
        return mode == .firstRun ? "Generate my first week" : "Update my week"
    }

    // MARK: - Actions

    private func move(by delta: Int) {
        guard let next = Step(rawValue: step.rawValue + delta) else { return }
        step = next
    }

    private func loadChoicesIfNeeded() {
        guard !didLoadChoices else { return }
        didLoadChoices = true
        guard mode == .rerun, let settings = settingsRows.first else { return }
        choices.methodology = settings.methodology
        choices.fitnessLevel = settings.fitnessLevel
        choices.timeBias = settings.defaultTimeBias
        if settings.trainingDaysPerWeek > 0 {
            choices.trainingDaysPerWeek = settings.trainingDaysPerWeek
        }
        choices.existingGymId = settings.activeGymId ?? gyms.first(where: \.isDefault)?.id
        choices.limitationFlags = settings.limitationFlags
    }

    private func skip() {
        do {
            try OnboardingService.skip(context: modelContext)
            onFinished()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func finish() {
        if mode == .rerun, choices.existingGymId == nil,
           !EntitlementManager.shared.requestAddGym(existingCount: gyms.count) {
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try OnboardingService.finish(choices, context: modelContext)
            PhoneWatchBridge.shared.publishTodayIfPossible()
            onFinished()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension ScreenshotLaunch {
    /// `-GarageSkipOnboarding` seeds sample data on a fresh install so screenshot runs land on Today.
    static var skipOnboarding: Bool {
        ProcessInfo.processInfo.arguments.contains("-GarageSkipOnboarding")
            || UserDefaults.standard.bool(forKey: "GarageSkipOnboarding")
    }

    /// `-GarageOnboardingStep 1…5` opens setup on that step for screenshots.
    static var onboardingStep: OnboardingView.Step {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-GarageOnboardingStep"),
              args.indices.contains(idx + 1),
              let value = Int(args[idx + 1]),
              let step = OnboardingView.Step(rawValue: value - 1) else { return .goal }
        return step
    }
}

#Preview {
    OnboardingView()
        .modelContainer(try! GarageModelContainer.make(inMemory: true, skipOnboarding: false))
}
