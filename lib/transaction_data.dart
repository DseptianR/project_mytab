import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AppTransaction {
  final String? id;
  final String title;
  final String subtitle;
  final double amount;
  final String date;
  final String type;

  const AppTransaction({
    this.id,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.date,
    required this.type,
  });

  Map<String, dynamic> toMap() => {
    'title': title,
    'subtitle': subtitle,
    'amount': amount,
    'date': date,
    'type': type,
  };

  factory AppTransaction.fromMap(String id, Map<String, dynamic> map) =>
      AppTransaction(
        id: id,
        title: (map['title'] as String?) ?? '',
        subtitle: (map['subtitle'] as String?) ?? '',
        amount: (map['amount'] as num).toDouble(),
        date: (map['date'] as String?) ?? '',
        type: (map['type'] as String?) ?? 'expense',
      );
}

final ValueNotifier<List<AppTransaction>> globalTransactions =
    ValueNotifier<List<AppTransaction>>([]);

CollectionReference<Map<String, dynamic>>? _transactionCol() {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return null;
  return FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .collection('transactions');
}

Future<void> loadTransactions() async {
  final col = _transactionCol();
  if (col == null) {
    globalTransactions.value = [];
    return;
  }
  final snap = await col.orderBy('createdTimestamp', descending: true).get();
  globalTransactions.value = snap.docs
      .map((doc) => AppTransaction.fromMap(doc.id, doc.data()))
      .toList();
}

Future<void> addTransaction(AppTransaction t) async {
  final col = _transactionCol();
  if (col == null) return;
  final data = t.toMap();
  data['createdTimestamp'] = DateTime.now().millisecondsSinceEpoch;
  final ref = await col.add(data);
  final saved = AppTransaction.fromMap(ref.id, t.toMap());
  globalTransactions.value = [saved, ...globalTransactions.value];
}

Future<void> deleteTransaction(String id) async {
  final col = _transactionCol();
  if (col == null) return;
  await col.doc(id).delete();
  globalTransactions.value =
      globalTransactions.value.where((t) => t.id != id).toList();
}

String formatTodayDate() {
  final now = DateTime.now();
  const months = ['','Januari','Februari','Maret','April','Mei','Juni',
      'Juli','Agustus','September','Oktober','November','Desember'];
  return '${now.day} ${months[now.month]} ${now.year}';
}