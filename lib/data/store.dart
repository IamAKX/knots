import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A Firestore record: id + raw map with typed helpers.
class Rec {
  Rec(this.id, this.d);
  final String id;
  final Map<String, dynamic> d;

  String s(String k) => (d[k] ?? '').toString();
  double n(String k) => (d[k] is num) ? (d[k] as num).toDouble() : 0;
  bool b(String k) => d[k] == true;
  DateTime? dt(String k) =>
      d[k] is Timestamp ? (d[k] as Timestamp).toDate() : null;
  String get side {
    final v = s('side');
    return v.isEmpty ? 'shared' : v;
  }

  DateTime get created => dt('createdAt') ?? DateTime.now();
}

class Session {
  const Session(this.weddingId, this.side, this.name);
  final String weddingId;
  final String side; // groom | bride
  final String name;
}

final prefsProvider = Provider<SharedPreferences>(
  (_) => throw UnimplementedError(),
);

class SessionNotifier extends Notifier<Session?> {
  @override
  Session? build() {
    final p = ref.read(prefsProvider);
    final w = p.getString('wid');
    if (w == null) return null;
    return Session(
      w,
      p.getString('side') ?? 'groom',
      p.getString('name') ?? '',
    );
  }

  Future<void> set(Session s) async {
    final p = ref.read(prefsProvider);
    await p.setString('wid', s.weddingId);
    await p.setString('side', s.side);
    await p.setString('name', s.name);
    state = s;
  }

  Future<void> clear() async {
    await ref.read(prefsProvider).remove('wid');
    state = null;
  }
}

final sessionProvider = NotifierProvider<SessionNotifier, Session?>(
  SessionNotifier.new,
);

class ThemeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final v = ref.read(prefsProvider).getString('theme');
    return ThemeMode.values.firstWhere(
      (e) => e.name == v,
      orElse: () => ThemeMode.system,
    );
  }

  void set(ThemeMode m) {
    ref.read(prefsProvider).setString('theme', m.name);
    state = m;
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, ThemeMode>(
  ThemeNotifier.new,
);

final _db = FirebaseFirestore.instance;

DocumentReference<Map<String, dynamic>> _wref(String id) =>
    _db.collection('weddings').doc(id);

/// Wedding header document (names, date, budget).
final weddingProvider = StreamProvider<Rec?>((ref) {
  final s = ref.watch(sessionProvider);
  if (s == null) return const Stream.empty();
  return _wref(s.weddingId)
      .snapshots()
      .map((d) => d.exists ? Rec(d.id, d.data()!) : null);
});

const toBuy = 'To be purchased';
const partPaid = 'Partially paid';
const fullyPaid = 'Paid';

/// Payment status of a shopping item. Items saved before statuses existed only
/// have the "purchased" flag.
String shopStatus(Rec r) {
  if (r.s('status').isNotEmpty) return r.s('status');
  if (r.b('purchased')) return fullyPaid;
  return r.n('advance') > 0 ? partPaid : toBuy;
}

/// Actual price once known, otherwise the estimate.
double shopPrice(Rec r) => r.n('actual') > 0 ? r.n('actual') : r.n('estimate');

/// Actual minus estimated price; null unless both are known and differ.
double? shopDelta(Rec r) {
  final est = r.n('estimate'), act = r.n('actual');
  return est > 0 && act > 0 && est != act ? act - est : null;
}

/// Shopping totals over the items that have both prices, so the two sums are
/// comparable. [listed] is the estimate of the whole list.
({double estimated, double actual, double listed, int compared}) shopTotals(
  Iterable<Rec> items,
) {
  var estimated = 0.0, actual = 0.0, listed = 0.0, compared = 0;
  for (final r in items) {
    final est = r.n('estimate'), act = r.n('actual');
    listed += est;
    if (est > 0 && act > 0) {
      estimated += est;
      actual += act;
      compared++;
    }
  }
  return (
    estimated: estimated,
    actual: actual,
    listed: listed,
    compared: compared,
  );
}

/// Money paid so far on a shopping item.
double shopPaid(Rec r) => switch (shopStatus(r)) {
  fullyPaid => shopPrice(r),
  partPaid => r.n('advance'),
  _ => 0,
};

/// The read-only expense line for a shopping item.
Rec expenseOf(Rec r) {
  final status = shopStatus(r);
  final paid = shopPaid(r);
  return Rec(r.id, {
    'title': r.s('item'),
    'amount': max(shopPrice(r), paid),
    'paid': paid,
    'status': status == toBuy ? 'Pending' : status,
    'category': r.s('category').isEmpty ? 'Misc' : r.s('category'),
    'side': r.side,
    'vendor': r.s('store'),
    'date': paid > 0 ? r.d['paidOn'] ?? r.d['createdAt'] : null,
    'createdAt': r.d['createdAt'],
  });
}

/// Money paid so far to a vendor. Shortlisted vendors are not committed yet.
double vendorPaid(Rec r) => switch (r.s('status')) {
  fullyPaid => max(r.n('quote'), r.n('advance')),
  'Booked' => r.n('advance'),
  _ => 0,
};

/// The read-only expense line for a booked or paid vendor.
Rec vendorExpenseOf(Rec r) {
  final paid = vendorPaid(r);
  final total = max(r.n('quote'), paid);
  return Rec(r.id, {
    'title': r.s('name'),
    'amount': total,
    'paid': paid,
    'status': r.s('status') == fullyPaid || (total > 0 && paid >= total)
        ? fullyPaid
        : paid > 0
        ? partPaid
        : 'Pending',
    'category': r.s('category').isEmpty ? 'Misc' : r.s('category'),
    'side': r.side,
    'vendor': r.s('name'),
    'date': paid > 0 ? r.d['paidOn'] ?? r.d['createdAt'] : null,
    'createdAt': r.d['createdAt'],
  });
}

/// All expense lines: every shopping item plus every committed vendor.
List<Rec> buildExpenses(List<Rec> purchases, List<Rec> vendors) => [
  ...purchases.map(expenseOf),
  for (final v in vendors)
    if (v.s('status') == 'Booked' || v.s('status') == fullyPaid)
      vendorExpenseOf(v),
]..sort((a, b) => b.created.compareTo(a.created));

/// Money paid on a shopping item or vendor record.
double _paidOn(String col, Rec r) => switch (col) {
  'purchases' => shopPaid(r),
  'vendors' => vendorPaid(r),
  _ => 0,
};

/// Live list of a sub-collection, newest first. Expenses are not stored: they
/// are derived from shopping and vendors, so they always agree.
final StreamProviderFamily<List<Rec>, String> colProvider =
    StreamProvider.family<List<Rec>, String>((ref, col) {
      final s = ref.watch(sessionProvider);
      if (s == null) return const Stream.empty();
      if (col == 'expenses') {
        final p = ref.watch(colProvider('purchases')).value;
        final v = ref.watch(colProvider('vendors')).value;
        if (p == null || v == null) return const Stream.empty();
        return Stream.value(buildExpenses(p, v));
      }
      return _wref(s.weddingId)
          .collection(col)
          .limit(1000)
          .snapshots()
          .map((q) {
            var l = q.docs.map((d) => Rec(d.id, d.data())).toList();
            l.sort((a, b) => b.created.compareTo(a.created));
            if (col == 'purchases') {
              l = [
                for (final r in l) Rec(r.id, {...r.d, 'status': shopStatus(r)}),
              ];
            }
            return l;
          });
    });

List<Rec> listOf(WidgetRef ref, String col) =>
    ref.watch(colProvider(col)).value ?? const [];

const _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
String _four(String name, Random r) {
  final l = name.toUpperCase().replaceAll(RegExp('[^A-Z]'), '');
  final p = l.length >= 4 ? l.substring(0, 4) : l;
  return p +
      List.generate(4 - p.length, (_) => _alphabet[r.nextInt(26)]).join();
}

/// 8 letters: first 4 of the bride's name + first 4 of the groom's name
/// (e.g. Alice + Bob -> ALICBOBX; short names are padded with random letters).
String newCode(String bride, String groom) {
  final r = Random.secure();
  return _four(bride, r) + _four(groom, r);
}

class Repo {
  Repo(this.ref);
  final Ref ref;
  Session get _s => ref.read(sessionProvider)!;
  CollectionReference<Map<String, dynamic>> _c(String col) =>
      _wref(_s.weddingId).collection(col);

  Future<String> createWedding({
    required String groom,
    required String bride,
    required DateTime date,
    required double budget,
    required String side,
    required String myName,
  }) async {
    // Keep the code unique and 8 characters: on a clash the number replaces
    // the last letters (ALICBOBX -> ALICBOB1, ALICBOB2 ... ALICBO10).
    final base = newCode(bride, groom);
    var id = base;
    for (var i = 1; (await _wref(id).get()).exists; i++) {
      final n = '$i';
      id = base.substring(0, 8 - n.length) + n;
    }
    await _wref(id).set({
      'groomName': groom,
      'brideName': bride,
      'date': Timestamp.fromDate(date),
      'totalBudget': budget,
      'currency': 'INR',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await ref.read(sessionProvider.notifier).set(Session(id, side, myName));
    return id;
  }

  Future<bool> joinWedding(String code, String side, String name) async {
    final id = code.trim().toUpperCase();
    if (id.length < 6) return false;
    // Timeout lives here (not at the call site) so a slow read throws before
    // the session is set — otherwise it would log in after the error shows.
    final d = await _wref(id).get().timeout(const Duration(seconds: 25));
    if (!d.exists) return false;
    await ref.read(sessionProvider.notifier).set(Session(id, side, name));
    return true;
  }

  Future<void> updateWedding(Map<String, dynamic> data) =>
      _wref(_s.weddingId).update(data);

  /// Adds a record and returns its id (generated locally, so it's known
  /// before the write reaches the server).
  Future<String> add(String col, Map<String, dynamic> data) async {
    final doc = _c(col).doc();
    await doc.set({
      ...data,
      if (_paidOn(col, Rec(doc.id, data)) > 0) 'paidOn': Timestamp.now(),
      'createdBy': _s.name,
      'createdBySide': _s.side,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  Future<void> update(
    String col,
    String id,
    Map<String, dynamic> data, {
    Rec? before,
  }) => _c(col).doc(id).update({
    ...data,
    // Date of the first payment, used for "Spending over time".
    if (before != null &&
        _paidOn(col, before) <= 0 &&
        _paidOn(col, Rec(id, {...before.d, ...data})) > 0)
      'paidOn': Timestamp.now(),
    'updatedAt': FieldValue.serverTimestamp(),
  });

  Future<void> remove(String col, String id) => _c(col).doc(id).delete();

  /// Used by "Undo" after delete.
  Future<void> restore(String col, Rec r) => _c(col).doc(r.id).set(r.d);

  static const _cols = [
    'expenses',
    'budget',
    'tasks',
    'purchases',
    'guests',
    'menu',
    'gifts',
    'vendors',
  ];

  /// Deletes every record in every section of the current wedding.
  Future<void> clearAll() async {
    for (final col in _cols) {
      final snap = await _c(col).get();
      for (var i = 0; i < snap.docs.length; i += 400) {
        final batch = _db.batch();
        for (final d in snap.docs.skip(i).take(400)) {
          batch.delete(d.reference);
        }
        await batch.commit();
      }
    }
  }
}

final repoProvider = Provider<Repo>((ref) => Repo(ref));
