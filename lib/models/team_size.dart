enum TeamSize {
  six(6),
  seven(7),
  eight(8);

  const TeamSize(this.playersPerTeam);

  final int playersPerTeam;

  int get totalPlayers => playersPerTeam * 2;

  String get label => '${playersPerTeam}v$playersPerTeam';
}
