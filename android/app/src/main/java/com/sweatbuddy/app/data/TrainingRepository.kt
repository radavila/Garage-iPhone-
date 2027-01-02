package com.sweatbuddy.app.data

import com.sweatbuddy.app.domain.AdaptedSlot
import com.sweatbuddy.app.domain.FitnessLevel
import com.sweatbuddy.app.domain.LoadBias
import com.sweatbuddy.app.domain.LoadFit
import com.sweatbuddy.app.domain.MethodologySource
import com.sweatbuddy.app.domain.TimeBias
import com.sweatbuddy.app.domain.WorkoutScaler
import com.sweatbuddy.app.domain.CoachImportDocument
import com.sweatbuddy.app.domain.CoachImportEquipment
import com.sweatbuddy.app.domain.CoachImportException
import com.sweatbuddy.app.domain.CoachImportGym
import com.sweatbuddy.app.domain.CoachImportParser
import com.sweatbuddy.app.domain.CoachImportWorkout
import com.sweatbuddy.app.domain.ConflictPolicy
import com.sweatbuddy.app.domain.Dates
import com.sweatbuddy.app.domain.DayPlan
import com.sweatbuddy.app.domain.EquipmentAttributeDefaults
import com.sweatbuddy.app.domain.EquipmentAttributeUnit
import com.sweatbuddy.app.domain.GymInventoryProfile
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.ImportApplyResult
import com.sweatbuddy.app.domain.ImportPreview
import com.sweatbuddy.app.domain.ImportPreviewItem
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.MovementRef
import com.sweatbuddy.app.domain.PrescriptionTuning
import com.sweatbuddy.app.domain.SeedCatalog
import com.sweatbuddy.app.domain.ScalingPreset
import com.sweatbuddy.app.domain.ScalingPresetMemory
import com.sweatbuddy.app.domain.ScalingPresetOverlay
import com.sweatbuddy.app.domain.SessionOverlay
import com.sweatbuddy.app.domain.SessionSpec
import com.sweatbuddy.app.domain.SlotSpec
import com.sweatbuddy.app.domain.SlotRef
import com.sweatbuddy.app.domain.SubstitutionRef
import com.sweatbuddy.app.domain.TodaySessionSpecs
import com.sweatbuddy.app.domain.TrainingDaySchedule
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.domain.WeekPlanBlueprints
import com.sweatbuddy.app.domain.WeekTemplate
import com.sweatbuddy.app.health.HealthConnectService
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import java.time.LocalDate
import java.util.UUID

data class GymSnapshot(
    val gym: GymEntity,
    val equipment: List<GymEquipmentEntity>,
) {
    val enabledPieceCount: Int get() = equipment.count { it.enabled }

    fun profile(): GymInventoryProfile {
        val enabled = equipment.filter { it.enabled }
        return GymInventoryProfile(
            enabledKeys = enabled.map { it.equipmentKey }.toSet(),
            valuesByKey = enabled.mapNotNull { row ->
                val values = row.attributeValues()
                if (values.isEmpty()) null else row.equipmentKey to values
            }.toMap(),
            unitByKey = enabled.associate { row ->
                row.equipmentKey to (EquipmentAttributeUnit.from(row.attributeUnit)
                    ?: EquipmentAttributeDefaults.unit(row.equipmentKey))
            },
        )
    }
}

data class WorkoutSnapshot(
    val workout: WorkoutEntity,
    val slots: List<WorkoutSlotEntity>,
) {
    val orderedSlots: List<WorkoutSlotEntity> get() = slots.sortedBy { it.position }
    val patternSummary: String
        get() {
            val seen = linkedSetOf<String>()
            orderedSlots.forEach { seen += it.pattern }
            return seen.joinToString(" ")
        }
}

data class TodayState(
    val settings: UserSettingsEntity,
    val workout: WorkoutSnapshot?,
    val result: SessionResultEntity?,
    val gyms: List<GymSnapshot>,
    val activeGym: GymSnapshot?,
    val adaptedSlots: List<AdaptedSlot>,
    val movements: List<MovementEntity>,
)

data class WeekDayState(
    val date: LocalDate,
    val label: String,
    val workout: WorkoutSnapshot?,
    val isToday: Boolean,
)

data class GeneratePreview(
    val methodologyLabel: String,
    val gymName: String?,
    val days: List<GenerateDayOutcome>,
    val refreshCount: Int,
    val keepCompletedCount: Int,
    val insertCount: Int,
    val notes: List<String>,
)

data class GenerateDayOutcome(
    val dayLabel: String,
    val title: String,
    val detail: String,
)

data class GenerateApplyResult(
    val refreshed: Int,
    val inserted: Int,
    val keptCompleted: Int,
    val methodologyLabel: String,
    val gymName: String?,
)

class TrainingRepository(
    private val db: AppDatabase,
    private val health: HealthConnectService,
) {
    private val dao = db.dao()
    private val setLogDao = db.setLogDao()

    val settings: Flow<UserSettingsEntity?> = dao.observeSettings()
    val workouts: Flow<List<WorkoutEntity>> = dao.observeWorkouts()
    val slots: Flow<List<WorkoutSlotEntity>> = dao.observeSlots()
    val results: Flow<List<SessionResultEntity>> = dao.observeResults()
    val gyms: Flow<List<GymEntity>> = dao.observeGyms()
    val gymEquipment: Flow<List<GymEquipmentEntity>> = dao.observeGymEquipment()
    val movements: Flow<List<MovementEntity>> = dao.observeMovements()
    val substitutions: Flow<List<SubstitutionEntity>> = dao.observeSubstitutions()
    val catalog: Flow<List<EquipmentCatalogEntity>> = dao.observeCatalog()

    fun observeStore(): Flow<Unit> = combine(
        listOf(settings, workouts, slots, results, gyms, gymEquipment, movements, substitutions),
    ) { }

    suspend fun seedIfNeeded() {
        if (dao.settings() == null) {
            dao.upsertSettings(UserSettingsEntity())
        }
        dao.upsertCatalog(
            SeedCatalog.equipment.mapIndexed { index, item ->
                EquipmentCatalogEntity(
                    key = item.key,
                    name = item.name,
                    category = item.category,
                    sortOrder = index,
                    attributeKind = EquipmentAttributeDefaults.kind(item.key).name,
                    defaultUnit = EquipmentAttributeDefaults.unit(item.key).raw,
                )
            },
        )
        val existingMovementKeys = dao.movements().map { it.key }.toSet()
        dao.insertMovements(
            SeedCatalog.movements.mapIndexedNotNull { index, item ->
                if (existingMovementKeys.contains(item.key)) null
                else MovementEntity(
                    key = item.key,
                    name = item.name,
                    pattern = item.pattern.key,
                    requiredEquipmentKeys = item.equipment.joinToString(","),
                    sortOrder = index,
                )
            },
        )
        val existingPairs = dao.substitutions().map { "${it.fromMovementKey}->${it.toMovementKey}" }.toSet()
        dao.insertSubstitutions(
            SeedCatalog.substitutions.mapIndexedNotNull { index, row ->
                val pair = "${row.from}->${row.to}"
                if (existingPairs.contains(pair)) null
                else SubstitutionEntity(
                    id = "sub-$index-${row.from}-${row.to}",
                    fromMovementKey = row.from,
                    toMovementKey = row.to,
                    priority = row.priority,
                    notes = row.notes,
                )
            },
        )
        markExistingUsersComplete()
        if (!requireSettings().hasCompletedOnboarding) return
        seedGyms()
        ensureCurrentWeek()
    }

    /**
     * Users upgrading from a build without onboarding already have gyms, a week, or results
     * (older builds seeded gyms and a week on first launch), so they never see setup.
     */
    suspend fun markExistingUsersComplete(now: Long = now()): Boolean {
        val settings = requireSettings()
        if (settings.hasCompletedOnboarding) return false
        val hasData = dao.gyms().isNotEmpty() || dao.results().isNotEmpty() || dao.workouts().isNotEmpty()
        if (!hasData) return false
        dao.upsertSettings(settings.copy(onboardingCompletedAt = now, updatedAt = now))
        return true
    }

    /** Skip keeps the pre-onboarding behavior: sample gyms and the General conditioning week. */
    suspend fun skipOnboarding() {
        dao.upsertSettings(requireSettings().copy(onboardingCompletedAt = now(), updatedAt = now()))
        seedGyms()
        ensureCurrentWeek()
    }

    private suspend fun seedGyms() {
        val existing = dao.gyms()
        if (existing.isNotEmpty()) {
            ensureActiveGymPointer(existing)
            return
        }
        val home = makeGym("Home Garage", GymTemplateKey.FULL_GARAGE_GYM, isDefault = true)
        val hotel = makeGym("Hotel Downtown", GymTemplateKey.HOTEL_GYM, isDefault = false)
        val travel = makeGym("Travel Box", GymTemplateKey.FUNCTIONAL_FITNESS_BOX, isDefault = false)
        listOf(home, hotel, travel).forEach { snapshot ->
            dao.upsertGym(snapshot.gym)
            dao.upsertGymEquipment(snapshot.equipment)
        }
        val settings = requireSettings()
        dao.upsertSettings(settings.copy(activeGymId = home.gym.id, updatedAt = now()))
    }

    private suspend fun ensureActiveGymPointer(gyms: List<GymEntity>) {
        val settings = requireSettings()
        if (settings.activeGymId != null && gyms.any { it.id == settings.activeGymId }) return
        val preferred = gyms.firstOrNull { it.isDefault } ?: gyms.firstOrNull()
        dao.upsertSettings(settings.copy(activeGymId = preferred?.id, updatedAt = now()))
    }

    /**
     * Does nothing until first-run setup is finished or skipped. After setup with a
     * days-per-week choice, missing days come from the week generator instead of the sample week.
     */
    suspend fun ensureCurrentWeek() {
        val settings = requireSettings()
        if (!settings.hasCompletedOnboarding) return
        if (settings.trainingDaysPerWeek > 0) {
            fillMissingDays()
            workoutOn(Dates.today())?.let { retuneTodayIfNeeded(it, settings, dao.movements().associateBy { m -> m.key }) }
            return
        }
        val methodology = settings.methodology
        val today = Dates.today()
        val weekStart = Dates.mondayStart(today)
        val movements = dao.movements().associateBy { it.key }
        for (offset in 0 until 7) {
            val day = weekStart.plusDays(offset.toLong())
            val existing = workoutOn(day)
            if (day == today) {
                if (existing != null) {
                    retuneTodayIfNeeded(existing, settings, movements)
                } else {
                    insertSession(
                        TodaySessionSpecs.spec(methodology),
                        day,
                        methodology.key,
                        settings.fitnessLevel,
                        movements,
                    )
                }
                continue
            }
            if (existing != null) continue
            insertSession(WeekTemplate.days[offset], day, methodology.key, settings.fitnessLevel, movements)
        }
    }

    suspend fun todayState(): TodayState {
        ensureCurrentWeek()
        val settings = requireSettings()
        val gymSnapshots = gymSnapshots()
        val active = activeGym(settings, gymSnapshots)
        val workout = workoutOn(Dates.today())
        val result = workout?.let { snap -> dao.results().firstOrNull { it.workoutId == snap.workout.id } }
        val adapted = if (workout == null || workout.workout.isRestDay) {
            emptyList()
        } else if (active == null) {
            workout.orderedSlots.map { passthrough(it) }
        } else {
            val movements = dao.movements().map { it.toRef() }
            val taken = workout.workout.unavailableEquipmentKeys
            ScalingPresetOverlay.render(
                slots = workout.orderedSlots.map { it.toRef() },
                profile = active.profile(),
                unavailable = taken,
                movements = movements,
                substitutions = dao.substitutions().map {
                    SubstitutionRef(it.fromMovementKey, it.toMovementKey, it.priority)
                },
                limitations = appliedLimitations(settings),
                preset = ScalingPresetMemory.preset(active.gym.id, settings.scalingPresetByGym),
                storedLoadBias = workout.workout.loadBiasValue,
            )
        }
        return TodayState(settings, workout, result, gymSnapshots, active, adapted, dao.movements())
    }

    suspend fun weekDays(): List<WeekDayState> {
        ensureCurrentWeek()
        val today = Dates.today()
        val weekStart = Dates.mondayStart(today)
        val labels = listOf("MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN")
        return (0 until 7).map { offset ->
            val date = weekStart.plusDays(offset.toLong())
            WeekDayState(
                date = date,
                label = labels[offset],
                workout = workoutOn(date),
                isToday = date == today,
            )
        }
    }

    suspend fun setMethodology(methodology: TrainingMethodology) {
        val settings = requireSettings()
        dao.upsertSettings(settings.copy(methodologyKey = methodology.key, updatedAt = now()))
        ensureCurrentWeek()
    }

    suspend fun setFitnessLevel(level: FitnessLevel) {
        val settings = requireSettings()
        dao.upsertSettings(settings.copy(fitnessLevelKey = level.key, updatedAt = now()))
        ensureCurrentWeek()
    }

    suspend fun setScalingPreset(gymId: String, preset: ScalingPreset) {
        val settings = requireSettings()
        dao.upsertSettings(
            settings.copy(
                scalingPresetByGym = ScalingPresetMemory.remembering(preset, gymId, settings.scalingPresetByGym),
                updatedAt = now(),
            ),
        )
    }

    suspend fun setLimitationFlags(flags: Set<com.sweatbuddy.app.domain.LimitationFlag>) {
        if (!com.sweatbuddy.app.domain.LimitationAccess.isEnabled) return
        val settings = requireSettings()
        dao.upsertSettings(
            settings.copy(
                limitationFlagKeys = com.sweatbuddy.app.domain.LimitationFlag.store(flags),
                updatedAt = now(),
            ),
        )
    }

    private fun appliedLimitations(settings: UserSettingsEntity): Set<com.sweatbuddy.app.domain.LimitationFlag> =
        if (com.sweatbuddy.app.domain.LimitationAccess.isEnabled) settings.limitationFlags else emptySet()

    suspend fun markStarted(workoutId: String) {
        val workout = dao.workout(workoutId) ?: return
        if (workout.isCompleted || workout.isRestDay || workout.startedAt != null) return
        dao.updateWorkout(workout.copy(startedAt = now()))
    }

    suspend fun setTimeBias(workoutId: String, bias: TimeBias) {
        val snapshot = workoutSnapshot(workoutId) ?: return
        if (!snapshot.workout.canEditScale) return
        val baseMinutes = if (snapshot.workout.baseEstimatedMinutes > 0) {
            snapshot.workout.baseEstimatedMinutes
        } else {
            snapshot.workout.estimatedMinutes
        }
        dao.updateWorkout(
            snapshot.workout.copy(
                timeBias = bias.key,
                estimatedMinutes = WorkoutScaler.applyTimeBias(baseMinutes, bias),
            ),
        )
        snapshot.orderedSlots.forEach { slot ->
            val base = slot.basePrescription.ifBlank { slot.prescription }
            dao.updateSlot(slot.copy(prescription = WorkoutScaler.applyTimeBias(base, bias)))
        }
    }

    suspend fun setLoadBias(workoutId: String, bias: LoadBias) {
        val workout = dao.workout(workoutId) ?: return
        if (!workout.canEditScale) return
        dao.updateWorkout(workout.copy(loadBias = bias.key))
    }

    suspend fun setMethodologyOverride(workoutId: String, methodology: TrainingMethodology?) {
        val snapshot = workoutSnapshot(workoutId) ?: return
        if (!snapshot.workout.canEditScale) return
        val settings = requireSettings()
        val day = Dates.localDate(snapshot.workout.scheduledDate)
        val source = if (methodology == null) MethodologySource.SETTINGS else MethodologySource.OVERRIDE
        val resolved = methodology ?: settings.methodology
        val takenThisSession = snapshot.workout.unavailableEquipmentJson
        val warmUpJson = snapshot.workout.warmUpJson
        deleteWorkout(workoutId)
        val movements = dao.movements().associateBy { it.key }
        val timeBias = settings.defaultTimeBiasValue
        if (source == MethodologySource.SETTINGS && day == Dates.today() && settings.trainingDaysPerWeek == 0) {
            insertSession(
                TodaySessionSpecs.spec(resolved),
                day,
                resolved.key,
                settings.fitnessLevel,
                movements,
                source,
                timeBias,
            )
        } else {
            val ctx = generatorContext()
            val plan = WeekPlanBlueprints.dayPlan(
                methodology = resolved,
                offset = Dates.dayIndexMonday(day),
                inventory = ctx.inventory,
                profile = ctx.profile,
                recentKeys = ctx.recentKeys,
                movements = ctx.movements,
                fitness = settings.fitnessLevel,
                timeBias = timeBias,
                trainingDaysPerWeek = ctx.trainingDaysPerWeek,
                limitations = ctx.limitations,
            )
            insertPlan(plan, day, resolved.key, settings.fitnessLevel, movements, source, timeBias)
        }
        carryTakenEquipment(day, takenThisSession)
        carryWarmUp(day, warmUpJson)
    }

    suspend fun setHealthSync(enabled: Boolean) {
        val settings = requireSettings()
        dao.upsertSettings(settings.copy(healthSyncEnabled = enabled, updatedAt = now()))
    }

    suspend fun setTimerCueSettings(settings: com.sweatbuddy.app.domain.TimerCueSettings) {
        val row = requireSettings()
        val value = settings.clamped()
        dao.upsertSettings(
            row.copy(
                timerCountdownEnabled = value.countdownEnabled,
                timerCountdownSeconds = value.countdownSeconds,
                timerBeepsEnabled = value.beepsEnabled,
                timerVoiceEnabled = value.voiceEnabled,
                timerVoiceRate = value.voiceRate,
                timerRespectSilentSwitch = value.respectSilentSwitch,
                updatedAt = now(),
            ),
        )
    }

    suspend fun setActiveGym(gymId: String) {
        val settings = requireSettings()
        dao.upsertSettings(settings.copy(activeGymId = gymId, updatedAt = now()))
    }

    suspend fun setDefaultGym(gymId: String) {
        val gyms = dao.gyms()
        gyms.forEach { gym ->
            dao.updateGym(gym.copy(isDefault = gym.id == gymId, updatedAt = now()))
        }
        val settings = requireSettings()
        if (settings.activeGymId == null) {
            dao.upsertSettings(settings.copy(activeGymId = gymId, updatedAt = now()))
        }
    }

    suspend fun deleteGym(gymId: String) {
        val settings = requireSettings()
        val gym = dao.gyms().firstOrNull { it.id == gymId } ?: return
        val wasActive = settings.activeGymId == gym.id
        val wasDefault = gym.isDefault
        dao.deleteGym(gym.id)
        val remaining = dao.gyms()
        if (wasDefault) {
            remaining.firstOrNull()?.let { next ->
                dao.updateGym(next.copy(isDefault = true, updatedAt = now()))
            }
        }
        if (wasActive) {
            val nextId = remaining.firstOrNull { it.isDefault }?.id ?: remaining.firstOrNull()?.id
            dao.upsertSettings(requireSettings().copy(activeGymId = nextId, updatedAt = now()))
        }
    }

    suspend fun createGym(name: String, template: GymTemplateKey): GymEntity {
        val existing = dao.gyms()
        val makeDefault = existing.isEmpty()
        val snapshot = makeGym(name, template, makeDefault)
        dao.upsertGym(snapshot.gym)
        dao.upsertGymEquipment(snapshot.equipment)
        if (makeDefault) {
            dao.upsertSettings(requireSettings().copy(activeGymId = snapshot.gym.id, updatedAt = now()))
        }
        return snapshot.gym
    }

    suspend fun renameGym(gymId: String, name: String) {
        val gym = dao.gyms().firstOrNull { it.id == gymId } ?: return
        dao.updateGym(gym.copy(name = name, updatedAt = now()))
    }

    suspend fun ensureCatalogCoverage(gymId: String) {
        val catalogKeys = dao.catalog().map { it.key }
        val existing = dao.equipmentForGym(gymId)
        val have = existing.map { it.equipmentKey }.toSet()
        val missing = catalogKeys.filter { !have.contains(it) }.map { key ->
            GymEquipmentEntity(
                id = UUID.randomUUID().toString(),
                gymId = gymId,
                equipmentKey = key,
                quantity = 1,
                enabled = false,
            )
        }
        if (missing.isNotEmpty()) dao.upsertGymEquipment(missing)
        dao.equipmentForGym(gymId).filter { it.enabled }.forEach { row ->
            val updated = row.withDefaultsIfNeeded()
            if (updated != row) dao.updateGymEquipment(updated)
        }
        dao.gyms().firstOrNull { it.id == gymId }?.let {
            dao.updateGym(it.copy(updatedAt = now()))
        }
    }

    suspend fun updateEquipment(row: GymEquipmentEntity) {
        dao.updateGymEquipment(row)
        dao.gyms().firstOrNull { it.id == row.gymId }?.let {
            dao.updateGym(it.copy(updatedAt = now()))
        }
    }

    suspend fun gymSnapshot(gymId: String): GymSnapshot? {
        val gym = dao.gyms().firstOrNull { it.id == gymId } ?: return null
        return GymSnapshot(gym, dao.equipmentForGym(gymId))
    }

    suspend fun gymSnapshots(): List<GymSnapshot> {
        val equipment = dao.allGymEquipment().groupBy { it.gymId }
        return dao.gyms().map { GymSnapshot(it, equipment[it.id].orEmpty()) }
    }

    suspend fun completeSession(
        workoutId: String,
        score: Int,
        skipDetails: Boolean,
        drafts: List<SlotLogDraft>,
    ): Pair<SessionResultEntity, String?> {
        val workout = dao.workout(workoutId) ?: error("Workout missing")
        val completedAt = now()
        val startedAt = workout.startedAt
        val savedDraft = LogDraft.decode(workout.logDraftJson)
        dao.updateWorkout(workout.copy(isCompleted = true, completedAt = completedAt, logDraftJson = null))
        val warmUp = com.sweatbuddy.app.domain.WarmUpLog.decode(workout.warmUpJson)
        val conditioning = savedDraft?.conditioning
        val gymId = activeGym(requireSettings(), gymSnapshots())?.gym?.id
        val durationSeconds = startedAt?.let { maxOf(0, ((completedAt - it) / 1000).toInt()) }
        val timeDomain = durationSeconds?.let { seconds ->
            when {
                seconds < 10 * 60 -> "short"
                seconds <= 20 * 60 -> "medium"
                else -> "long"
            }
        }
        val result = SessionResultEntity(
            id = UUID.randomUUID().toString(),
            workoutId = workout.id,
            score = maxOf(score, 0),
            loggedAt = completedAt,
            gymId = gymId,
            startedAt = startedAt,
            endedAt = completedAt,
            durationSeconds = durationSeconds,
            timeDomain = timeDomain,
            plannedMinutes = workout.estimatedMinutes,
            timeBias = workout.timeBias,
            loadBias = workout.loadBias,
            fitnessLevelKey = workout.fitnessLevelKey,
            methodologyKey = workout.methodologyKey,
            warmUpStatus = warmUp?.status ?: com.sweatbuddy.app.domain.WarmUpStatus.NONE.key,
            warmUpJson = workout.warmUpJson,
            conditioningMode = conditioning?.takeIf { it.scoreLine != null }?.mode?.let {
                when (it) {
                    com.sweatbuddy.app.domain.ConditioningMode.INTERVALS -> "intervals"
                    com.sweatbuddy.app.domain.ConditioningMode.AS_MANY_ROUNDS -> "asManyRounds"
                    com.sweatbuddy.app.domain.ConditioningMode.FOR_TIME -> "forTime"
                    com.sweatbuddy.app.domain.ConditioningMode.STATION_ROTATION -> "stationRotation"
                }
            },
            conditioningScore = conditioning?.scoreLine,
            conditioningJson = conditioning?.takeIf { it.scoreLine != null }?.let {
                kotlinx.serialization.json.Json.encodeToString(com.sweatbuddy.app.domain.ConditioningRun.serializer(), it)
            },
        )
        dao.upsertResult(result)
        if (!skipDetails) {
            val rows = drafts.map { draft ->
                draft to SlotResultEntity(
                    id = UUID.randomUUID().toString(),
                    sessionResultId = result.id,
                    position = draft.position,
                    movementKey = draft.movementKey,
                    movementName = draft.movementName,
                    pattern = draft.pattern,
                    loadText = draft.summary.trim(),
                    notes = draft.notes.trim(),
                    plannedMovementKey = draft.plannedMovementKey,
                    plannedPrescription = draft.plannedPrescription,
                )
            }
            dao.upsertSlotResults(rows.map { it.second })
            setLogDao.insertSets(
                rows.flatMap { (draft, row) ->
                    draft.sets.filter { it.hasValue }.mapIndexed { index, entry -> SetResultEntity.from(entry, row.id, index) }
                },
            )
        }
        var healthError: String? = null
        val settings = requireSettings()
        if (settings.healthSyncEnabled) {
            val (recordId, error) = health.saveCompletedSession(
                workoutTitle = workout.title,
                methodology = workout.methodology,
                estimatedMinutes = workout.estimatedMinutes,
                completedAtMillis = completedAt,
                sessionResultId = result.id,
                existingRecordId = result.healthConnectRecordId,
            )
            healthError = error
            if (!recordId.isNullOrBlank()) {
                dao.updateResult(result.copy(healthConnectRecordId = recordId))
            }
        }
        val evaluated = evaluateScaling(workout.id)
        val stored = evaluated ?: dao.result(result.id) ?: result
        return stored to healthError
    }

    private suspend fun evaluateScaling(workoutId: String): SessionResultEntity? {
        val workout = workoutSnapshot(workoutId) ?: return null
        val result = dao.results().firstOrNull { it.workoutId == workoutId } ?: return null
        val gyms = gymSnapshots()
        val gym = gyms.firstOrNull { it.gym.id == result.gymId } ?: activeGym(requireSettings(), gyms)
        val movements = dao.movements().map { it.toRef() }
        val adapted = if (gym == null) {
            workout.orderedSlots.map { passthrough(it) }
        } else {
            val taken = workout.workout.unavailableEquipmentKeys
            val settings = requireSettings()
            ScalingPresetOverlay.render(
                slots = workout.orderedSlots.map { it.toRef() },
                profile = gym.profile(),
                unavailable = taken,
                movements = movements,
                substitutions = dao.substitutions().map { SubstitutionRef(it.fromMovementKey, it.toMovementKey, it.priority) },
                limitations = appliedLimitations(settings),
                preset = ScalingPresetMemory.preset(gym.gym.id, settings.scalingPresetByGym),
                storedLoadBias = workout.workout.loadBiasValue,
            )
        }
        val ratios = mutableListOf<Double>()
        if (!skipHasNoLoads(result.id)) {
            dao.slotResultsFor(result.id).forEach { logged ->
                val loggedLoad = loggedLoadPounds(logged) ?: return@forEach
                val plan = adapted.firstOrNull { it.position == logged.position } ?: return@forEach
                if (parseLoadPounds(plan.prescription) == null) return@forEach
                val planned = parseLoadPounds(plan.prescription) ?: return@forEach
                if (planned <= 0) return@forEach
                ratios += loggedLoad / planned
            }
        }
        val updated = result.copy(
            plannedMinutes = workout.workout.estimatedMinutes,
            timeFit = WorkoutScaler.timeFit(workout.workout.estimatedMinutes, result.durationSeconds).key,
            loadFit = WorkoutScaler.loadFit(ratios).key,
        )
        dao.updateResult(updated)
        return updated
    }

    private suspend fun skipHasNoLoads(resultId: String): Boolean =
        dao.slotResultsFor(resultId).isEmpty()

    /** Top completed set when set rows exist, otherwise the load in the summary text. */
    private suspend fun loggedLoadPounds(slot: SlotResultEntity): Double? {
        val completed = setLogDao.setsFor(slot.id).filter { it.isCompleted }.mapNotNull { it.toEntry().loadPounds }
        return completed.maxOrNull() ?: parseLoadPounds(slot.loadText)
    }

    private fun parseLoadPounds(text: String): Double? {
        val match = Regex("""(\d+(?:\.\d+)?)\s*(lb|lbs|kg|kgs|#)\b""", RegexOption.IGNORE_CASE).find(text.trim())
            ?: return null
        val value = match.groupValues[1].toDoubleOrNull() ?: return null
        val unit = match.groupValues[2].lowercase()
        return if (unit.startsWith("kg")) value * 2.2046226218 else value
    }

    suspend fun previewGenerate(): GeneratePreview {
        ensureCurrentWeek()
        val ctx = generatorContext()
        val days = mutableListOf<GenerateDayOutcome>()
        var refresh = 0
        var keep = 0
        var insert = 0
        val labels = listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
        for (offset in 0 until 7) {
            val day = ctx.weekStart.plusDays(offset.toLong())
            val existing = workoutOn(day)
            val methodology = if (existing?.workout?.methodologySourceValue == MethodologySource.OVERRIDE && existing.workout.isCompleted.not()) {
                existing.workout.methodology
            } else {
                ctx.methodology
            }
            val plan = WeekPlanBlueprints.dayPlan(
                methodology = methodology,
                offset = offset,
                inventory = ctx.inventory,
                profile = ctx.profile,
                recentKeys = ctx.recentKeys,
                movements = ctx.movements,
                fitness = ctx.fitness,
                timeBias = ctx.defaultTimeBias,
                trainingDaysPerWeek = ctx.trainingDaysPerWeek,
                limitations = ctx.limitations,
            )
            when {
                existing?.workout?.isCompleted == true -> {
                    keep++
                    days += GenerateDayOutcome(labels[offset], existing.workout.title, "Completed — left alone (results stay)")
                }
                existing != null -> {
                    refresh++
                    val detail = if (plan.isRest) {
                        "Refresh incomplete → Rest · ${methodology.label}"
                    } else {
                        "Refresh incomplete → ${plan.slots.size} slots · ${methodology.label}"
                    }
                    days += GenerateDayOutcome(labels[offset], plan.title, detail)
                }
                else -> {
                    insert++
                    val detail = if (plan.isRest) "Insert Rest · ${methodology.label}" else "Insert ${plan.slots.size} slots · ${methodology.label}"
                    days += GenerateDayOutcome(labels[offset], plan.title, detail)
                }
            }
        }
        val notes = mutableListOf(
            "Prescribed from Settings ${ctx.methodology.label} and fitness ${ctx.fitness.label}, with per-day methodology overrides kept. Adaptation still happens on Today for ${ctx.gymName ?: "active gym"}.",
        )
        if (ctx.trainingDaysPerWeek > 0) {
            notes += "Trains ${TrainingDaySchedule.clamp(ctx.trainingDaysPerWeek)} days a week from setup; the other days are Rest."
        }
        if (ctx.recentKeys.isNotEmpty()) {
            notes += "Variety bias avoids ${minOf(ctx.recentKeys.size, 8)} recently logged movements when alternatives exist."
        }
        if (ctx.gymName != null) {
            notes += "Prefers movements equipped in ${ctx.gymName} when choosing among pattern options."
        }
        return GeneratePreview(ctx.methodology.label, ctx.gymName, days, refresh, keep, insert, notes)
    }

    suspend fun generateCurrentWeek(): GenerateApplyResult {
        val ctx = generatorContext()
        val movements = dao.movements().associateBy { it.key }
        var refreshed = 0
        var inserted = 0
        var kept = 0
        for (offset in 0 until 7) {
            val day = ctx.weekStart.plusDays(offset.toLong())
            val existing = workoutOn(day)
            if (existing?.workout?.isCompleted == true) {
                kept++
                continue
            }
            val source = existing?.workout?.methodologySourceValue ?: MethodologySource.SETTINGS
            val methodology = if (source == MethodologySource.OVERRIDE) existing!!.workout.methodology else ctx.methodology
            val plan = WeekPlanBlueprints.dayPlan(
                methodology = methodology,
                offset = offset,
                inventory = ctx.inventory,
                profile = ctx.profile,
                recentKeys = ctx.recentKeys,
                movements = ctx.movements,
                fitness = ctx.fitness,
                timeBias = ctx.defaultTimeBias,
                trainingDaysPerWeek = ctx.trainingDaysPerWeek,
                limitations = ctx.limitations,
            )
            if (existing != null) {
                deleteWorkout(existing.workout.id)
                refreshed++
            } else {
                inserted++
            }
            insertPlan(plan, day, methodology.key, ctx.fitness, movements, source, ctx.defaultTimeBias)
        }
        return GenerateApplyResult(refreshed, inserted, kept, ctx.methodology.label, ctx.gymName)
    }

    private suspend fun fillMissingDays() {
        val ctx = generatorContext()
        val movements = dao.movements().associateBy { it.key }
        for (offset in 0 until 7) {
            val day = ctx.weekStart.plusDays(offset.toLong())
            if (workoutOn(day) != null) continue
            val plan = WeekPlanBlueprints.dayPlan(
                methodology = ctx.methodology,
                offset = offset,
                inventory = ctx.inventory,
                profile = ctx.profile,
                recentKeys = ctx.recentKeys,
                movements = ctx.movements,
                fitness = ctx.fitness,
                timeBias = ctx.defaultTimeBias,
                trainingDaysPerWeek = ctx.trainingDaysPerWeek,
                limitations = ctx.limitations,
            )
            insertPlan(plan, day, ctx.methodology.key, ctx.fitness, movements, timeBias = ctx.defaultTimeBias)
        }
    }

    fun parseCoachImport(raw: String): CoachImportDocument = CoachImportParser.parse(raw)

    suspend fun previewImport(document: CoachImportDocument, policy: ConflictPolicy): ImportPreview {
        val movementKeys = dao.movements().map { it.key }.toSet()
        val existingWorkouts = workoutSnapshots()
        val existingGyms = dao.gyms()
        val items = mutableListOf<ImportPreviewItem>()
        val warnings = mutableListOf<String>()
        var insertW = 0
        var replaceW = 0
        var skipW = 0
        var insertG = 0
        var replaceG = 0
        var skipG = 0

        document.workouts.forEachIndexed { index, workout ->
            val date = parseDay(workout.scheduledDate)
            val match = findWorkoutConflict(workout, date, existingWorkouts)
            val unknown = workout.slots.map { it.movementKey }.filter { !movementKeys.contains(it) }
            if (unknown.isNotEmpty()) {
                val message = "Workout “${workout.title}” has unknown movement keys: ${unknown.joinToString(", ")}. Names/patterns from the file will be used when possible."
                warnings += message
                items += ImportPreviewItem("warn-w-$index", workout.title, message, "warning")
            }
            val dayLabel = Dates.formatDay(date)
            if (match != null) {
                val completedNote = if (match.workout.isCompleted) " (completed locally)" else ""
                if (policy == ConflictPolicy.SKIP) {
                    skipW++
                    items += ImportPreviewItem("w-$index", workout.title, "Skip — local session on $dayLabel$completedNote", "skip")
                } else {
                    replaceW++
                    items += ImportPreviewItem("w-$index", workout.title, "Replace local session on $dayLabel$completedNote", "replace")
                }
            } else {
                insertW++
                items += ImportPreviewItem("w-$index", workout.title, "Insert · $dayLabel · ${workout.slots.size} slots", "insert")
            }
        }

        document.gyms.forEachIndexed { index, gym ->
            if (gym.templateKey != null && GymTemplateKey.from(gym.templateKey) == null) {
                val message = "Gym “${gym.name}” has unknown templateKey “${gym.templateKey}” — will use equipment list or bodyweight-only fallback."
                warnings += message
                items += ImportPreviewItem("warn-g-$index", gym.name, message, "warning")
            }
            val match = findGymConflict(gym, existingGyms)
            if (match != null) {
                if (policy == ConflictPolicy.SKIP) {
                    skipG++
                    items += ImportPreviewItem("g-$index", gym.name, "Skip — local gym “${match.name}”", "skip")
                } else {
                    replaceG++
                    items += ImportPreviewItem("g-$index", gym.name, "Replace local gym “${match.name}”", "replace")
                }
            } else {
                insertG++
                items += ImportPreviewItem("g-$index", gym.name, "Insert gym profile", "insert")
            }
        }

        if (document.workouts.isEmpty() && document.gyms.isEmpty()) {
            warnings += "Document contains no workouts or gyms."
        }
        return ImportPreview(document, items, warnings, insertW, replaceW, skipW, insertG, replaceG, skipG)
    }

    suspend fun applyImport(document: CoachImportDocument, policy: ConflictPolicy): ImportApplyResult {
        val movements = dao.movements().associateBy { it.key }
        var insertedW = 0
        var replacedW = 0
        var skippedW = 0
        var insertedG = 0
        var replacedG = 0
        var skippedG = 0
        val warnings = mutableListOf<String>()

        document.gyms.forEach { gym ->
            val match = findGymConflict(gym, dao.gyms())
            if (match != null) {
                if (policy == ConflictPolicy.SKIP) skippedG++
                else {
                    replaceGym(match, gym)
                    replacedG++
                }
            } else {
                insertGym(gym)
                insertedG++
            }
        }

        document.workouts.forEach { workout ->
            val day = parseDay(workout.scheduledDate)
            val match = findWorkoutConflict(workout, day, workoutSnapshots())
            if (match != null) {
                if (policy == ConflictPolicy.SKIP) skippedW++
                else {
                    deleteWorkout(match.workout.id)
                    insertImportedWorkout(workout, day, movements, warnings)
                    replacedW++
                }
            } else {
                insertImportedWorkout(workout, day, movements, warnings)
                insertedW++
            }
        }
        return ImportApplyResult(insertedW, replacedW, skippedW, insertedG, replacedG, skippedG, warnings)
    }

    suspend fun workoutSnapshot(id: String): WorkoutSnapshot? {
        val workout = dao.workout(id) ?: return null
        return WorkoutSnapshot(workout, dao.slotsFor(id))
    }

    private suspend fun workoutSnapshots(): List<WorkoutSnapshot> {
        val slots = dao.allSlots().groupBy { it.workoutId }
        return dao.workouts().map { WorkoutSnapshot(it, slots[it.id].orEmpty()) }
    }

    private suspend fun workoutOn(day: LocalDate): WorkoutSnapshot? {
        val start = Dates.startOfDayMillis(day)
        val end = Dates.startOfDayMillis(day.plusDays(1))
        val workout = dao.workoutOn(start, end) ?: return null
        return WorkoutSnapshot(workout, dao.slotsFor(workout.id))
    }

    private suspend fun insertSession(
        spec: SessionSpec,
        day: LocalDate,
        methodologyKey: String,
        fitness: FitnessLevel,
        movements: Map<String, MovementEntity>,
        source: MethodologySource = MethodologySource.SETTINGS,
        timeBias: TimeBias = TimeBias.PLANNED,
        loadBias: LoadBias = LoadBias.PRESCRIBED,
    ) {
        val gym = activeGym(requireSettings(), gymSnapshots())
        val profile = gym?.profile() ?: GymInventoryProfile.EMPTY
        val scaledSlots = spec.slots.map { slot ->
            val movement = movements[slot.movementKey]
            val fitnessText = WorkoutScaler.applyFitness(slot.prescription, fitness)
            val stamped = PrescriptionTuning.apply(
                fitnessText,
                movement?.equipmentList().orEmpty(),
                profile,
                fitness,
            )
            SlotSpec(slot.movementKey, WorkoutScaler.applyTimeBias(stamped, timeBias), stamped)
        }
        val baseMinutes = WorkoutScaler.scaleMinutes(spec.estimatedMinutes, fitness)
        insertPlan(
            DayPlan(spec.title, WorkoutScaler.applyTimeBias(baseMinutes, timeBias), scaledSlots, spec.estimatedMinutes),
            day,
            methodologyKey,
            fitness,
            movements,
            source,
            timeBias,
            loadBias,
            alreadyScaled = true,
        )
    }

    private suspend fun insertPlan(
        plan: DayPlan,
        day: LocalDate,
        methodologyKey: String,
        fitness: FitnessLevel,
        movements: Map<String, MovementEntity>,
        source: MethodologySource = MethodologySource.SETTINGS,
        timeBias: TimeBias = TimeBias.PLANNED,
        loadBias: LoadBias = LoadBias.PRESCRIBED,
        alreadyScaled: Boolean = false,
    ) {
        val baseMinutes = if (alreadyScaled) {
            WorkoutScaler.scaleMinutes(plan.blueprintMinutes, fitness)
        } else {
            WorkoutScaler.scaleMinutes(plan.blueprintMinutes, fitness)
        }
        val workout = WorkoutEntity(
            id = UUID.randomUUID().toString(),
            title = plan.title,
            scheduledDate = Dates.startOfDayMillis(day),
            estimatedMinutes = plan.estimatedMinutes,
            methodologyKey = methodologyKey,
            methodologySource = source.key,
            timeBias = timeBias.key,
            loadBias = loadBias.key,
            baseEstimatedMinutes = if (plan.estimatedMinutes == 0) 0 else baseMinutes,
            fitnessLevelKey = fitness.key,
        )
        dao.upsertWorkout(workout)
        dao.insertSlots(
            plan.slots.mapIndexedNotNull { index, slot ->
                val movement = movements[slot.movementKey] ?: return@mapIndexedNotNull null
                WorkoutSlotEntity(
                    id = UUID.randomUUID().toString(),
                    workoutId = workout.id,
                    position = index + 1,
                    movementKey = movement.key,
                    movementName = movement.name,
                    pattern = movement.pattern,
                    prescription = slot.prescription,
                    basePrescription = slot.basePrescription.ifBlank { slot.prescription },
                )
            },
        )
    }

    private suspend fun retuneTodayIfNeeded(
        existing: WorkoutSnapshot,
        settings: UserSettingsEntity,
        movements: Map<String, MovementEntity>,
    ) {
        if (existing.workout.isCompleted || existing.workout.startedAt != null) return
        val followsSettings = existing.workout.methodologySourceValue == MethodologySource.SETTINGS
        val methodologyChanged = followsSettings && existing.workout.methodologyKey != settings.methodologyKey
        val fitnessChanged = existing.workout.fitnessLevelKey != settings.fitnessLevelKey
        if (!methodologyChanged && !fitnessChanged) return
        val keepScale = fitnessChanged && !methodologyChanged
        val timeBias = if (keepScale) existing.workout.timeBiasValue else settings.defaultTimeBiasValue
        val loadBias = if (keepScale) existing.workout.loadBiasValue else LoadBias.PRESCRIBED
        val methodology = if (followsSettings) settings.methodology else existing.workout.methodology
        val source = existing.workout.methodologySourceValue
        val takenThisSession = existing.workout.unavailableEquipmentJson
        val warmUpJson = existing.workout.warmUpJson
        deleteWorkout(existing.workout.id)
        if (source == MethodologySource.SETTINGS && settings.trainingDaysPerWeek == 0) {
            insertSession(
                TodaySessionSpecs.spec(methodology),
                Dates.today(),
                methodology.key,
                settings.fitnessLevel,
                movements,
                source,
                timeBias,
                loadBias,
            )
        } else {
            val ctx = generatorContext()
            val plan = WeekPlanBlueprints.dayPlan(
                methodology = methodology,
                offset = Dates.dayIndexMonday(),
                inventory = ctx.inventory,
                profile = ctx.profile,
                recentKeys = ctx.recentKeys,
                movements = ctx.movements,
                fitness = settings.fitnessLevel,
                timeBias = timeBias,
                trainingDaysPerWeek = ctx.trainingDaysPerWeek,
                limitations = ctx.limitations,
            )
            insertPlan(plan, Dates.today(), methodology.key, settings.fitnessLevel, movements, source, timeBias, loadBias)
        }
        carryTakenEquipment(Dates.today(), takenThisSession)
        carryWarmUp(Dates.today(), warmUpJson)
    }

    /** A rebuilt day keeps the session's taken equipment; the overlay belongs to the day, not the slot list. */
    private suspend fun carryTakenEquipment(day: LocalDate, unavailableJson: String) {
        if (WorkoutEntity.decodeKeys(unavailableJson).isEmpty()) return
        val rebuilt = workoutOn(day)?.workout ?: return
        dao.updateWorkout(rebuilt.copy(unavailableEquipmentJson = unavailableJson))
    }

    private suspend fun carryWarmUp(day: LocalDate, warmUpJson: String?) {
        if (warmUpJson.isNullOrBlank()) return
        val rebuilt = workoutOn(day)?.workout ?: return
        dao.updateWorkout(rebuilt.copy(warmUpJson = warmUpJson))
    }

    suspend fun saveWarmUp(workoutId: String, json: String?) {
        val workout = dao.workout(workoutId) ?: return
        if (workout.isCompleted) return
        dao.updateWorkout(workout.copy(warmUpJson = json))
    }

    private suspend fun deleteWorkout(id: String) {
        dao.deleteSlots(id)
        dao.deleteWorkout(id)
    }

    private fun makeGym(name: String, template: GymTemplateKey, isDefault: Boolean): GymSnapshot {
        val gym = GymEntity(
            id = UUID.randomUUID().toString(),
            name = name,
            templateKey = template.key,
            isDefault = isDefault,
        )
        val equipment = template.equipmentKeys.map { key ->
            GymEquipmentEntity(
                id = UUID.randomUUID().toString(),
                gymId = gym.id,
                equipmentKey = key,
                quantity = 1,
                enabled = true,
            ).withDefaultsIfNeeded()
        }
        return GymSnapshot(gym, equipment)
    }

    private suspend fun requireSettings(): UserSettingsEntity {
        return dao.settings() ?: UserSettingsEntity().also { dao.upsertSettings(it) }
    }

    private fun activeGym(settings: UserSettingsEntity, gyms: List<GymSnapshot>): GymSnapshot? {
        settings.activeGymId?.let { id -> gyms.firstOrNull { it.gym.id == id } }?.let { return it }
        return gyms.firstOrNull { it.gym.isDefault } ?: gyms.firstOrNull()
    }

    private suspend fun generatorContext(): GeneratorContext {
        val settings = requireSettings()
        val gyms = gymSnapshots()
        val active = activeGym(settings, gyms)
        active?.equipment?.filter { it.enabled }?.forEach { row ->
            val updated = row.withDefaultsIfNeeded()
            if (updated != row) dao.updateGymEquipment(updated)
        }
        val refreshed = active?.let { gymSnapshot(it.gym.id) }
        val profile = refreshed?.profile() ?: GymInventoryProfile.EMPTY
        val movements = dao.movements().map { it.toRef() }
        val today = Dates.today()
        val cutoff = Dates.startOfDayMillis(today.minusDays(21))
        val recentResults = dao.results().filter { it.loggedAt >= cutoff }.sortedByDescending { it.loggedAt }.take(12)
        val recentKeys = mutableSetOf<String>()
        recentResults.forEach { result ->
            dao.slotResultsFor(result.id).forEach { recentKeys += it.movementKey }
        }
        return GeneratorContext(
            methodology = settings.methodology,
            fitness = settings.fitnessLevel,
            trainingDaysPerWeek = settings.trainingDaysPerWeek,
            defaultTimeBias = settings.defaultTimeBiasValue,
            gymName = refreshed?.gym?.name,
            inventory = profile.enabledKeys,
            profile = profile,
            movements = movements,
            recentKeys = recentKeys,
            weekStart = Dates.mondayStart(today),
            limitations = appliedLimitations(settings),
        )
    }

    private data class GeneratorContext(
        val methodology: TrainingMethodology,
        val fitness: FitnessLevel,
        val trainingDaysPerWeek: Int,
        val defaultTimeBias: TimeBias,
        val gymName: String?,
        val inventory: Set<String>,
        val profile: GymInventoryProfile,
        val movements: List<MovementRef>,
        val recentKeys: Set<String>,
        val weekStart: LocalDate,
        val limitations: Set<com.sweatbuddy.app.domain.LimitationFlag>,
    )

    private fun findWorkoutConflict(
        incoming: CoachImportWorkout,
        day: LocalDate,
        existing: List<WorkoutSnapshot>,
    ): WorkoutSnapshot? {
        incoming.id?.let { id -> existing.firstOrNull { it.workout.id == id }?.let { return it } }
        val start = Dates.startOfDayMillis(day)
        return existing.firstOrNull { it.workout.scheduledDate == start }
    }

    private fun findGymConflict(incoming: CoachImportGym, existing: List<GymEntity>): GymEntity? {
        incoming.id?.let { id -> existing.firstOrNull { it.id == id }?.let { return it } }
        val name = incoming.name.trim()
        return existing.firstOrNull { it.name.trim().equals(name, ignoreCase = true) }
    }

    private suspend fun insertImportedWorkout(
        incoming: CoachImportWorkout,
        day: LocalDate,
        movements: Map<String, MovementEntity>,
        warnings: MutableList<String>,
    ) {
        val methodology = TrainingMethodology.from(incoming.methodologyKey)
        val settings = requireSettings()
        val source = if (settings.methodologyKey == methodology.key) MethodologySource.SETTINGS else MethodologySource.OVERRIDE
        val workout = WorkoutEntity(
            id = incoming.id ?: UUID.randomUUID().toString(),
            title = incoming.title,
            scheduledDate = Dates.startOfDayMillis(day),
            estimatedMinutes = maxOf(incoming.estimatedMinutes, 1),
            methodologyKey = methodology.key,
            methodologySource = source.key,
            baseEstimatedMinutes = maxOf(incoming.estimatedMinutes, 1),
            fitnessLevelKey = settings.fitnessLevelKey,
        )
        dao.upsertWorkout(workout)
        val ordered = incoming.slots.mapIndexed { offset, slot ->
            (slot.position ?: (offset + 1)) to slot
        }.sortedBy { it.first }
        val rows = mutableListOf<WorkoutSlotEntity>()
        ordered.forEachIndexed { offset, (position, slot) ->
            val catalog = movements[slot.movementKey]
            val fileName = slot.movementName?.trim()?.takeIf { it.isNotEmpty() }
            when {
                catalog != null -> rows += WorkoutSlotEntity(
                    id = slot.id ?: UUID.randomUUID().toString(),
                    workoutId = workout.id,
                    position = position,
                    movementKey = catalog.key,
                    movementName = fileName ?: catalog.name,
                    pattern = MovementPattern.from(slot.pattern ?: catalog.pattern).key,
                    prescription = slot.prescription,
                    basePrescription = slot.prescription,
                    notes = slot.notes.orEmpty(),
                )
                fileName != null -> {
                    rows += WorkoutSlotEntity(
                        id = slot.id ?: UUID.randomUUID().toString(),
                        workoutId = workout.id,
                        position = position,
                        movementKey = slot.movementKey,
                        movementName = fileName,
                        pattern = MovementPattern.from(slot.pattern).key,
                        prescription = slot.prescription,
                        basePrescription = slot.prescription,
                        notes = slot.notes.orEmpty(),
                    )
                    warnings += "Used file metadata for unknown movement “${slot.movementKey}” in “${incoming.title}”."
                }
                else -> warnings += "Skipped slot $position in “${incoming.title}” — unknown movementKey “${slot.movementKey}” and no movementName."
            }
            offset
        }
        dao.insertSlots(rows)
    }

    private suspend fun insertGym(incoming: CoachImportGym) {
        val snapshot = buildGym(incoming)
        dao.upsertGym(snapshot.gym)
        dao.upsertGymEquipment(snapshot.equipment)
        if (incoming.isDefault == true) setDefaultGym(snapshot.gym.id)
    }

    private suspend fun replaceGym(existing: GymEntity, incoming: CoachImportGym) {
        dao.updateGym(
            existing.copy(
                name = incoming.name,
                templateKey = incoming.templateKey ?: existing.templateKey,
                updatedAt = now(),
            ),
        )
        dao.deleteEquipmentForGym(existing.id)
        val equipment = incoming.equipment
        if (!equipment.isNullOrEmpty()) {
            dao.upsertGymEquipment(equipment.map { equipmentRow(existing.id, it) })
        } else {
            val template = GymTemplateKey.from(incoming.templateKey)
            if (template != null) {
                dao.upsertGymEquipment(
                    template.equipmentKeys.map { key ->
                        GymEquipmentEntity(
                            id = UUID.randomUUID().toString(),
                            gymId = existing.id,
                            equipmentKey = key,
                            enabled = true,
                        ).withDefaultsIfNeeded()
                    },
                )
                dao.updateGym(existing.copy(name = incoming.name, templateKey = template.key, updatedAt = now()))
            }
        }
        if (incoming.isDefault == true) setDefaultGym(existing.id)
    }

    private fun buildGym(incoming: CoachImportGym): GymSnapshot {
        val gymId = incoming.id ?: UUID.randomUUID().toString()
        val equipment = incoming.equipment
        if (!equipment.isNullOrEmpty()) {
            val gym = GymEntity(id = gymId, name = incoming.name, templateKey = incoming.templateKey)
            return GymSnapshot(gym, equipment.map { equipmentRow(gymId, it) })
        }
        val template = GymTemplateKey.from(incoming.templateKey) ?: GymTemplateKey.BODYWEIGHT_ONLY
        val gym = GymEntity(id = gymId, name = incoming.name, templateKey = template.key)
        val rows = template.equipmentKeys.map { key ->
            GymEquipmentEntity(
                id = UUID.randomUUID().toString(),
                gymId = gymId,
                equipmentKey = key,
                enabled = true,
            ).withDefaultsIfNeeded()
        }
        return GymSnapshot(gym, rows)
    }

    private fun equipmentRow(gymId: String, item: CoachImportEquipment): GymEquipmentEntity {
        val enabled = item.enabled ?: true
        val unit = EquipmentAttributeUnit.from(item.attributeUnit)
        val values = item.attributeValues.orEmpty()
        var row = GymEquipmentEntity(
            id = UUID.randomUUID().toString(),
            gymId = gymId,
            equipmentKey = item.equipmentKey,
            quantity = maxOf(item.quantity ?: 1, 0),
            enabled = enabled,
            attributeUnit = (unit ?: EquipmentAttributeDefaults.unit(item.equipmentKey)).raw,
            attributeValuesJson = GymEquipmentEntity.encodeValues(values),
        )
        if (enabled) {
            row = row.withDefaultsIfNeeded()
            if (values.isNotEmpty()) row = row.copy(attributeValuesJson = GymEquipmentEntity.encodeValues(values))
            if (unit != null) row = row.copy(attributeUnit = unit.raw)
        }
        return row
    }

    private fun parseDay(raw: String): LocalDate = try {
        Dates.parseDay(raw)
    } catch (_: Exception) {
        throw CoachImportException("Bad scheduledDate “$raw”. Use yyyy-MM-dd.")
    }

    private fun passthrough(slot: WorkoutSlotEntity) = AdaptedSlot(
        position = slot.position,
        prescription = slot.prescription,
        originalMovementKey = slot.movementKey,
        originalMovementName = slot.movementName,
        renderedMovementKey = slot.movementKey,
        renderedMovementName = slot.movementName,
        pattern = slot.pattern,
    )

    private fun now(): Long = System.currentTimeMillis()
}

private fun WorkoutSlotEntity.toRef() = SlotRef(position, movementKey, movementName, pattern, prescription)

private fun MovementEntity.toRef() = MovementRef(key, name, pattern, equipmentList())
