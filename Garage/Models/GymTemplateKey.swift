import Foundation

/// Preset inventories applied when creating a gym. Descriptive labels only.
enum GymTemplateKey: String, CaseIterable, Identifiable, Codable {
    case fullGarageGym = "full_garage_gym"
    case commercialGym = "commercial_gym"
    case functionalFitnessBox = "functional_fitness_box"
    case hotelGym = "hotel_gym"
    case bodyweightOnly = "bodyweight_only"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fullGarageGym: return "Full garage gym"
        case .commercialGym: return "Commercial gym"
        case .functionalFitnessBox: return "Functional fitness box"
        case .hotelGym: return "Hotel gym"
        case .bodyweightOnly: return "Bodyweight only"
        }
    }

    /// Equipment catalog keys enabled by this template (quantity defaults to 1).
    var equipmentKeys: [String] {
        switch self {
        case .fullGarageGym:
            return [
                "barbell", "plates", "bumper_plates", "rack", "pull_up_bar",
                "dumbbells", "kettlebells", "rower", "bike", "box", "rings",
                "bands", "jump_rope", "ab_mat", "floor_space", "bench",
            ]
        case .commercialGym:
            return [
                "barbell", "plates", "rack", "pull_up_bar", "dumbbells",
                "kettlebells", "bench", "cable_machine", "leg_press",
                "treadmill", "bike", "rower", "bands", "box", "floor_space",
                "medicine_ball", "ab_mat",
            ]
        case .functionalFitnessBox:
            return [
                "barbell", "bumper_plates", "plates", "rack", "pull_up_bar",
                "rower", "bike", "box", "wall_ball", "climbing_rope", "rings",
                "kettlebells", "dumbbells", "jump_rope", "ghd", "ab_mat",
                "floor_space", "bands",
            ]
        case .hotelGym:
            return [
                "dumbbells", "cable_machine", "treadmill", "bike",
                "pull_up_bar", "bands", "floor_space", "medicine_ball",
            ]
        case .bodyweightOnly:
            return [
                "floor_space", "pull_up_bar",
            ]
        }
    }
}
