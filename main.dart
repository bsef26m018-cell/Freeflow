import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(MaterialApp(
      title: 'FeeFlow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF3478F6), useMaterial3: true),
      darkTheme: ThemeData(colorSchemeSeed: const Color(0xFF3478F6), brightness: Brightness.dark, useMaterial3: true),
      home: const Home(),
    ));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<Map<String, dynamic>> students = [];
  SharedPreferences? prefs;
  String search = '';

  String get month => DateTime.now().toIso8601String().substring(0, 7);
  String get today => DateTime.now().toIso8601String().substring(0, 10);

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final list = (jsonDecode(p.getString('students') ?? '[]') as List).cast<Map<String, dynamic>>();
    setState(() {
      prefs = p;
      students = list;
    });
  }

  Future<void> save() async {
    setState(() {});
    final ok = await prefs!.setString('students', jsonEncode(students));
    if (!ok) message('Save nahi hua');
  }

  void message(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  int paid(Map s) => (s['payments'] as List)
      .where((p) => p['month'] == month && p['cancelled'] != true)
      .fold(0, (sum, p) => sum + (p['amount'] as int));
  int due(Map s) => (s['fee'] as int) - paid(s);

  Future<List<String>?> ask(String title, List<String> labels, Set<int> numbers) {
    final fields = [for (final _ in labels) TextEditingController()];
    return showDialog<List<String>>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < labels.length; i++)
              TextField(
                controller: fields[i],
                decoration: InputDecoration(labelText: labels[i]),
                keyboardType: numbers.contains(i) ? TextInputType.number : TextInputType.text,
                inputFormatters: numbers.contains(i)
                    ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)]
                    : null,
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, [for (final f in fields) f.text.trim()]),
              child: const Text('Save')),
        ],
      ),
    );
  }

  Future<void> addStudent() async {
    final v = await ask('Naya student', ['Naam', 'Class', 'Parent phone', 'Monthly fee (Rs)'], {2, 3});
    if (v == null) return;
    final fee = int.tryParse(v[3]) ?? 0;
    if (v[0].isEmpty || fee <= 0) return message('Naam aur fee zaroori hain');
    students.add({'name': v[0], 'class': v[1], 'phone': v[2], 'fee': fee, 'payments': []});
    await save();
  }

  Future<void> pay(Map<String, dynamic> s) async {
    final v = await ask('Payment: baqi Rs ${due(s)}', ['Raqam (Rs)', 'Tareeqa (Cash, JazzCash...)'], {0});
    if (v == null) return;
    final amount = int.tryParse(v[0]) ?? 0;
    if (amount <= 0 || amount > due(s)) return message('Raqam durust nahi');
    (s['payments'] as List).add({'amount': amount, 'method': v[1].isEmpty ? 'Cash' : v[1], 'date': today, 'month': month});
    await save();
  }

  Future<bool> confirm(String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(content: Text(text), actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Nahi')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Haan')),
        ]),
      ) ??
      false;

  void history(Map<String, dynamic> s) {
    showModalBottomSheet(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          ListTile(title: Text(s['name']), subtitle: Text('Parent: ${s['phone']}')),
          for (final p in (s['payments'] as List).reversed)
            ListTile(
              title: Text('Rs ${p['amount']} (${p['method']})'),
              subtitle: Text(p['cancelled'] == true ? '${p['date']}, cancelled' : '${p['date']}'),
              trailing: p['cancelled'] == true
                  ? null
                  : TextButton(
                      child: const Text('Cancel payment'),
                      onPressed: () async {
                        if (!await confirm('Ye payment cancel karein?')) return;
                        p['cancelled'] = true;
                        await save();
                        if (sheet.mounted) Navigator.pop(sheet);
                      }),
            ),
        ]),
      ),
    );
  }

  Widget total(String label, int value) => Expanded(
      child: Card(
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [Text(label), Text('Rs $value', style: Theme.of(context).textTheme.titleLarge)]))));

  @override
  Widget build(BuildContext context) {
    if (prefs == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final shown = students.where((s) => (s['name'] as String).toLowerCase().contains(search.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(title: Text('FeeFlow ($month)')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: addStudent, icon: const Icon(Icons.person_add), label: const Text('Student')),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
        Row(children: [
          total('Jama', students.fold(0, (a, s) => a + paid(s))),
          total('Baqi', students.fold(0, (a, s) => a + due(s))),
        ]),
        TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Student search'),
            onChanged: (t) => setState(() => search = t)),
        if (shown.isEmpty) const Padding(padding: EdgeInsets.all(32), child: Text('Koi student nahi', textAlign: TextAlign.center)),
        for (final s in shown)
          ListTile(
            title: Text(s['name']),
            subtitle: Text('Class ${s['class']}, baqi Rs ${due(s)}'),
            onTap: () => history(s),
            trailing: due(s) <= 0
                ? const Icon(Icons.check_circle, color: Colors.green)
                : FilledButton(onPressed: () => pay(s), child: const Text('Pay')),
          ),
      ]),
    );
  }
}
