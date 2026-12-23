import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/models/match_atmosphere.dart';
import 'package:kadro_kurucu_app/models/match_live_status.dart';
import 'package:kadro_kurucu_app/models/match_record.dart';
import 'package:kadro_kurucu_app/models/player.dart';
import 'package:kadro_kurucu_app/models/position.dart';
import 'package:kadro_kurucu_app/widgets/match_planning_fields.dart';
import 'package:kadro_kurucu_app/widgets/match_prediction_card.dart';

final now = DateTime.utc(2026, 12, 16, 12);
MatchRecord fixture() => MatchRecord(id:'test',title:'Test',playedAt:now.add(const Duration(hours:1)),
  teamSizeLabel:'8v8',formationId:'test',formationName:'Test',
  teamASlots:const {'a':Player(id:1,name:'A',position:Position.midfield,rating:3)},
  teamBSlots:const {'b':Player(id:2,name:'B',position:Position.midfield,rating:3)},
  scoreA:0,scoreB:0,goalsByPlayerId:const {},balancePercent:100,
  teamAColorValue:0xff0000ff,teamBColorValue:0xffff0000,isCompleted:false);

void main(){
  test('Atmosphere persists through JSON and copies; old caches remain readable',(){
    final match=fixture().copyWith(weatherCondition:'rain',temperatureC:8);
    expect(atmosphereLabel(match.weatherCondition,match.temperatureC),'Yağmurlu · 8 °C');
    final restored=MatchRecord.fromJson(match.toJson());
    expect(restored.temperatureC,8);
    expect(restored.copyWith(title:'New').weatherCondition,'rain');
    expect(restored.copyWith(clearTemperature:true).temperatureC,isNull);
    final old=match.toJson()..remove('weatherCondition')..remove('temperatureC');
    expect(MatchRecord.fromJson(old).weatherCondition,'');
    expect(MatchRecord.fromJson(old).temperatureC,isNull);
  });
  test('Prediction closes on scheduled time or start, pause, completion; roster required',(){
    final m=fixture();
    expect(predictionCanOpen(m,now),true);
    expect(predictionCanOpen(m,m.playedAt),false);
    expect(predictionCanOpen(m,m.playedAt.add(const Duration(seconds:1))),false);
    expect(predictionCanOpen(m.copyWith(isCompleted:true),now),false);
    expect(predictionCanOpen(m.copyWith(liveStatus:MatchLiveStatus.live),now),false);
    expect(predictionCanOpen(m.copyWith(liveStatus:MatchLiveStatus.paused),now),false);
    expect(predictionCanOpen(m.copyWith(liveElapsedSeconds:10),now),false);
    expect(predictionCanOpen(m.copyWith(teamASlots:{}),now),false);
    expect(predictionCanOpen(m.copyWith(teamBSlots:{}),now),false);
  });
  test('Venue aliases resolve to the two default venues, legacy unknowns retained',(){
    expect(normalizeMatchVenue(''),defaultMatchVenue);
    expect(normalizeMatchVenue('DOĞUŞ SPOR TESİSLERİ'),defaultMatchVenue);
    expect(normalizeMatchVenue('Karakol Halı Saha'),'Karakol');
    expect(normalizeMatchVenue('Eski saha'),'Eski saha');
  });
  testWidgets('Venue dropdown selects Karakol without manual typing',(tester) async {
    String venue=defaultMatchVenue;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(builder:(ctx,setLocal)=>MatchVenueField(value:venue,onChanged:(v)=>setLocal(()=>venue=v))))));
    expect(find.text(defaultMatchVenue),findsWidgets);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Karakol').last);
    await tester.pumpAndSettle();
    expect(venue,'Karakol');
    expect(tester.takeException(),isNull);
  });
}
