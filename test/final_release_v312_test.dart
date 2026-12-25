import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/models/attendance.dart';
import 'package:kadro_kurucu_app/models/court_game.dart';
import 'package:kadro_kurucu_app/models/formation.dart';
import 'package:kadro_kurucu_app/models/match_live_status.dart';
import 'package:kadro_kurucu_app/models/match_record.dart';
import 'package:kadro_kurucu_app/models/player.dart';
import 'package:kadro_kurucu_app/models/position.dart';
import 'package:kadro_kurucu_app/models/sport_type.dart';
import 'package:kadro_kurucu_app/models/team_size.dart';
import 'package:kadro_kurucu_app/services/player_profile_repository.dart';
import 'package:kadro_kurucu_app/services/team_generator.dart';
import 'package:kadro_kurucu_app/widgets/match_planning_fields.dart';

const a = Player(id: 1, name: 'A', position: Position.striker, rating: 4);
const b = Player(id: 2, name: 'B', position: Position.striker, rating: 3);
const c = Player(id: 3, name: 'C', position: Position.centerBack, rating: 4);
const d = Player(id: 4, name: 'D', position: Position.leftBack, rating: 3);
final formation = defaultFormationFor(TeamSize.six);
final teams = TeamResult(formation: formation,
  teamASlots: const {'a': a,'c': c}, teamBSlots: const {'b': b,'d': d});
MatchRecord fixture() => MatchRecord(id: 'm',title:'Eski ad', playedAt: DateTime(2026,12,24),
  teamSizeLabel: '6v6', formationId: formation.id, formationName: formation.name,
  teamASlots: teams.teamASlots,teamBSlots: teams.teamBSlots,scoreA:0,scoreB:0,
  goalsByPlayerId:const {},balancePercent:teams.balancePercent,
  teamAColorValue:0xff0000ff,teamBColorValue:0xffff0000,isCompleted:false,
  attendanceByPlayerId: const {1: AttendanceStatus.going}, temperatureC:-3);

void main() {
  test('Old player cache and multiple positions round trip; primary remains intact', () {
    final p = a.copyWith(additionalPositions: [Position.midfield, Position.leftWing, Position.midfield]);
    final restored = Player.fromJson(p.toJson());
    expect(restored.positions, [Position.striker,Position.leftWing,Position.midfield]);
    final chosen = restored.copyWith(position: Position.midfield);
    expect(chosen.position,Position.midfield);
    expect(restored.position,Position.striker);
    expect(Player.fromJson(a.toJson()..remove('additionalPositions')).positions,[Position.striker]);
    expect(parseAdditionalPositions(['invalid','striker','midfield'],Position.striker),[Position.midfield]);
  });
  test('Football exchange same position only; slot keys and attendance preserved', () {
    final result = teams.swapBetweenTeams('a','b');
    expect(result.teamASlots['a']!.id,2);
    expect(result.teamBSlots['b']!.id,1);
    expect(teams.teamASlots['a']!.id,1);
    expect(result.teamARating, teams.teamARating-1);
    expect(() => teams.swapBetweenTeams('c','d'),throwsArgumentError);
    final m = fixture();
    final after = m.copyWith(teamASlots:result.teamASlots,teamBSlots:result.teamBSlots);
    expect(validFootballLayoutChange(m,after),true);
    expect(sameFootballLayout(m,after),false);
    expect(after.attendanceByPlayerId,m.attendanceByPlayerId);
    expect(validFootballLayoutChange(m,m.copyWith(teamASlots: {'a':b,'c':d},teamBSlots:{'b':a,'d':c})),false);
    expect(canRearrangeFootballMatch(m),true);
    expect(canRearrangeFootballMatch(m.copyWith(liveStatus:MatchLiveStatus.live)),false);
    expect(canRearrangeFootballMatch(m.copyWith(isCompleted:true)),false);
  });
  test('Court multi-position selection and equal-position exchange', () {
    const x = CourtPlayer(id:1,name:'X',position:'outside',additionalPositions:['setter']);
    final selected = x.withPosition('setter');
    expect(selected.position,'setter');
    expect(x.position,'outside');
    const y = CourtPlayer(id:2,name:'Y',position:'setter');
    const z = CourtPlayer(id:3,name:'Z',position:'middle');
    const w = CourtPlayer(id:4,name:'W',position:'middle');
    final fixture = CourtTeams([selected,z],[y,w]);
    expect(changeCourtPlayer(fixture,'A',1,y,sport:SportType.volleyball,swap:true).a.first.id,2);
    expect(() => changeCourtPlayer(fixture,'A',1,w,sport:SportType.volleyball,swap:true),throwsArgumentError);
  });
  test('Match rename does not change weather, attendance or players; finishing is separate', () {
    final m=fixture();
    final named=m.copyWith(title:'Yeni ad');
    expect(named.title,'Yeni ad');
    expect(named.temperatureC,-3);
    expect(named.attendanceByPlayerId,m.attendanceByPlayerId);
    expect(sameFootballLayout(m,named),true);
    expect(skillLabels['finishing'],'Bitiricilik');
  });
  testWidgets('Turkish week starts Monday; temperature dropdown starts at zero', (tester) async {
    int? firstDay;
    await tester.pumpWidget(MaterialApp(locale:const Locale('tr','TR'),
      supportedLocales:const [Locale('tr','TR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home:Scaffold(body:Builder(builder:(context){
        firstDay=MaterialLocalizations.of(context).firstDayOfWeekIndex;
        return MatchAtmosphereFields(condition:'',temperature:null,onCondition:(_){},onTemperature:(_){});
      }))));
    await tester.pumpAndSettle();
    expect(firstDay,1);
    final dropdown = tester.widget<DropdownButton<int>>(find.byType(DropdownButton<int>));
    expect(dropdown.items!.map((e)=>e.value).take(3),[-999,0,1]);
    expect(dropdown.items!.map((e)=>e.value),contains(-3));
    expect(tester.takeException(),isNull);
  });
}
