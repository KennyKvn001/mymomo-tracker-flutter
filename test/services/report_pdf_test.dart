import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/models/statement.dart';
import 'package:momoapp/models/transaction.dart';
import 'package:momoapp/services/report_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('buildStatementPdf makes a PDF, with or without transactions', () async {
    final monday = DateTime(2026, 11, 30);
    final full = Statement.week([
      Transaction(
        amount: 1000,
        description: '*165*S*1000 RWF transferred to Jane DOE (250700000000)',
        date: DateTime(2026, 12, 1, 9),
        isIncoming: false,
        momoBalance: 5000,
      ),
    ], monday);
    for (final statement in [full, Statement.week(const [], monday)]) {
      final bytes = await buildStatementPdf(
        statement,
        account: 'MoMo',
        generatedAt: DateTime(2026, 12, 8),
      );
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    }
  });
}
