/// Petits formats d'affichage partagés.

String fcfa(int valeur, {bool cfa = false}) {
  final s = valeur.abs().toString();
  final b = StringBuffer(valeur < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return cfa ? '$b F CFA' : '$b F';
}

String dateHeure(DateTime d) {
  final n = DateTime.now();
  final h =
      '${d.hour.toString().padLeft(2, '0')}h${d.minute.toString().padLeft(2, '0')}';
  if (d.year == n.year && d.month == n.month && d.day == n.day) {
    return 'Aujourd\'hui, $h';
  }
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} à $h';
}

/// 0197000000 -> 01 97 00 00 00
String telephoneLisible(String t) {
  final b = StringBuffer();
  for (var i = 0; i < t.length; i++) {
    if (i > 0 && i % 2 == 0) b.write(' ');
    b.write(t[i]);
  }
  return b.toString();
}
