import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/env.dart';
import '../../core/formatters.dart';
import '../../data/models/registration_models.dart';

class DocumentPdfService {
  const DocumentPdfService._();

  static Future<Uint8List> buildReceiptPdf({
    required RegistrationDetails details,
    required RegistrationDocumentItem receiptDoc,
  }) async {
    final pdf = pw.Document();
    final ref = receiptDoc.metadata['provider_ref']?.toString() ?? receiptDoc.verificationCode;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) => pw.Padding(
          padding: const pw.EdgeInsets.all(24),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'REÇU DE PAIEMENT D\'INSCRIPTION',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 6),
              pw.Text(details.institutionName),
              pw.Divider(),
              pw.SizedBox(height: 12),
              pw.Text('Manifestation : ${details.eventTitle}',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text('Lieu : ${details.eventVenue}'),
              pw.Text('Date : ${AppFormatters.formatDate(details.eventStartsAt)}'),
              pw.SizedBox(height: 14),
              pw.Text('Participant : ${details.fullName}'),
              pw.Text('Catégorie : ${details.categoryName}'),
              pw.Text('Montant payé : ${AppFormatters.formatDzd(details.amountDue)}'),
              pw.Text('Référence transaction : $ref'),
              pw.Text('Date d\'émission : ${AppFormatters.formatDateTime(receiptDoc.createdAt)}'),
              pw.SizedBox(height: 20),
              pw.Text('Document généré automatiquement - Aucune donnée bancaire conservée.',
                  style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
            ],
          ),
        ),
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> buildBadgePdf({
    required RegistrationDetails details,
    required RegistrationDocumentItem badgeDoc,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        build: (context) => pw.Center(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.blue900, width: 2),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text('BADGE PARTICIPANT',
                    style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 6),
                pw.Text(details.eventTitle,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 16),
                pw.Text(details.fullName,
                    style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 6),
                pw.Text('Catégorie : ${details.categoryName}',
                    style: const pw.TextStyle(fontSize: 13)),
                pw.SizedBox(height: 18),
                // QR contains ONLY the 128-bit random verification code (no personal data)
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: badgeDoc.verificationCode,
                  width: 140,
                  height: 140,
                ),
                pw.SizedBox(height: 8),
                pw.Text(badgeDoc.verificationCode,
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              ],
            ),
          ),
        ),
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> buildAttestationPdf({
    required RegistrationDetails details,
    required RegistrationDocumentItem attestationDoc,
  }) async {
    final pdf = pw.Document();
    final base = Env.publicBaseUrl.replaceAll(RegExp(r'/$'), '');
    final verifyUrl = '$base/web-public/verify.html?c=${Uri.encodeComponent(attestationDoc.verificationCode)}';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        build: (context) => pw.Container(
          padding: const pw.EdgeInsets.all(28),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.teal800, width: 3),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                children: [
                  pw.Text(details.institutionName, style: const pw.TextStyle(fontSize: 13)),
                  pw.SizedBox(height: 10),
                  pw.Text(
                    'ATTESTATION DE PARTICIPATION',
                    style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
                  ),
                ],
              ),
              pw.Column(
                children: [
                  pw.Text('Il est attesté que', style: const pw.TextStyle(fontSize: 14)),
                  pw.SizedBox(height: 8),
                  pw.Text(
                    details.fullName,
                    style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
                  ),
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'a pris part en qualité de ${details.categoryName} à la manifestation scientifique :',
                    style: const pw.TextStyle(fontSize: 13),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    details.eventTitle,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    'Tenue à ${details.eventVenue} du ${AppFormatters.formatDate(details.eventStartsAt)} au ${AppFormatters.formatDate(details.eventEndsAt)}',
                    style: const pw.TextStyle(fontSize: 12),
                  ),
                ],
              ),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Vérification publique en ligne :', style: const pw.TextStyle(fontSize: 10)),
                      pw.Text(verifyUrl, style: const pw.TextStyle(fontSize: 9)),
                      pw.Text('Code : ${attestationDoc.verificationCode}',
                          style: const pw.TextStyle(fontSize: 9)),
                    ],
                  ),
                  pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: verifyUrl,
                    width: 85,
                    height: 85,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    return pdf.save();
  }
}
