// lib/models/position.dart
enum Position {
  goalkeeper,   // Kaleci
  leftBack,     // Sol bek
  centerBack,   // Stoper
  rightBack,    // Sağ bek
  leftWing,     // Sol açık
  midfield,     // Orta saha
  rightWing,    // Sağ açık
  striker,      // Forvet
}

String positionToText(Position p) {
  switch (p) {
    case Position.goalkeeper:
      return 'Kaleci';
    case Position.leftBack:
      return 'Sol Bek';
    case Position.centerBack:
      return 'Stoper';
    case Position.rightBack:
      return 'Sağ Bek';
    case Position.leftWing:
      return 'Sol Açık';
    case Position.midfield:
      return 'Orta Saha';
    case Position.rightWing:
      return 'Sağ Açık';
    case Position.striker:
      return 'Forvet';
  }
}
