import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/models/nutrition.dart';
import 'package:gymmane/models/workout.dart';
import 'package:gymmane/services/fasting_intelligence.dart';

void main() {
  final now=DateTime(2026,12,6,20);
  FoodEntry meal(String id,DateTime at,double kcal)=>FoodEntry(id:id,at:at,meal:Meal.lunch,name:id,per:Macros(kcal:kcal));
  test('meal matching excludes default noon, future and zero calorie entries', () {
    final valid=meal('valid',now.subtract(const Duration(hours:2)),100);
    final foods=[valid,meal('noon',DateTime(2026,12,6,12),100),
      meal('future',now.add(const Duration(hours:1)),100),meal('water',now,0)];
    expect(FastingIntelligence.latestMeal(foods,now)?.id,'valid');
    expect(FastingIntelligence.firstMealDuring(foods,now.subtract(const Duration(hours:3)),now)?.id,'valid');
    final explicitNoon=FoodEntry(id:'explicitNoon',at:DateTime(2026,12,6,12),meal:Meal.lunch,name:'Lunch',per:const Macros(kcal:500),explicitTime:true);
    expect(FastingIntelligence.timedCaloric(explicitNoon,now),isTrue);
    expect(FoodEntry.fromJson(explicitNoon.toJson()).explicitTime,isTrue);
  });
  test('schedule validates and history describes recorded durations', () {
    expect(FastScheduleDay.fromJson({'day':8,'minute':0,'hours':16}),isNull);
    const plan=FastScheduleDay(1,1200,16);
    expect(FastScheduleDay.decode([plan.toJson()])[1]?.hours,16);
    final f=FastRecord(now.subtract(const Duration(hours:14)),now,16);
    expect(FastingIntelligence.history([f],now,7).meanHours,14);
  });
  test('unknown timing never counted as fed; conflicting fast is unknown', () {
    final at=now.subtract(const Duration(hours:2));
    final session=LoggedSession(at.add(const Duration(hours:1)),3600,[],routineId:'r');
    final fast=FastRecord(at.subtract(const Duration(hours:3)),at.add(const Duration(hours:1)),16);
    final result=FastingIntelligence.compareStarts(routineId:'r',sessions:[session],fasts:[fast],foods:[],now:now);
    expect(result.during,1);
    expect(FastingIntelligence.compareStarts(routineId:'r',sessions:[session],fasts:[],
      foods:[],now:now).unknown,1);
    expect(FastingIntelligence.compareStarts(routineId:'r',sessions:[session],fasts:[fast],
      foods:[meal('conflict',at.subtract(const Duration(minutes:10)),100)],now:now).unknown,1);
  });
}
