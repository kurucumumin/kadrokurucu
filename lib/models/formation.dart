import 'position.dart';
import 'team_size.dart';

enum TacticalRole {
  goalkeeper,
  defender,
  midfielder,
  forward,
}

String tacticalRoleToText(TacticalRole role) {
  switch (role) {
    case TacticalRole.goalkeeper:
      return 'Kaleci';
    case TacticalRole.defender:
      return 'Defans';
    case TacticalRole.midfielder:
      return 'Orta Saha';
    case TacticalRole.forward:
      return 'Forvet';
  }
}

TacticalRole tacticalRoleForPosition(Position position) {
  switch (position) {
    case Position.goalkeeper:
      return TacticalRole.goalkeeper;
    case Position.leftBack:
    case Position.centerBack:
    case Position.rightBack:
      return TacticalRole.defender;
    case Position.leftWing:
    case Position.midfield:
    case Position.rightWing:
      return TacticalRole.midfielder;
    case Position.striker:
      return TacticalRole.forward;
  }
}

class FormationSlot {
  final String id;
  final TacticalRole role;

  /// Saha üzerindeki 0-1 arası yatay konum.
  final double x;

  /// Saha üzerindeki 0-1 arası dikey konum.
  final double y;

  const FormationSlot({
    required this.id,
    required this.role,
    required this.x,
    required this.y,
  });
}

class Formation {
  final String id;
  final String name;
  final String description;
  final TeamSize teamSize;
  final List<FormationSlot> slots;

  const Formation({
    required this.id,
    required this.name,
    required this.description,
    required this.teamSize,
    required this.slots,
  });

  int countForRole(TacticalRole role) =>
      slots.where((slot) => slot.role == role).length;

  String get roleSummary {
    return TacticalRole.values
        .map((role) => '${tacticalRoleToText(role)} ${countForRole(role)}')
        .join(' • ');
  }
}

// -----------------------------------------------------------------------------
// 6v6 TAKTİKLER
// -----------------------------------------------------------------------------
const List<Formation> _sixPlayerFormations = [
  Formation(
    id: '6_1_2_2_1',
    name: '1-2-2-1',
    description: 'Dengeli',
    teamSize: TeamSize.six,
    slots: [
      FormationSlot(id: 'gk', role: TacticalRole.goalkeeper, x: .50, y: .11),
      FormationSlot(id: 'd1', role: TacticalRole.defender, x: .29, y: .35),
      FormationSlot(id: 'd2', role: TacticalRole.defender, x: .71, y: .35),
      FormationSlot(id: 'm1', role: TacticalRole.midfielder, x: .29, y: .61),
      FormationSlot(id: 'm2', role: TacticalRole.midfielder, x: .71, y: .61),
      FormationSlot(id: 'f1', role: TacticalRole.forward, x: .50, y: .84),
    ],
  ),
  Formation(
    id: '6_1_3_1_1',
    name: '1-3-1-1',
    description: 'Defansif',
    teamSize: TeamSize.six,
    slots: [
      FormationSlot(id: 'gk', role: TacticalRole.goalkeeper, x: .50, y: .11),
      FormationSlot(id: 'd1', role: TacticalRole.defender, x: .18, y: .35),
      FormationSlot(id: 'd2', role: TacticalRole.defender, x: .50, y: .32),
      FormationSlot(id: 'd3', role: TacticalRole.defender, x: .82, y: .35),
      FormationSlot(id: 'm1', role: TacticalRole.midfielder, x: .50, y: .60),
      FormationSlot(id: 'f1', role: TacticalRole.forward, x: .50, y: .84),
    ],
  ),
  Formation(
    id: '6_1_2_1_2',
    name: '1-2-1-2',
    description: 'Ofansif',
    teamSize: TeamSize.six,
    slots: [
      FormationSlot(id: 'gk', role: TacticalRole.goalkeeper, x: .50, y: .11),
      FormationSlot(id: 'd1', role: TacticalRole.defender, x: .29, y: .35),
      FormationSlot(id: 'd2', role: TacticalRole.defender, x: .71, y: .35),
      FormationSlot(id: 'm1', role: TacticalRole.midfielder, x: .50, y: .58),
      FormationSlot(id: 'f1', role: TacticalRole.forward, x: .31, y: .83),
      FormationSlot(id: 'f2', role: TacticalRole.forward, x: .69, y: .83),
    ],
  ),
];

// -----------------------------------------------------------------------------
// 7v7 TAKTİKLER
// -----------------------------------------------------------------------------
const List<Formation> _sevenPlayerFormations = [
  Formation(
    id: '7_1_2_3_1',
    name: '1-2-3-1',
    description: 'Dengeli',
    teamSize: TeamSize.seven,
    slots: [
      FormationSlot(id: 'gk', role: TacticalRole.goalkeeper, x: .50, y: .11),
      FormationSlot(id: 'd1', role: TacticalRole.defender, x: .29, y: .35),
      FormationSlot(id: 'd2', role: TacticalRole.defender, x: .71, y: .35),
      FormationSlot(id: 'm1', role: TacticalRole.midfielder, x: .18, y: .61),
      FormationSlot(id: 'm2', role: TacticalRole.midfielder, x: .50, y: .58),
      FormationSlot(id: 'm3', role: TacticalRole.midfielder, x: .82, y: .61),
      FormationSlot(id: 'f1', role: TacticalRole.forward, x: .50, y: .84),
    ],
  ),
  Formation(
    id: '7_1_3_2_1',
    name: '1-3-2-1',
    description: 'Defansif',
    teamSize: TeamSize.seven,
    slots: [
      FormationSlot(id: 'gk', role: TacticalRole.goalkeeper, x: .50, y: .11),
      FormationSlot(id: 'd1', role: TacticalRole.defender, x: .18, y: .35),
      FormationSlot(id: 'd2', role: TacticalRole.defender, x: .50, y: .32),
      FormationSlot(id: 'd3', role: TacticalRole.defender, x: .82, y: .35),
      FormationSlot(id: 'm1', role: TacticalRole.midfielder, x: .30, y: .61),
      FormationSlot(id: 'm2', role: TacticalRole.midfielder, x: .70, y: .61),
      FormationSlot(id: 'f1', role: TacticalRole.forward, x: .50, y: .84),
    ],
  ),
  Formation(
    id: '7_1_2_2_2',
    name: '1-2-2-2',
    description: 'Ofansif',
    teamSize: TeamSize.seven,
    slots: [
      FormationSlot(id: 'gk', role: TacticalRole.goalkeeper, x: .50, y: .11),
      FormationSlot(id: 'd1', role: TacticalRole.defender, x: .29, y: .35),
      FormationSlot(id: 'd2', role: TacticalRole.defender, x: .71, y: .35),
      FormationSlot(id: 'm1', role: TacticalRole.midfielder, x: .29, y: .60),
      FormationSlot(id: 'm2', role: TacticalRole.midfielder, x: .71, y: .60),
      FormationSlot(id: 'f1', role: TacticalRole.forward, x: .31, y: .83),
      FormationSlot(id: 'f2', role: TacticalRole.forward, x: .69, y: .83),
    ],
  ),
];

// -----------------------------------------------------------------------------
// 8v8 TAKTİKLER
// -----------------------------------------------------------------------------
const List<Formation> _eightPlayerFormations = [
  Formation(
    id: '8_1_3_3_1',
    name: '1-3-3-1',
    description: 'Dengeli',
    teamSize: TeamSize.eight,
    slots: [
      FormationSlot(id: 'gk', role: TacticalRole.goalkeeper, x: .50, y: .11),
      FormationSlot(id: 'd1', role: TacticalRole.defender, x: .18, y: .35),
      FormationSlot(id: 'd2', role: TacticalRole.defender, x: .50, y: .32),
      FormationSlot(id: 'd3', role: TacticalRole.defender, x: .82, y: .35),
      FormationSlot(id: 'm1', role: TacticalRole.midfielder, x: .18, y: .61),
      FormationSlot(id: 'm2', role: TacticalRole.midfielder, x: .50, y: .58),
      FormationSlot(id: 'm3', role: TacticalRole.midfielder, x: .82, y: .61),
      FormationSlot(id: 'f1', role: TacticalRole.forward, x: .50, y: .84),
    ],
  ),
  Formation(
    id: '8_1_3_2_2',
    name: '1-3-2-2',
    description: 'Ofansif',
    teamSize: TeamSize.eight,
    slots: [
      FormationSlot(id: 'gk', role: TacticalRole.goalkeeper, x: .50, y: .11),
      FormationSlot(id: 'd1', role: TacticalRole.defender, x: .18, y: .35),
      FormationSlot(id: 'd2', role: TacticalRole.defender, x: .50, y: .32),
      FormationSlot(id: 'd3', role: TacticalRole.defender, x: .82, y: .35),
      FormationSlot(id: 'm1', role: TacticalRole.midfielder, x: .30, y: .60),
      FormationSlot(id: 'm2', role: TacticalRole.midfielder, x: .70, y: .60),
      FormationSlot(id: 'f1', role: TacticalRole.forward, x: .31, y: .83),
      FormationSlot(id: 'f2', role: TacticalRole.forward, x: .69, y: .83),
    ],
  ),
  Formation(
    id: '8_1_2_3_2',
    name: '1-2-3-2',
    description: 'Hücum ağırlıklı',
    teamSize: TeamSize.eight,
    slots: [
      FormationSlot(id: 'gk', role: TacticalRole.goalkeeper, x: .50, y: .11),
      FormationSlot(id: 'd1', role: TacticalRole.defender, x: .29, y: .35),
      FormationSlot(id: 'd2', role: TacticalRole.defender, x: .71, y: .35),
      FormationSlot(id: 'm1', role: TacticalRole.midfielder, x: .18, y: .59),
      FormationSlot(id: 'm2', role: TacticalRole.midfielder, x: .50, y: .56),
      FormationSlot(id: 'm3', role: TacticalRole.midfielder, x: .82, y: .59),
      FormationSlot(id: 'f1', role: TacticalRole.forward, x: .31, y: .83),
      FormationSlot(id: 'f2', role: TacticalRole.forward, x: .69, y: .83),
    ],
  ),
];

List<Formation> formationsFor(TeamSize teamSize) {
  switch (teamSize) {
    case TeamSize.six:
      return _sixPlayerFormations;
    case TeamSize.seven:
      return _sevenPlayerFormations;
    case TeamSize.eight:
      return _eightPlayerFormations;
  }
}

Formation defaultFormationFor(TeamSize teamSize) => formationsFor(teamSize).first;

Formation formationById(String id, {TeamSize fallback = TeamSize.eight}) {
  for (final size in TeamSize.values) {
    for (final formation in formationsFor(size)) {
      if (formation.id == id) return formation;
    }
  }
  return defaultFormationFor(fallback);
}
