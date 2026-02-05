import Foundation

struct VoiceTranslation {
    
    /// Translation guide mapping instruction keys to Vietnamese text
    /// Key format: {type}_{modifier}
    static let translationGuide: [String: String] = [
        // === ARRIVE ===
        "arrive_left": "Điểm đến nằm bên trái",
        "arrive_right": "Điểm đến nằm bên phải",
        "arrive_straight": "Điểm đến nằm phía trước",
        "arrive": "Bạn đã đến nơi",
        
        // === CONTINUE ===
        "continue_left": "Đi theo hướng bên trái vào ",
        "continue_right": "Đi theo hướng bên phải vào ",
        "continue_straight": "Đi thẳng vào ",
        "continue_uturn": "Quay đầu lại vào ",
        "continue_sharp_left": "Rẽ ngoặt sang trái vào ",
        "continue_sharp_right": "Rẽ ngoặt sang phải vào ",
        "continue_slight_left": "Đi chếch sang trái vào ",
        "continue_slight_right": "Đi chếch sang phải vào ",
        
        // === TURN ===
        "turn_left": "Rẽ trái vào ",
        "turn_right": "Rẽ phải vào ",
        "turn_sharp_left": "Rẽ ngoặt sang trái vào ",
        "turn_sharp_right": "Rẽ ngoặt sang phải vào ",
        "turn_slight_right": "Rẽ chếch sang phải vào ",
        "turn_slight_left": "Rẽ chếch sang trái vào ",
        "turn_straight": "Tiếp tục đi thẳng vào ",
        
        // === UTURN ===
        "uturn": "Quay đầu vào ",
        "uturn_left": "Quay đầu sang trái vào ",
        "uturn_right": "Quay đầu sang phải vào ",
        
        // === DEPART ===
        "depart_left": "Xuất phát về hướng trái vào ",
        "depart_right": "Xuất phát về hướng phải vào ",
        "depart_straight": "Xuất phát đi thẳng vào ",
        "depart": "Bắt đầu di chuyển vào ",
        
        // === END OF ROAD ===
        "end_of_road_left": "Tại cuối đường rẽ trái vào ",
        "end_of_road_right": "Tại cuối đường rẽ phải vào ",
        "end_of_road_straight": "Tại cuối đường đi thẳng vào ",
        "end_of_road_uturn": "Tại cuối đường quay đầu vào ",
        
        // === FORK ===
        "fork_left": "Đi theo nhánh trái vào ",
        "fork_right": "Đi theo nhánh phải vào ",
        "fork_slight_left": "Đi theo nhánh chếch trái vào ",
        "fork_slight_right": "Đi theo nhánh chếch phải vào ",
        "fork_straight": "Đi thẳng qua ngã rẽ vào ",
        
        // === MERGE ===
        "merge_left": "Nhập làn trái vào ",
        "merge_right": "Nhập làn phải vào ",
        "merge_slight_left": "Nhập làn chếch trái vào ",
        "merge_slight_right": "Nhập làn chếch phải vào ",
        "merge_straight": "Nhập làn đi thẳng vào ",
        
        // === ON RAMP ===
        "on_ramp_left": "Lên cao tốc bên trái vào ",
        "on_ramp_right": "Lên cao tốc bên phải vào ",
        "on_ramp_sharp_left": "Lên cao tốc ngoặt trái vào ",
        "on_ramp_sharp_right": "Lên cao tốc ngoặt phải vào ",
        "on_ramp_slight_left": "Lên cao tốc chếch trái vào ",
        "on_ramp_slight_right": "Lên cao tốc chếch phải vào ",
        "on_ramp_straight": "Lên cao tốc đi thẳng vào ",
        
        // === OFF RAMP ===
        "off_ramp_left": "Rời cao tốc sang bên trái vào ",
        "off_ramp_right": "Rời cao tốc sang bên phải vào ",
        "off_ramp_slight_left": "Rời cao tốc chếch trái vào ",
        "off_ramp_slight_right": "Rời cao tốc chếch phải vào ",
        
        // === ROUNDABOUT ===
        "roundabout_left": "Tại vòng xuyến rẽ trái vào ",
        "roundabout_right": "Tại vòng xuyến rẽ phải vào ",
        "roundabout_sharp_left": "Tại vòng xuyến rẽ ngoặt trái vào ",
        "roundabout_sharp_right": "Tại vòng xuyến rẽ ngoặt phải vào ",
        "roundabout_slight_left": "Tại vòng xuyến rẽ chếch trái vào ",
        "roundabout_slight_right": "Tại vòng xuyến rẽ chếch phải vào ",
        "roundabout_straight": "Tại vòng xuyến đi thẳng vào ",
        
        // === EXIT ROUNDABOUT ===
        "exit_roundabout_left": "Rời vòng xuyến sang trái vào ",
        "exit_roundabout_right": "Rời vòng xuyến sang phải vào ",
        "exit_roundabout_sharp_left": "Rời vòng xuyến ngoặt trái vào ",
        "exit_roundabout_sharp_right": "Rời vòng xuyến ngoặt phải vào ",
        "exit_roundabout_slight_left": "Rời vòng xuyến chếch trái vào ",
        "exit_roundabout_slight_right": "Rời vòng xuyến chếch phải vào ",
        "exit_roundabout_straight": "Rời vòng xuyến đi thẳng vào ",
        
        // === ROTARY ===
        "rotary_left": "Tại vòng xoay rẽ trái vào ",
        "rotary_right": "Tại vòng xoay rẽ phải vào ",
        "rotary_sharp_left": "Tại vòng xoay rẽ ngoặt trái vào ",
        "rotary_sharp_right": "Tại vòng xoay rẽ ngoặt phải vào ",
        "rotary_slight_left": "Tại vòng xoay rẽ chếch trái vào ",
        "rotary_slight_right": "Tại vòng xoay rẽ chếch phải vào ",
        "rotary_straight": "Tại vòng xoay đi thẳng vào ",
        
        // === EXIT ROTARY ===
        "exit_rotary_left": "Rời vòng xoay sang trái vào ",
        "exit_rotary_right": "Rời vòng xoay sang phải vào ",
        "exit_rotary_sharp_left": "Rời vòng xoay ngoặt trái vào ",
        "exit_rotary_sharp_right": "Rời vòng xoay ngoặt phải vào ",
        "exit_rotary_slight_left": "Rời vòng xoay chếch trái vào ",
        "exit_rotary_slight_right": "Rời vòng xoay chếch phải vào ",
        "exit_rotary_straight": "Rời vòng xoay đi thẳng vào ",
        
        // === NEW NAME ===
        "new_name_left": "Tiếp tục sang trái vào ",
        "new_name_right": "Tiếp tục sang phải vào ",
        "new_name_sharp_left": "Tiếp tục ngoặt trái vào ",
        "new_name_sharp_right": "Tiếp tục ngoặt phải vào ",
        "new_name_slight_left": "Tiếp tục chếch trái vào ",
        "new_name_slight_right": "Tiếp tục chếch phải vào ",
        "new_name_straight": "Tiếp tục đi thẳng vào ",
        
        // === NOTIFICATION ===
        "notification_left": "Chú ý bên trái ",
        "notification_right": "Chú ý bên phải "
    ]
    
    /// Convert distance in meters to Vietnamese instruction
    static func distanceToInstruction(_ meters: Double) -> String {
        guard meters >= 0 else { return "" }
        
        if meters < 1000 {
            return "\(Int(meters)) mét nữa "
        } else {
            let km = meters / 1000.0
            return String(format: "%.1f ki lô mét nữa ", km)
        }
    }
    
    /// Build instruction key and get translation
    static func getGuideFromInstruction(
        type: String?,
        modifier: String?,
        distanceInMeters: Double? = nil
    ) -> String {
        // Build key from type and modifier
        // Replace spaces with underscores to match dictionary keys (e.g., "exit rotary" -> "exit_rotary")
        var keyParts: [String] = []
        
        if let type = type?.trimmingCharacters(in: .whitespaces).lowercased(),
           !type.isEmpty {
            keyParts.append(type.replacingOccurrences(of: " ", with: "_"))
        }
        if let modifier = modifier?.trimmingCharacters(in: .whitespaces).lowercased(),
           !modifier.isEmpty {
            keyParts.append(modifier.replacingOccurrences(of: " ", with: "_"))
        }
        
        let key = keyParts.joined(separator: "_")
        
        guard !key.isEmpty else {
            print("[VoiceTranslation] Empty key - type and modifier are both nil/empty")
            return ""
        }
        
        let guideText = translationGuide[key] ?? ""
        
        if guideText.isEmpty {
            print("[VoiceTranslation] No translation for key: \(key)")
        }
        
        guard let distance = distanceInMeters else {
            return guideText
        }
        
        return distanceToInstruction(distance) + guideText
    }
}
