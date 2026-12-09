import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/statement.dart';
import '../models/transaction.dart';
import '../utils/format.dart';

const _purple = PdfColor.fromInt(0xFF7C3AED);
const _muted = PdfColor.fromInt(0xFF6B6B80);

/// [statement] as an A4 PDF: totals, then every transaction with who it was
/// with, debit and credit columns, and the balance MTN reported after it.
Future<Uint8List> buildStatementPdf(
  Statement statement, {
  required String account,
  required DateTime generatedAt,
}) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Manrope-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Manrope-Bold.ttf'),
  );
  final day = DateFormat('d MMM y');
  final doc = pw.Document(
    title: '$account report',
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (context) => pw.Text(
        'Generated ${DateFormat('d MMM y, HH:mm').format(generatedAt)} '
        'from your MTN SMS. Page ${context.pageNumber} of '
        '${context.pagesCount}',
        style: const pw.TextStyle(fontSize: 8, color: _muted),
      ),
      build: (context) => [
        pw.Text(
          'MY MOMO WALLET',
          style: const pw.TextStyle(
            fontSize: 9,
            color: _purple,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          '$account report',
          style:
              const pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          '${day.format(statement.start)} to ${day.format(statement.lastDay)}',
          style: const pw.TextStyle(color: _muted),
        ),
        pw.SizedBox(height: 18),
        _totals(statement),
        pw.SizedBox(height: 18),
        if (statement.items.isEmpty)
          pw.Text('No $account transactions in this period.')
        else
          pw.TableHelper.fromTextArray(
            headers: ['Date', 'Details', 'Type', 'Debit', 'Credit', 'Balance'],
            data: [
              for (final t in statement.items) _row(t),
              [
                '',
                'Total',
                '',
                formatAmount(statement.debit),
                formatAmount(statement.credit),
                '',
              ],
            ],
            headerStyle: const pw.TextStyle(
              fontSize: 9,
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
            ),
            headerDecoration: const pw.BoxDecoration(color: _purple),
            cellStyle: const pw.TextStyle(fontSize: 9),
            columnWidths: const {
              0: pw.FixedColumnWidth(62),
              1: pw.FlexColumnWidth(),
              2: pw.FixedColumnWidth(58),
              3: pw.FixedColumnWidth(62),
              4: pw.FixedColumnWidth(62),
              5: pw.FixedColumnWidth(66),
            },
            cellAlignments: const {
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
              5: pw.Alignment.centerRight,
            },
            oddRowDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFF4F1FD),
            ),
          ),
      ],
    ),
  );
  return doc.save();
}

List<String> _row(Transaction t) {
  final balance = t.balance;
  final amount = formatAmount(t.amount);
  return [
    DateFormat('d MMM HH:mm').format(t.date),
    counterpartyOf(t),
    kindOf(t),
    t.isIncoming ? '' : amount,
    t.isIncoming ? amount : '',
    balance == null ? '' : formatAmount(balance),
  ];
}

pw.Widget _totals(Statement statement) {
  final net = statement.net;
  final lines = [
    ('Money in (credit)', '+${formatAmount(statement.credit)}'),
    ('Money out (debit)', '-${formatAmount(statement.debit)}'),
    ('Fees', '-${formatAmount(statement.fees)}'),
    ('Net', '${net < 0 ? '-' : '+'}${formatAmount(net.abs())} RWF'),
  ];
  return pw.Column(
    children: [
      for (final (label, value) in lines)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
            children: [
              pw.Expanded(child: pw.Text(label)),
              pw.Text(
                value,
                style: pw.TextStyle(
                  fontWeight: label == 'Net' ? pw.FontWeight.bold : null,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}
