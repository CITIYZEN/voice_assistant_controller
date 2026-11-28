// Data model representing a user-defined voice alias or multi-device smart scene.
class CustomScene {
  // Unique identifier for persistence and editing.
  final String id;

  // Human-readable name displayed on the scene chip (e.g., "Movie Night").
  final String name;

  // Spoken trigger phrases in English, Egyptian Arabic, or Franco-Arabic.
  final List<String> triggerPhrases;

  // Ordered Arduino/ESP32 serial tokens executed when triggered (e.g., ['R1_OFF', 'R3_ON', 'RGB_BLUE']).
  final List<String> tokens;

  const CustomScene({
    required this.id,
    required this.name,
    required this.triggerPhrases,
    required this.tokens,
  });

  // Serializes this scene to a JSON-compatible map for SharedPreferences storage.
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'triggerPhrases': triggerPhrases,
        'tokens': tokens,
      };

  // Reconstructs a CustomScene from a decoded JSON map.
  factory CustomScene.fromJson(Map<String, dynamic> json) {
    return CustomScene(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      triggerPhrases: (json['triggerPhrases'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList(),
      tokens: (json['tokens'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList(),
    );
  }
}
