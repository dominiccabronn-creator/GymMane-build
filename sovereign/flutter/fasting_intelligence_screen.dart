import 'package:flutter/material.dart';
import '../l10n/sovereign_fasting_intelligence_copy.dart';
import '../models/nutrition.dart';
import '../services/fasting_intelligence.dart';
import '../state/fit_state.dart';

class FastingIntelligenceScreen extends StatefulWidget {
  const FastingIntelligenceScreen({super.key});
  @override
  State<FastingIntelligenceScreen> createState() => _FastingIntelligenceScreenState();
}

class _FastingIntelligenceScreenState extends State<FastingIntelligenceScreen> {
  String? _routine;
  String _stamp(DateTime value) => value.toLocal().toString().substring(0,16);
  String _clock(int minute) => '${(minute ~/ 60).toString().padLeft(2,'0')}:${(minute % 60).toString().padLeft(2,'0')}';

  Future<void> _meal(FoodEntry entry, bool ending) async {
    final start = fit.fastStart;
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text(FastingIntelligenceCopy.confirm),
      content: Text('${entry.name} · ${_stamp(entry.at)}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text(FastingIntelligenceCopy.cancel)),
        FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text(FastingIntelligenceCopy.yes)),
      ],
    ));
    if (yes != true || !mounted) return;
    final ok = ending ? fit.endFastAtLoggedMeal(entry.id, start) : fit.startFastAtLoggedMeal(entry.id);
    if (!ok) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(FastingIntelligenceCopy.conflict)));
    setState(() {});
  }

  Future<void> _schedule(int day) async {
    final old = fit.fastingSchedule[day];
    final selected = await showTimePicker(context: context, initialTime: TimeOfDay(
      hour: (old?.startMinute ?? 1200) ~/ 60, minute: (old?.startMinute ?? 1200)%60));
    if (selected == null || !mounted) return;
    final value = await showDialog<int>(context: context, builder: (ctx) {
      var hours = (old?.hours ?? 16).clamp(1,24);
      return StatefulBuilder(builder: (ctx, update) => AlertDialog(
        title: const Text(FastingIntelligenceCopy.duration),
        content: DropdownButton<int>(value: hours, isExpanded: true,
          items: [for (var i=1;i<=24;i++) DropdownMenuItem(value:i, child: Text('$i h'))],
          onChanged: (v) { if(v!=null) update(() => hours=v); }),
        actions: [
          if (old != null) TextButton(onPressed: () => Navigator.pop(ctx,0), child: const Text(FastingIntelligenceCopy.remove)),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text(FastingIntelligenceCopy.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx,hours), child: const Text(FastingIntelligenceCopy.save)),
        ],
      ));
    });
    if (value == null || !mounted) return;
    setState(() => fit.saveFastingSchedule(day, value == 0 ? null : FastScheduleDay(day,selected.hour*60+selected.minute,value)));
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final start = fit.fastStart;
    final candidate = start == null ? FastingIntelligence.latestMeal(fit.foodLog,now)
      : FastingIntelligence.firstMealDuring(fit.foodLog,start,now);
    final routines = fit.routines.where((r)=>!r.archived).toList();
    final selected = routines.where((r)=>r.id==_routine).firstOrNull ?? routines.firstOrNull;
    final comparison = selected == null ? null : FastingIntelligence.compareStarts(
      routineId:selected.id,sessions:fit.sessions,fasts:fit.fasts,foods:fit.foodLog,now:now);
    return Scaffold(
      appBar: AppBar(title: const Text(FastingIntelligenceCopy.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(FastingIntelligenceCopy.help),
        const SizedBox(height:12),
        Text(start == null ? FastingIntelligenceCopy.inactive : '${FastingIntelligenceCopy.active}: ${_stamp(start)}'),
        const Text(FastingIntelligenceCopy.mealHelp),
        if (fit.ramadan) const Text(FastingIntelligenceCopy.ramadan)
        else if (candidate == null) const Text(FastingIntelligenceCopy.noMeal)
        else ...[
          Text('${candidate.name} · ${_stamp(candidate.at)}'),
          FilledButton(onPressed:()=>_meal(candidate,start!=null),
            child:Text(start==null?FastingIntelligenceCopy.start:FastingIntelligenceCopy.end)),
        ],
        const Divider(),
        const Text(FastingIntelligenceCopy.schedule, style: TextStyle(fontWeight: FontWeight.bold)),
        for(var d=1;d<=7;d++) ListTile(
          title: Text(FastingIntelligenceCopy.weekdays[d-1]),
          subtitle: Text(fit.fastingSchedule[d] == null ? FastingIntelligenceCopy.noSchedule :
            '${_clock(fit.fastingSchedule[d]!.startMinute)} · ${fit.fastingSchedule[d]!.hours} h'),
          trailing:const Icon(Icons.edit_outlined), onTap:()=>_schedule(d)),
        const Divider(),
        const Text(FastingIntelligenceCopy.history,style:TextStyle(fontWeight:FontWeight.bold)),
        for(final d in [7,30,90])
          Builder(builder: (_) {
            final stats=FastingIntelligence.history(fit.fasts,now,d);
            return Text('$d zile: ${stats.count} înregistrări · medie ${stats.meanHours?.toStringAsFixed(1)??"—"} h');
          }),
        const Divider(),
        const Text(FastingIntelligenceCopy.comparison,style:TextStyle(fontWeight:FontWeight.bold)),
        const Text(FastingIntelligenceCopy.comparisonHelp),
        if(selected==null) const Text(FastingIntelligenceCopy.noRoutine)
        else ...[
          DropdownButton<String>(isExpanded:true,value:selected.id,
            items:[for(final r in routines) DropdownMenuItem(value:r.id,child:Text(r.name,overflow:TextOverflow.ellipsis))],
            onChanged:(v)=>setState(()=>_routine=v)),
          Text('Începute în post înregistrat: ${comparison!.during}'),
          Text('Începute la cel mult 4 h de la o masă: ${comparison.afterMeal}'),
          Text('Context necunoscut: ${comparison.unknown}'),
        ],
      ]),
    );
  }
}
