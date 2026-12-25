package com.sweatbuddy.app

import android.app.Application
import com.sweatbuddy.app.data.AppDatabase
import com.sweatbuddy.app.data.TrainingRepository
import com.sweatbuddy.app.health.HealthConnectService

class SweatBuddyApp : Application() {
    lateinit var repository: TrainingRepository
        private set
    lateinit var health: HealthConnectService
        private set

    override fun onCreate() {
        super.onCreate()
        health = HealthConnectService(this)
        repository = TrainingRepository(AppDatabase.create(this), health)
    }
}
