import 'dart:convert';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/order.dart';
import '../../models/sales_report_analytics.dart';
import 'formatters.dart';

class ExportHelper {
  ExportHelper._();

  static Future<Uint8List> buildOrderInvoicePdf({
    required OrderModel order,
    required String storeName,
    String? storeEmail,
    String? storeAddress,
  }) async {
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    storeName,
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.deepOrange,
                    ),
                  ),
                  if (storeAddress != null && storeAddress.isNotEmpty)
                    pw.Text(storeAddress, style: const pw.TextStyle(fontSize: 10)),
                  if (storeEmail != null && storeEmail.isNotEmpty)
                    pw.Text(storeEmail, style: const pw.TextStyle(fontSize: 10)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'ORDER INVOICE',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text('Order #: ${order.orderNumber}'),
                  pw.Text('Date: ${AppFormatters.dateTime(order.createdAt)}'),
                  pw.Text('Status: ${order.status.toUpperCase()}'),
                  pw.Text(
                    'Payment: ${order.paymentMethod.toUpperCase()} (${order.paymentStatus.toUpperCase()})',
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Divider(),
          pw.SizedBox(height: 10),
          pw.Text(
            'Bill / Ship To:',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            '${order.shippingAddress['recipient_name'] ?? ''} • ${order.shippingAddress['phone'] ?? ''}',
          ),
          pw.Text(order.formattedShippingAddress),
          pw.SizedBox(height: 18),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColors.deepOrange,
            ),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 6,
            ),
            headers: ['Item', 'Variant', 'Unit Price', 'Qty', 'Line Total'],
            data: order.items
                .map(
                  (item) => [
                    item.productName,
                    item.variantLabel.isEmpty ? '-' : item.variantLabel,
                    AppFormatters.currency(item.unitPrice),
                    '${item.quantity}',
                    AppFormatters.currency(item.lineTotal),
                  ],
                )
                .toList(),
          ),
          pw.SizedBox(height: 18),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.SizedBox(
              width: 240,
              child: pw.Column(
                children: [
                  _pdfSummaryRow('Subtotal', AppFormatters.currency(order.subtotal)),
                  if (order.discountAmount > 0)
                    _pdfSummaryRow(
                      order.coinsUsed > 0
                          ? 'Discount & ${order.coinsUsed} Coins'
                          : 'Discount',
                      '-${AppFormatters.currency(order.discountAmount)}',
                    ),
                  _pdfSummaryRow(
                    'Shipping (${order.shippingMethod.toUpperCase()})',
                    AppFormatters.currency(order.shippingFee),
                  ),
                  pw.Divider(),
                  _pdfSummaryRow(
                    'Total Paid / Payable',
                    AppFormatters.currency(order.totalAmount),
                    bold: true,
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 24),
          pw.Text(
            'Thank you for shopping with $storeName!',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
        ],
      ),
    );

    return doc.save();
  }

  static Future<void> shareOrPrintOrderInvoice({
    required OrderModel order,
    required String storeName,
    String? storeEmail,
    String? storeAddress,
  }) async {
    final bytes = await buildOrderInvoicePdf(
      order: order,
      storeName: storeName,
      storeEmail: storeEmail,
      storeAddress: storeAddress,
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'invoice_${order.orderNumber}.pdf',
    );
  }

  static Future<Uint8List> buildSalesReportPdf({
    required SalesReportAnalytics analytics,
    required String presetLabel,
    required String currencyCode,
    required double khrRate,
  }) async {
    String money(double usd) => AppFormatters.displayMoney(
          usd,
          currencyCode: currencyCode,
          khrRate: khrRate,
        );

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => [
          pw.Text(
            'AURASTORE — SALES & FINANCIAL REPORT',
            style: pw.TextStyle(
              fontSize: 18,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.indigo800,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text('Period: $presetLabel • Currency: $currencyCode'),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: ['KPI Metric', 'Value'],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo800),
            data: [
              ['Gross Completed Sales', money(analytics.grossCompletedSalesUsd)],
              [
                'Paid Orders',
                '${analytics.paidOrdersCount} (${analytics.completionRatePercent}% completion)',
              ],
              ['Average Order Value', money(analytics.avgOrderValueUsd)],
              ['Units Sold', '${analytics.unitsSold}'],
              ['Discounts & Coins', money(analytics.discountsAndCoinsUsd)],
              ['Shipping Collected', money(analytics.shippingCollectedUsd)],
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Top Products by Revenue',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Product', 'Units Sold', 'Revenue'],
            data: analytics.topProducts
                .take(12)
                .map((p) => [p.name, '${p.unitsSold}', money(p.revenueUsd)])
                .toList(),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'VIP Customers',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Customer', 'Orders', 'Total Spent'],
            data: analytics.vipCustomers
                .take(10)
                .map((c) => [c.name, '${c.ordersCount}', money(c.totalSpentUsd)])
                .toList(),
          ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<void> shareCsvFile({
    required String csvContent,
    required String filename,
    String? subject,
  }) async {
    final bytes = Uint8List.fromList(utf8.encode(csvContent));
    final file = XFile.fromData(
      bytes,
      mimeType: 'text/csv',
      name: filename,
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [file],
        subject: subject ?? filename,
        text: subject ?? filename,
      ),
    );
  }

  static Future<void> sharePdfBytes({
    required Uint8List bytes,
    required String filename,
  }) async {
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  static pw.Widget _pdfSummaryRow(
    String label,
    String value, {
    bool bold = false,
  }) {
    final style = pw.TextStyle(
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      fontSize: bold ? 12 : 10,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }
}
