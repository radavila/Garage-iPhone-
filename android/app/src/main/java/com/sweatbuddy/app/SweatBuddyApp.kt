package com.sweatbuddy.app

import android.app.Application
import com.sweatbuddy.app.billing.EntitlementManager
import com.sweatbuddy.app.billing.PlayBillingRepository
import com.sweatbuddy.app.data.AppDatabase
import com.sweatbuddy.app.data.EntitlementStore
import com.sweatbuddy.app.data.BusyGymRepository
import com.sweatbuddy.app.data.OnboardingRepository
import com.sweatbuddy.app.data.MondayReviewApplier
import com.sweatbuddy.app.data.ProgressRepository
import com.sweatbuddy.app.data.SetLogRepository
import com.sweatbuddy.app.data.TrainingRepository
import com.sweatbuddy.app.health.HealthConnectService
import com.sweatbuddy.app.ui.session.GuidedSessionController

class SweatBuddyApp : Application() {
    lateinit var repository: TrainingRepository
        private set
    lateinit var onboarding: OnboardingRepository
        private set
    lateinit var setLog: SetLogRepository
        private set
    lateinit var health: HealthConnectService
        private set
    lateinit var busyGym: BusyGymRepository
        private set
    lateinit var progress: ProgressRepository
        private set
    lateinit var guided: GuidedSessionController
        private set
    lateinit var entitlements: EntitlementManager
        private set
    lateinit var mondayReview: MondayReviewApplier
        private set
    lateinit var database: AppDatabase
        private set

    override fun onCreate() {
        super.onCreate()
        health = HealthConnectService(this)
        database = AppDatabase.create(this)
        repository = TrainingRepository(database, health)
        mondayReview = MondayReviewApplier(database, repository)
        busyGym = BusyGymRepository(database)
        onboarding = OnboardingRepository(database, repository)
        setLog = SetLogRepository(database, repository)
        progress = ProgressRepository(database)
        guided = GuidedSessionController(this, setLog, repository)
        entitlements = EntitlementManager(EntitlementStore(this), PlayBillingRepository(this))
    }
}
