package com.sweatbuddy.app.data

import com.sweatbuddy.app.domain.AdaptedSlot
import com.sweatbuddy.app.domain.AdaptationEngine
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
import com.sweatbuddy.app.domain.SessionSpec
import com.sweatbuddy.app.domain.SlotRef
import com.sweatbuddy.app.domain.SubstitutionRef
import com.sweatbuddy.app.domain.TodaySessionSpecs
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

data class SlotDraft(
    val id: String,
    val position: Int,
    val movementKey: String,
    val movementName: String,
    val pattern: String,
    val loadText: String,
    val notes: String,
)

class TrainingRepository(
    private val db: AppDatabase,
    private val health: HealthConnectService,
) {
    private val dao = db.dao()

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

    suspend fun ensureCurrentWeek() {
        val settings = requireSettings()
        val methodology = settings.methodology
        val today = Dates.today()
        val weekStart = Dates.mondayStart(today)
        val movements = dao.movements().associateBy { it.key }
        for (offset in 0 until 7) {
            val day = weekStart.plusDays(offset.toLong())
            val existing = workoutOn(day)
            if (day == today) {
                val spec = TodaySessionSpecs.spec(methodology)
                if (existing != null) {
                    if (!existing.workout.isCompleted && existing.workout.methodologyKey != methodology.key) {
                        deleteWorkout(existing.workout.id)
                        insertSession(spec, day, methodology.key, movements)
                    }
                } else {
                    insertSession(spec, day, methodology.key, movements)
                }
                continue
            }
            if (existing != null) continue
            insertSession(WeekTemplate.days[offset], day, methodology.key, movements)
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
            AdaptationEngine.render(
                slots = workout.orderedSlots.map { it.toRef() },
                profile = active.profile(),
                movements = dao.movements().map { it.toRef() },
                substitutions = dao.substitutions().map {
                    SubstitutionRef(it.fromMovementKey, it.toMovementKey, it.priority)
                },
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

    suspend fun setHealthSync(enabled: Boolean) {
        val settings = requireSettings()
        dao.upsertSettings(settings.copy(healthSyncEnabled = enabled, updatedAt = now()))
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

    suspend fun logDrafts(workoutId: String): List<SlotDraft> {
        val workout = workoutSnapshot(workoutId) ?: return emptyList()
        val gym = activeGym(requireSettings(), gymSnapshots())
        val profile = gym?.profile() ?: GymInventoryProfile.EMPTY
        val movements = dao.movements().associateBy { it.key }
        return workout.orderedSlots.map { slot ->
            val suggestion = suggestedEntry(slot, profile, movements)
            SlotDraft(
                id = slot.id,
                position = slot.position,
                movementKey = slot.movementKey,
                movementName = slot.movementName,
                pattern = slot.pattern,
                loadText = suggestion.first,
                notes = suggestion.second,
            )
        }
    }

    suspend fun completeSession(
        workoutId: String,
        score: Int,
        skipDetails: Boolean,
        drafts: List<SlotDraft>,
    ): Pair<SessionResultEntity, String?> {
        val workout = dao.workout(workoutId) ?: error("Workout missing")
        val completedAt = now()
        dao.updateWorkout(workout.copy(isCompleted = true, completedAt = completedAt))
        val gymId = activeGym(requireSettings(), gymSnapshots())?.gym?.id
        val result = SessionResultEntity(
            id = UUID.randomUUID().toString(),
            workoutId = workout.id,
            score = maxOf(score, 0),
            loggedAt = completedAt,
            gymId = gymId,
        )
        dao.upsertResult(result)
        if (!skipDetails) {
            dao.insertSlotResults(
                drafts.map { draft ->
                    SlotResultEntity(
                        id = UUID.randomUUID().toString(),
                        sessionResultId = result.id,
                        position = draft.position,
                        movementKey = draft.movementKey,
                        movementName = draft.movementName,
                        pattern = draft.pattern,
                        loadText = draft.loadText.trim(),
                        notes = draft.notes.trim(),
                    )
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
        val stored = dao.result(result.id) ?: result
        return stored to healthError
    }

    suspend fun previewGenerate(): GeneratePreview {
        ensureCurrentWeek()
        val ctx = generatorContext()
        val plans = WeekPlanBlueprints.plans(
            methodology = ctx.methodology,
            inventory = ctx.inventory,
            profile = ctx.profile,
            recentKeys = ctx.recentKeys,
            movements = ctx.movements,
        )
        val days = mutableListOf<GenerateDayOutcome>()
        var refresh = 0
        var keep = 0
        var insert = 0
        val labels = listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
        for (offset in 0 until 7) {
            val day = ctx.weekStart.plusDays(offset.toLong())
            val plan = plans[offset]
            val existing = workoutOn(day)
            when {
                existing?.workout?.isCompleted == true -> {
                    keep++
                    days += GenerateDayOutcome(labels[offset], existing.workout.title, "Completed — left alone (results stay)")
                }
                existing != null -> {
                    refresh++
                    val detail = if (plan.isRest) "Refresh incomplete → Rest" else "Refresh incomplete → ${plan.slots.size} slots"
                    days += GenerateDayOutcome(labels[offset], plan.title, detail)
                }
                else -> {
                    insert++
                    val detail = if (plan.isRest) "Insert Rest" else "Insert ${plan.slots.size} slots"
                    days += GenerateDayOutcome(labels[offset], plan.title, detail)
                }
            }
        }
        val notes = mutableListOf(
            "Prescribed for ${ctx.methodology.label}; adaptation still adapts on Today for ${ctx.gymName ?: "active gym"}.",
        )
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
        val plans = WeekPlanBlueprints.plans(
            methodology = ctx.methodology,
            inventory = ctx.inventory,
            profile = ctx.profile,
            recentKeys = ctx.recentKeys,
            movements = ctx.movements,
        )
        val movements = dao.movements().associateBy { it.key }
        var refreshed = 0
        var inserted = 0
        var kept = 0
        for (offset in 0 until 7) {
            val day = ctx.weekStart.plusDays(offset.toLong())
            val plan = plans[offset]
            val existing = workoutOn(day)
            if (existing?.workout?.isCompleted == true) {
                kept++
                continue
            }
            if (existing != null) {
                deleteWorkout(existing.workout.id)
                refreshed++
            } else {
                inserted++
            }
            insertPlan(plan, day, ctx.methodology.key, movements)
        }
        return GenerateApplyResult(refreshed, inserted, kept, ctx.methodology.label, ctx.gymName)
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
        movements: Map<String, MovementEntity>,
    ) {
        insertPlan(DayPlan(spec.title, spec.estimatedMinutes, spec.slots), day, methodologyKey, movements)
    }

    private suspend fun insertPlan(
        plan: DayPlan,
        day: LocalDate,
        methodologyKey: String,
        movements: Map<String, MovementEntity>,
    ) {
        val workout = WorkoutEntity(
            id = UUID.randomUUID().toString(),
            title = plan.title,
            scheduledDate = Dates.startOfDayMillis(day),
            estimatedMinutes = plan.estimatedMinutes,
            methodologyKey = methodologyKey,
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
                )
            },
        )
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
            gymName = refreshed?.gym?.name,
            inventory = profile.enabledKeys,
            profile = profile,
            movements = movements,
            recentKeys = recentKeys,
            weekStart = Dates.mondayStart(today),
        )
    }

    private data class GeneratorContext(
        val methodology: TrainingMethodology,
        val gymName: String?,
        val inventory: Set<String>,
        val profile: GymInventoryProfile,
        val movements: List<MovementRef>,
        val recentKeys: Set<String>,
        val weekStart: LocalDate,
    )

    private fun suggestedEntry(
        slot: WorkoutSlotEntity,
        profile: GymInventoryProfile,
        movements: Map<String, MovementEntity>,
    ): Pair<String, String> {
        val keys = movements[slot.movementKey]?.equipmentList().orEmpty()
        val tuned = PrescriptionTuning.apply(slot.prescription, keys, profile)
        if (tuned != slot.prescription) return tuned to ""
        attributeHint(slot.movementKey, profile)?.let { return it to "" }
        return when (slot.movementKey) {
            "back_squat" -> "225 lb" to "RPE 8 · clean depth"
            "romanian_deadlift" -> "185 lb" to "solid"
            "strict_press" -> "115 lb" to "last set hard"
            "row" -> "3:42" to "strong pace"
            else -> slot.prescription to ""
        }
    }

    private fun attributeHint(movementKey: String, profile: GymInventoryProfile): String? {
        val keys = when (movementKey) {
            "goblet_squat", "dumbbell_thruster", "dumbbell_press", "dumbbell_row" -> listOf("dumbbells")
            "kettlebell_swing" -> listOf("kettlebells")
            "wall_ball" -> listOf("wall_ball")
            "box_jump", "box_squat" -> listOf("box")
            else -> emptyList()
        }
        val key = keys.firstOrNull { profile.hasDetailedAttributes(it) } ?: return null
        val preferred = profile.preferredValue(key) ?: return null
        return "${EquipmentAttributeDefaults.formatValue(preferred)} ${profile.unit(key).shortLabel}"
    }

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
        val workout = WorkoutEntity(
            id = incoming.id ?: UUID.randomUUID().toString(),
            title = incoming.title,
            scheduledDate = Dates.startOfDayMillis(day),
            estimatedMinutes = maxOf(incoming.estimatedMinutes, 1),
            methodologyKey = methodology.key,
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
