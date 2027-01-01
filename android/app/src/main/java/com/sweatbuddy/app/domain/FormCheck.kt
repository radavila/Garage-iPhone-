package com.sweatbuddy.app.domain

/** Cue cycling for Form Check. iPhone mirrors this in `FormCheckRules.swift`. */
object FormCheckRules {
    fun nextCueIndex(index: Int, count: Int): Int {
        if (count <= 0) return 0
        val wrapped = ((index % count) + count) % count
        return (wrapped + 1) % count
    }

    fun cue(index: Int, cues: List<String>): String? {
        if (cues.isEmpty()) return null
        val wrapped = ((index % cues.size) + cues.size) % cues.size
        return cues[wrapped]
    }

    fun cueLabel(index: Int, count: Int): String {
        if (count <= 0) return "No cue"
        val wrapped = ((index % count) + count) % count
        return "${wrapped + 1} of $count"
    }

    fun initialMovementKey(preferred: String?, sessionKeys: List<String>, catalogKeys: List<String>): String? {
        if (preferred != null && preferred in catalogKeys) return preferred
        sessionKeys.firstOrNull { it in catalogKeys }?.let { return it }
        return catalogKeys.firstOrNull()
    }
}
