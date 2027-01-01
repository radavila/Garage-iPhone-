package com.sweatbuddy.app.domain

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

@Serializable
data class WarmUpItem(
    val id: String,
    val key: String,
    val name: String,
    val prescription: String,
    val durationSeconds: Int,
    val done: Boolean = false,
)

enum class WarmUpStatus(val key: String) {
    NONE("none"),
    PARTIAL("partial"),
    COMPLETED("completed"),
    SKIPPED("skipped");

    val historyLine: String
        get() = when (this) {
            NONE -> "Warm-up not started"
            PARTIAL -> "Warm-up partly done"
            COMPLETED -> "Warm-up completed"
            SKIPPED -> "Warm-up skipped"
        }

    val isOpen: Boolean get() = this == NONE || this == PARTIAL

    companion object {
        fun from(key: String?): WarmUpStatus = entries.firstOrNull { it.key == key } ?: NONE
    }
}

@Serializable
data class WarmUpLog(
    val version: Int = 1,
    val status: String,
    val items: List<WarmUpItem>,
    val estimatedSeconds: Int,
    val fingerprint: String,
) {
    val statusValue: WarmUpStatus get() = WarmUpStatus.from(status)
    val estimatedMinutes: Int get() = kotlin.math.round(estimatedSeconds / 60.0).toInt().coerceIn(5, 8)
    val doneCount: Int get() = items.count { it.done }
    val isOpen: Boolean get() = statusValue.isOpen

    fun encode(): String = json.encodeToString(serializer(), this)

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        fun decode(text: String?): WarmUpLog? {
            if (text.isNullOrBlank()) return null
            return try {
                json.decodeFromString(serializer(), text)
            } catch (_: Exception) {
                null
            }
        }
    }
}

/** Collapsed-or-expanded defaults for the warm-up card. Persistence and skip rules stay in the store. */
object WarmUpCardPresentation {
    fun startsExpanded(log: WarmUpLog): Boolean = log.doneCount > 0

    fun collapsedSubtitle(log: WarmUpLog): String {
        val pieces = if (log.items.size == 1) "1 piece" else "${log.items.size} pieces"
        return "$pieces · ~${log.estimatedMinutes} min"
    }

    fun progressLabel(log: WarmUpLog): String = "${log.doneCount}/${log.items.size}"
}

/** Same tables as iPhone `WarmUpGenerator`. */
object WarmUpGenerator {
    const val MIN_SECONDS = 300
    const val MAX_SECONDS = 480

    data class Input(
        val patterns: List<String>,
        val equipment: Set<String>,
        val limitations: Set<LimitationFlag>,
    )

    fun fingerprint(input: Input): String {
        val patterns = uniquePatterns(input.patterns).joinToString(",")
        val gear = input.equipment.sorted().joinToString(",")
        val flags = LimitationFlag.bodyAreas.filter { it in input.limitations }.joinToString(",") { it.key }
        return "$patterns|$gear|$flags"
    }

    fun generate(input: Input): WarmUpLog {
        val items = mutableListOf(item(raise()))
        uniquePatterns(input.patterns).take(4).forEach { pattern ->
            items += block(pattern, input).map(::item)
        }
        val fitted = fitDuration(dedupe(items), input)
        return WarmUpLog(
            status = WarmUpStatus.NONE.key,
            items = fitted,
            estimatedSeconds = fitted.sumOf { it.durationSeconds },
            fingerprint = fingerprint(input),
        )
    }

    fun reconcile(saved: WarmUpLog?, input: Input): WarmUpLog {
        val fresh = generate(input)
        if (saved == null || saved.fingerprint != fresh.fingerprint) return fresh
        if (saved.statusValue == WarmUpStatus.SKIPPED) return saved
        val doneKeys = saved.items.filter { it.done }.map { it.key }.toSet()
        val next = fresh.copy(items = fresh.items.map { it.copy(done = it.key in doneKeys) })
        return next.copy(status = derivedStatus(next).key)
    }

    fun toggling(log: WarmUpLog, itemId: String): WarmUpLog {
        if (log.statusValue == WarmUpStatus.SKIPPED) return log
        val items = log.items.map { if (it.id == itemId) it.copy(done = !it.done) else it }
        val next = log.copy(items = items)
        return next.copy(status = derivedStatus(next).key)
    }

    fun skipping(log: WarmUpLog): WarmUpLog = log.copy(status = WarmUpStatus.SKIPPED.key)

    fun derivedStatus(log: WarmUpLog): WarmUpStatus {
        if (log.statusValue == WarmUpStatus.SKIPPED) return WarmUpStatus.SKIPPED
        if (log.items.isEmpty()) return WarmUpStatus.NONE
        if (log.items.all { it.done }) return WarmUpStatus.COMPLETED
        if (log.items.any { it.done }) return WarmUpStatus.PARTIAL
        return WarmUpStatus.NONE
    }

    fun countsAsMissedWorkout(status: WarmUpStatus): Boolean = false

    private data class Spec(
        val key: String,
        val name: String,
        val prescription: String,
        val seconds: Int,
        val blockedBy: Set<LimitationFlag> = emptySet(),
    )

    private fun raise() = Spec("easy_march", "Easy march in place", "60 s", 60)

    private fun block(pattern: String, input: Input): List<Spec> = when (pattern) {
        "squat" -> squatBlock(input)
        "hinge" -> hingeBlock(input)
        "press" -> pressBlock(input)
        "pull" -> pullBlock(input)
        "monostructural" -> cardioBlock(input)
        "core" -> coreBlock(input)
        else -> emptyList()
    }

    private fun squatBlock(input: Input) = listOf(
        Spec("hip_openers", "Hip openers", "60 s", 75),
        squatToTarget(input),
        Spec("glute_bridge", "Glute bridge", "10 reps", 50),
    )

    private fun squatToTarget(input: Input): Spec {
        val trainAround = LimitationFlag.KNEES in input.limitations ||
            LimitationFlag.HIPS in input.limitations ||
            LimitationFlag.ANKLES in input.limitations
        if (trainAround) {
            if ("box" in input.equipment) return Spec("box_squat_target", "Box squat", "8 reps · to a box", 50)
            if ("bench" in input.equipment) return Spec("sit_to_stand", "Sit-to-stand", "8 reps · to a bench", 50)
            return Spec("glute_bridge_hold", "Glute bridge hold", "20 s", 40)
        }
        val prescription = if ("box" in input.equipment) "8 reps · to a box" else "8 reps · to a target"
        return Spec("air_squat", "Bodyweight squat", prescription, 50, setOf(LimitationFlag.KNEES, LimitationFlag.HIPS, LimitationFlag.ANKLES))
    }

    private fun hingeBlock(input: Input): List<Spec> {
        val sweep = if (LimitationFlag.LOWER_BACK in input.limitations) {
            Spec("hip_hinge_slow", "Slow hip hinge", "8 reps", 45)
        } else {
            Spec("hamstring_sweep", "Hamstring sweep", "8 each side", 45, setOf(LimitationFlag.LOWER_BACK))
        }
        return listOf(
            Spec("hip_hinge", "Bodyweight hip hinge", "10 reps", 50),
            sweep,
            Spec("glute_bridge", "Glute bridge", "10 reps", 50),
        )
    }

    private fun pressBlock(input: Input): List<Spec> {
        val pullApart = if ("bands" in input.equipment && LimitationFlag.WRISTS_ELBOWS !in input.limitations) {
            Spec("band_pull_apart", "Band pull-apart", "12 reps", 45, setOf(LimitationFlag.WRISTS_ELBOWS))
        } else {
            Spec("arm_circles", "Arm circles", "10 each way", 45)
        }
        val scap = if (LimitationFlag.WRISTS_ELBOWS in input.limitations || LimitationFlag.SHOULDERS in input.limitations) {
            Spec("shoulder_blade_squeeze", "Shoulder blade squeeze", "8 reps", 40)
        } else {
            Spec("scap_push_up", "Scapular push-up", "8 reps", 45, setOf(LimitationFlag.WRISTS_ELBOWS, LimitationFlag.SHOULDERS))
        }
        return listOf(pullApart, scap)
    }

    private fun pullBlock(input: Input): List<Spec> {
        val rows = mutableListOf<Spec>()
        if ("bands" in input.equipment && LimitationFlag.WRISTS_ELBOWS !in input.limitations) {
            rows += Spec("band_pull_apart", "Band pull-apart", "12 reps", 45, setOf(LimitationFlag.WRISTS_ELBOWS))
            rows += Spec("band_row", "Band row", "10 reps", 45)
        } else {
            rows += Spec("arm_circles", "Arm circles", "10 each way", 45)
            rows += Spec("shoulder_blade_squeeze", "Shoulder blade squeeze", "8 reps", 40)
        }
        if ("pull_up_bar" in input.equipment &&
            LimitationFlag.SHOULDERS !in input.limitations &&
            LimitationFlag.WRISTS_ELBOWS !in input.limitations &&
            LimitationFlag.NECK !in input.limitations
        ) {
            rows += Spec("scap_hang", "Scapular hang", "20 s", 40, setOf(LimitationFlag.SHOULDERS, LimitationFlag.WRISTS_ELBOWS, LimitationFlag.NECK))
        }
        return rows
    }

    private fun cardioBlock(input: Input): List<Spec> {
        val easy = when {
            "bike" in input.equipment -> Spec("easy_bike", "Easy bike", "60 s", 60)
            "rower" in input.equipment -> Spec("easy_row", "Easy row", "60 s", 60)
            LimitationFlag.ANKLES !in input.limitations -> Spec("easy_jog", "Easy jog in place", "45 s", 45, setOf(LimitationFlag.ANKLES))
            else -> Spec("easy_march", "Easy march in place", "45 s", 45)
        }
        val ankles = if (LimitationFlag.ANKLES in input.limitations) {
            Spec("hip_circles", "Hip circles", "8 each way", 45)
        } else {
            Spec("ankle_circles", "Ankle circles", "8 each way", 45, setOf(LimitationFlag.ANKLES))
        }
        return listOf(easy, ankles)
    }

    private fun coreBlock(input: Input): List<Spec> {
        val second = if (LimitationFlag.WRISTS_ELBOWS in input.limitations) {
            Spec("glute_bridge", "Glute bridge", "10 reps", 50)
        } else {
            Spec("hollow_hold", "Hollow hold", "20 s", 40, setOf(LimitationFlag.WRISTS_ELBOWS, LimitationFlag.LOWER_BACK))
        }
        return listOf(Spec("dead_bug", "Dead bug", "6 each side", 50), second)
    }

    private fun filler(input: Input): List<Spec> {
        val rows = mutableListOf(
            Spec("joint_circles", "Joint circles", "60 s", 60),
            Spec("easy_breathing", "Easy breathing", "45 s", 45),
        )
        if (LimitationFlag.NECK !in input.limitations) {
            rows += Spec("cat_cow", "Cat-cow", "8 reps", 45, setOf(LimitationFlag.NECK))
        }
        return rows
    }

    private fun uniquePatterns(patterns: List<String>): List<String> {
        val seen = linkedSetOf<String>()
        patterns.forEach { seen += it }
        return seen.toList()
    }

    private fun item(spec: Spec) = WarmUpItem(spec.key, spec.key, spec.name, spec.prescription, spec.seconds, false)

    private fun dedupe(items: List<WarmUpItem>): List<WarmUpItem> {
        val seen = mutableSetOf<String>()
        return items.filter { seen.add(it.key) }
    }

    private fun fitDuration(items: List<WarmUpItem>, input: Input): List<WarmUpItem> {
        val next = items.toMutableList()
        fun seconds() = next.sumOf { it.durationSeconds }
        for (spec in filler(input)) {
            if (seconds() >= MIN_SECONDS) break
            if (next.any { it.key == spec.key }) continue
            if (spec.blockedBy.any { it in input.limitations }) continue
            next += item(spec)
        }
        while (seconds() > MAX_SECONDS && next.size > 4) {
            next.removeAt(next.lastIndex)
        }
        if (seconds() < MIN_SECONDS && next.isNotEmpty()) {
            val last = next.last()
            next[next.lastIndex] = last.copy(durationSeconds = last.durationSeconds + (MIN_SECONDS - seconds()))
        }
        if (seconds() > MAX_SECONDS && next.isNotEmpty()) {
            val last = next.last()
            next[next.lastIndex] = last.copy(durationSeconds = maxOf(20, last.durationSeconds - (seconds() - MAX_SECONDS)))
        }
        return next
    }
}
