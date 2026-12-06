import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/models/daily_readiness.dart';
import 'package:gymmane/models/nutrition.dart';
import 'package:gymmane/models/workout.dart';
import 'package:gymmane/services/nutrition_intelligence.dart';
import 'package:gymmane/services/weekly_intelligence.dart';

void main() {
  final now=DateTime(2026,12,6,12);
  const target=PlannedSet(reps:8,repsMax:12,weightKg:60);
  final good=LoggedSet(10,60,prescription:target);
  final other=LoggedSet(10,50,prescription:target);
  final old=LoggedSet(10,60);
  LoggedSession session(int days)=>LoggedSession(now.subtract(Duration(days:days)),1800,
    [LoggedExercise('bench','Bench','chest',[good,other,old])]);
  test('historical immutable snapshot is the only plan comparator',(){
    expect(WeeklyIntelligence.metPrescription(good),true);
    expect(WeeklyIntelligence.metPrescription(other),false);
    expect(WeeklyIntelligence.metPrescription(old),isNull);
  });
  test('weekly date boundaries and missing nutrition are handled explicitly',(){
    final hist=[session(0),session(1),session(8)];
    final current=WeeklyIntelligence.compute(now:now,weeksAgo:0,history:hist,readiness:[],
      nutrition:[const NutritionDay('2026-12-05',2200,120,true),
        const NutritionDay('2026-12-04',1000,30,false)],fasting:<FastRecord>[]);
    expect(current.sessions,1);
    expect(current.planCompared,2);
    expect(current.planMet,1);
    expect(current.confirmedFoodDays,1);
    expect(current.meanKcal,2200);
    final past=WeeklyIntelligence.compute(now:now,weeksAgo:1,history:hist,
      readiness:<DailyReadiness>[],nutrition:[],fasting:[]);
    expect(past.sessions,1);
    expect(past.meanKcal,isNull);
  });
}
