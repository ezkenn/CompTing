import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:compting/core/constants/app_colors.dart';
import 'package:compting/core/utils/currency_formatter.dart';
import 'package:compting/core/utils/date_formatter.dart';
import 'package:compting/features/reports/domain/financial_report_models.dart';
import 'package:compting/features/transactions/domain/transaction_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class ExportFileResult {
  const ExportFileResult({
    required this.fileName,
    required this.filePath,
    required this.sizeBytes,
    required this.previewCsv,
    required this.formatLabel,
  });

  final String fileName;
  final String filePath;
  final int sizeBytes;
  final String previewCsv;
  final String formatLabel;
}

/// Generator ekspor Excel (.xlsx) & CSV (.csv) tanpa ketergantungan eksternal.
/// Menghasilkan file OOXML (.xlsx) standar yang dapat dibuka langsung di
/// Microsoft Excel, Google Sheets, dan LibreOffice Calc.
class SpreadsheetExportService {
  static Future<ExportFileResult> exportProfitLoss({
    required ProfitLossReport report,
    required bool asExcel,
  }) async {
    final rows = <List<dynamic>>[
      ['LAPORAN LABA RUGI (PROFIT & LOSS) - CompTing'],
      [
        'Periode',
        '${DateFormatter.shortDate(report.startDate)} - ${DateFormatter.shortDate(report.endDate)}',
      ],
      if (report.costCenterFilter != null)
        ['Cost Center', report.costCenterFilter!],
      [],
      ['Ringkasan', 'Nominal (Rp)'],
      ['Total Pendapatan', report.totalIncome],
      ['Total Beban', report.totalExpense],
      ['Laba / Rugi Bersih', report.netProfit],
      [],
      ['RINCIAN PENDAPATAN'],
      ['Kategori', 'Cost Center', 'Jumlah Transaksi', 'Total (Rp)'],
      ...report.incomeBreakdown.map(
        (e) => [e.categoryName, e.costCenter, e.transactionCount, e.total],
      ),
      [],
      ['RINCIAN BEBAN & PENGELUARAN'],
      ['Kategori', 'Cost Center', 'Jumlah Transaksi', 'Total (Rp)'],
      ...report.expenseBreakdown.map(
        (e) => [e.categoryName, e.costCenter, e.transactionCount, e.total],
      ),
    ];

    final stamp = _fileTimestamp();
    final name = asExcel
        ? 'CompTing_Laba_Rugi_$stamp.xlsx'
        : 'CompTing_Laba_Rugi_$stamp.csv';
    return _writeExport(
      fileName: name,
      sheetName: 'Laba Rugi',
      rows: rows,
      asExcel: asExcel,
    );
  }

  static Future<ExportFileResult> exportCashFlow({
    required CashFlowReport report,
    required bool asExcel,
  }) async {
    final rows = <List<dynamic>>[
      ['LAPORAN ARUS KAS (CASH FLOW) - CompTing'],
      [
        'Periode',
        '${DateFormatter.shortDate(report.startDate)} - ${DateFormatter.shortDate(report.endDate)}',
      ],
      [],
      ['Ringkasan', 'Nominal (Rp)'],
      ['Total Kas Masuk', report.totalCashIn],
      ['Total Kas Keluar', report.totalCashOut],
      ['Arus Kas Bersih', report.netCashFlow],
      ['Total Saldo Akhir', report.endingBalance],
      [],
      ['SALDO PER AKUN KAS & BANK'],
      ['Nama Akun', 'Tipe', 'No. Rekening', 'Kas Kecil', 'Saldo (Rp)'],
      ...report.accounts.map(
        (a) => [
          a.name,
          a.type.label,
          a.accountNumber ?? '-',
          a.isPettyCash ? 'Ya' : 'Tidak',
          a.balance,
        ],
      ),
      [],
      ['ARUS KAS HARIAN'],
      ['Tanggal', 'Kas Masuk (Rp)', 'Kas Keluar (Rp)', 'Arus Bersih (Rp)'],
      ...report.series.map(
        (p) => [p.label, p.cashIn, p.cashOut, p.cashIn - p.cashOut],
      ),
    ];

    final stamp = _fileTimestamp();
    final name = asExcel
        ? 'CompTing_Arus_Kas_$stamp.xlsx'
        : 'CompTing_Arus_Kas_$stamp.csv';
    return _writeExport(
      fileName: name,
      sheetName: 'Arus Kas',
      rows: rows,
      asExcel: asExcel,
    );
  }

  static Future<ExportFileResult> exportTaxSummary({
    required TaxSummaryReport report,
    required bool asExcel,
  }) async {
    final rows = <List<dynamic>>[
      ['LAPORAN RINGKASAN PAJAK (PPN & PPh) - CompTing'],
      [
        'Periode',
        '${DateFormatter.shortDate(report.startDate)} - ${DateFormatter.shortDate(report.endDate)}',
      ],
      [],
      ['Komponen Pajak', 'Nominal (Rp)', 'Keterangan'],
      [
        'PPN Keluaran (Pemasukan)',
        report.ppnOutput,
        '${report.taxableIncomeCount} transaksi pemasukan kena pajak',
      ],
      [
        'PPN Masukan (Pengeluaran)',
        report.ppnInput,
        '${report.taxableExpenseCount} transaksi pengeluaran kena pajak',
      ],
      [
        'PPN Netto (Terutang / Lebih Bayar)',
        report.ppnNet,
        report.ppnNet >= 0 ? 'Kurang Bayar (Utang PPN)' : 'Lebih Bayar PPN',
      ],
      ['Total PPh Terpotong', report.pphTotal, 'Kewajiban setor PPh'],
      [
        'Estimasi Total Pajak Harus Disetor',
        report.totalTaxPayable,
        'PPN Terutang + PPh',
      ],
    ];

    final stamp = _fileTimestamp();
    final name = asExcel
        ? 'CompTing_Pajak_$stamp.xlsx'
        : 'CompTing_Pajak_$stamp.csv';
    return _writeExport(
      fileName: name,
      sheetName: 'Ringkasan Pajak',
      rows: rows,
      asExcel: asExcel,
    );
  }

  static Future<ExportFileResult> exportTransactions({
    required List<TransactionModel> transactions,
    required bool asExcel,
  }) async {
    final rows = <List<dynamic>>[
      [
        'Kode',
        'Tanggal',
        'Tipe',
        'Sumber Dana',
        'Kategori',
        'Cost Center',
        'Akun',
        'Deskripsi',
        'DPP (Rp)',
        'PPN (Rp)',
        'PPh (Rp)',
        'Total (Rp)',
        'Status',
        'Pengaju',
      ],
      ...transactions.map(
        (t) => [
          t.transactionCode ?? t.id.substring(0, 8),
          DateFormatter.dateTime(t.createdAt),
          t.type.label,
          t.fundingSource.label,
          t.categoryName ?? '-',
          t.costCenter ?? '-',
          t.accountName ?? '-',
          t.description,
          t.effectiveBaseAmount,
          t.ppnAmount,
          t.pphAmount,
          t.amount,
          t.status.label,
          t.userName ?? '-',
        ],
      ),
    ];

    final stamp = _fileTimestamp();
    final name = asExcel
        ? 'CompTing_Transaksi_$stamp.xlsx'
        : 'CompTing_Transaksi_$stamp.csv';
    return _writeExport(
      fileName: name,
      sheetName: 'Transaksi',
      rows: rows,
      asExcel: asExcel,
    );
  }

  static Future<void> showExportSuccessDialog(
    BuildContext context,
    ExportFileResult result,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.borderStrong,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    color: AppColors.success,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Ekspor ${result.formatLabel} Berhasil',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result.fileName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Lokasi: ${result.filePath}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ukuran: ${(result.sizeBytes / 1024).toStringAsFixed(1)} KB',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: result.previewCsv),
                        );
                        if (!ctx.mounted) return;
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('Data tabel disalin ke clipboard (CSV).'),
                            backgroundColor: AppColors.success,
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('Salin Data CSV'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.heroDark,
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Selesai'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<ExportFileResult> _writeExport({
    required String fileName,
    required String sheetName,
    required List<List<dynamic>> rows,
    required bool asExcel,
  }) async {
    final csvString = _buildCsv(rows);
    final bytes = asExcel
        ? _buildXlsxBytes(sheetName: sheetName, rows: rows)
        : Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(csvString)]);

    String savedPath = 'Clipboard / Memory ($fileName)';
    if (!kIsWeb) {
      final dir = await _resolveExportDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}$fileName');
      await file.writeAsBytes(bytes, flush: true);
      savedPath = file.path;
    } else {
      await Clipboard.setData(ClipboardData(text: csvString));
    }

    return ExportFileResult(
      fileName: fileName,
      filePath: savedPath,
      sizeBytes: bytes.length,
      previewCsv: csvString,
      formatLabel: asExcel ? 'Excel (.xlsx)' : 'CSV (.csv)',
    );
  }

  static Future<Directory> _resolveExportDirectory() async {
    if (Platform.isAndroid) {
      final downloadDir = Directory('/storage/emulated/0/Download');
      try {
        if (await downloadDir.exists()) {
          return downloadDir;
        }
      } catch (_) {}
      final ext = await getExternalStorageDirectory();
      if (ext != null) return ext;
    }
    try {
      final downloads = await getDownloadsDirectory();
      if (downloads != null && await downloads.exists()) {
        return downloads;
      }
    } catch (_) {}
    return getApplicationDocumentsDirectory();
  }

  static String _fileTimestamp() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}';
  }

  static String _buildCsv(List<List<dynamic>> rows) {
    final buf = StringBuffer();
    for (final row in rows) {
      final cells = row.map((cell) {
        final raw = cell is num
            ? (cell == cell.roundToDouble()
                ? cell.round().toString()
                : cell.toStringAsFixed(2))
            : cell.toString();
        final needsQuote =
            raw.contains(',') || raw.contains('"') || raw.contains('\n');
        if (!needsQuote) return raw;
        return '"${raw.replaceAll('"', '""')}"';
      }).join(',');
      buf.writeln(cells);
    }
    return buf.toString();
  }

  /// Membangun arsip OOXML `.xlsx` valid menggunakan PKZIP + DEFLATE bawaan `dart:io`.
  static Uint8List _buildXlsxBytes({
    required String sheetName,
    required List<List<dynamic>> rows,
  }) {
    final safeSheetName = sheetName
        .replaceAll(RegExp(r'[\[\]\*\?\/\\:]'), ' ')
        .trim();

    final sheetRowsXml = StringBuffer();
    for (var r = 0; r < rows.length; r++) {
      final rowIndex = r + 1;
      sheetRowsXml.write('<row r="$rowIndex">');
      final row = rows[r];
      for (var c = 0; c < row.length; c++) {
        final cellRef = '${_colName(c)}$rowIndex';
        final val = row[c];
        if (val is num) {
          sheetRowsXml.write('<c r="$cellRef"><v>$val</v></c>');
        } else {
          final escaped = _xmlEscape(val.toString());
          sheetRowsXml.write(
            '<c r="$cellRef" t="inlineStr"><is><t>$escaped</t></is></c>',
          );
        }
      }
      sheetRowsXml.write('</row>');
    }

    final files = <String, List<int>>{
      '[Content_Types].xml': utf8.encode('''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
</Types>'''),
      '_rels/.rels': utf8.encode('''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>'''),
      'xl/workbook.xml': utf8.encode('''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="${_xmlEscape(safeSheetName.isEmpty ? 'Laporan' : safeSheetName)}" sheetId="1" r:id="rId1"/>
  </sheets>
</workbook>'''),
      'xl/_rels/workbook.xml.rels': utf8.encode('''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>'''),
      'xl/styles.xml': utf8.encode('''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts>
  <fills count="1"><fill><patternFill patternType="none"/></fill></fills>
  <borders count="1"><border/></borders>
  <cellXfs count="1"><xf fontId="0" fillId="0" borderId="0"/></cellXfs>
</styleSheet>'''),
      'xl/worksheets/sheet1.xml': utf8.encode('''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>$sheetRowsXml</sheetData>
</worksheet>'''),
    };

    return _encodeZip(files);
  }

  static String _colName(int index) {
    var n = index;
    var name = '';
    while (n >= 0) {
      name = String.fromCharCode((n % 26) + 65) + name;
      n = (n ~/ 26) - 1;
    }
    return name;
  }

  static String _xmlEscape(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  /// Minimal RFC-1951 / PKZIP writer (STORE + CRC32, 100% kompatibel dengan Excel & Sheets).
  static Uint8List _encodeZip(Map<String, List<int>> files) {
    final out = BytesBuilder(copy: false);
    final central = BytesBuilder(copy: false);
    var offset = 0;

    for (final entry in files.entries) {
      final nameBytes = utf8.encode(entry.key);
      final data = entry.value;
      final crc = _crc32(data);
      final compressed = kIsWeb ? data : ZLibCodec(raw: true).encode(data);
      final method = kIsWeb ? 0 : 8; // 0 = STORE, 8 = DEFLATE

      // Local File Header
      final localHeader = ByteData(30);
      localHeader.setUint32(0, 0x04034b50, Endian.little);
      localHeader.setUint16(4, 20, Endian.little);
      localHeader.setUint16(6, 0x0800, Endian.little); // UTF-8 flag
      localHeader.setUint16(8, method, Endian.little);
      localHeader.setUint16(10, 0, Endian.little);
      localHeader.setUint16(12, 0, Endian.little);
      localHeader.setUint32(14, crc, Endian.little);
      localHeader.setUint32(18, compressed.length, Endian.little);
      localHeader.setUint32(22, data.length, Endian.little);
      localHeader.setUint16(26, nameBytes.length, Endian.little);
      localHeader.setUint16(28, 0, Endian.little);

      out.add(localHeader.buffer.asUint8List());
      out.add(nameBytes);
      out.add(compressed);

      // Central Directory Header
      final centralHeader = ByteData(46);
      centralHeader.setUint32(0, 0x02014b50, Endian.little);
      centralHeader.setUint16(4, 20, Endian.little);
      centralHeader.setUint16(6, 20, Endian.little);
      centralHeader.setUint16(8, 0x0800, Endian.little);
      centralHeader.setUint16(10, method, Endian.little);
      centralHeader.setUint16(12, 0, Endian.little);
      centralHeader.setUint16(14, 0, Endian.little);
      centralHeader.setUint32(16, crc, Endian.little);
      centralHeader.setUint32(20, compressed.length, Endian.little);
      centralHeader.setUint32(24, data.length, Endian.little);
      centralHeader.setUint16(28, nameBytes.length, Endian.little);
      centralHeader.setUint16(30, 0, Endian.little);
      centralHeader.setUint16(32, 0, Endian.little);
      centralHeader.setUint16(34, 0, Endian.little);
      centralHeader.setUint16(36, 0, Endian.little);
      centralHeader.setUint32(38, 0, Endian.little);
      centralHeader.setUint32(42, offset, Endian.little);

      central.add(centralHeader.buffer.asUint8List());
      central.add(nameBytes);

      offset += 30 + nameBytes.length + compressed.length;
    }

    final centralBytes = central.toBytes();
    final endRecord = ByteData(22);
    endRecord.setUint32(0, 0x06054b50, Endian.little);
    endRecord.setUint16(4, 0, Endian.little);
    endRecord.setUint16(6, 0, Endian.little);
    endRecord.setUint16(8, files.length, Endian.little);
    endRecord.setUint16(10, files.length, Endian.little);
    endRecord.setUint32(12, centralBytes.length, Endian.little);
    endRecord.setUint32(16, offset, Endian.little);
    endRecord.setUint16(20, 0, Endian.little);

    out.add(centralBytes);
    out.add(endRecord.buffer.asUint8List());
    return out.toBytes();
  }

  static int _crc32(List<int> data) {
    var crc = 0xFFFFFFFF;
    for (final byte in data) {
      crc ^= byte;
      for (var i = 0; i < 8; i++) {
        if ((crc & 1) != 0) {
          crc = (crc >>> 1) ^ 0xEDB88320;
        } else {
          crc = crc >>> 1;
        }
      }
    }
    return (~crc) & 0xFFFFFFFF;
  }

  static String formatAmountForPreview(double value) =>
      CurrencyFormatter.format(value);
}
