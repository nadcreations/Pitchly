import PitchlyCore

// Compile-time proof the app target links PitchlyCore.
enum CoreLink { static let ok = Grade.letter(for: 95) == "A" }
