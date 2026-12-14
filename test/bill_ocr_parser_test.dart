import 'package:flutter_test/flutter_test.dart';
import 'package:kar_upahar/src/ocr/bill_ocr.dart';

void main() {
  const parser = BillOcrParser();
  final now = DateTime(2026, 8, 24);

  BillOcrLine line(String text, double top, {double left = 0}) => BillOcrLine(
        text: text,
        left: left,
        top: top,
        width: 300,
        height: 20,
      );

  test('extracts Latin PAN, AD date, and grand total', () {
    final result = parser.parse([
      line('Bill No.: INV-2083/0042', 0),
      line('Seller PAN/VAT: 123456789', 10),
      line('Invoice Date: 2026-08-18', 30),
      line('Sub Total Rs 1,100.00', 100),
      line('VAT Rs 143.00', 120),
      line('Grand Total Rs 1,243.00', 160),
    ], now: now);

    expect(result.billNumber, 'INV-2083/0042');
    expect(result.panNumber, '123456789');
    expect(result.billDateAd, '2026-08-18');
    expect(result.totalAmount, '1243');
  });

  test('extracts English bill and invoice number variations', () {
    final billNumber = parser.parse([
      line('Bill Number: 004521', 10),
    ], now: now);
    final invoiceNumber = parser.parse([
      line('Tax Invoice No. # NP/26-104', 10),
    ], now: now);
    final lettersOnly = parser.parse([
      line('Invoice No.: ASDF', 10),
    ], now: now);

    expect(billNumber.billNumber, '004521');
    expect(invoiceNumber.billNumber, 'NP/26-104');
    expect(lettersOnly.billNumber, 'ASDF');
  });

  test('extracts Devanagari bill and invoice number variations', () {
    final billNumber = parser.parse([
      line('बिल नं.: १२३४५', 10),
    ], now: now);
    final invoiceNumber = parser.parse([
      line('कर बीजक नम्बर: AB-१२३', 10),
    ], now: now);
    final transliteratedInvoice = parser.parse([
      line('इन्भोइस नं: INV-७७', 10),
    ], now: now);

    expect(billNumber.billNumber, '12345');
    expect(invoiceNumber.billNumber, 'AB-123');
    expect(transliteratedInvoice.billNumber, 'INV-77');
  });

  test('extracts a bill number from an adjacent OCR line', () {
    final result = parser.parse([
      line('Invoice No.', 10),
      line('INV/456-9', 10, left: 160),
    ], now: now);

    expect(result.billNumber, 'INV/456-9');
  });

  test('leaves conflicting bill numbers blank', () {
    final result = parser.parse([
      line('Bill No.: 12345', 10),
      line('Invoice No.: 98765', 40),
    ], now: now);

    expect(result.billNumber, isNull);
  });

  test('does not treat an invoice date as an invoice number', () {
    final result = parser.parse([
      line('Invoice Date: 2026-08-18', 10),
    ], now: now);

    expect(result.billNumber, isNull);
  });

  test('normalizes Devanagari digits and converts a BS date to AD', () {
    final result = parser.parse([
      line('प्यान: १२३४५६७८९', 10),
      line('बिल मिति: २०७६/०४/१८', 30),
      line('कुल जम्मा रु १,२५०.५०', 100),
    ], now: now);

    expect(result.panNumber, '123456789');
    expect(result.billDateAd, '2019-08-03');
    expect(result.totalAmount, '1250.50');
  });

  test('uses day-first parsing when the year is last', () {
    final result = parser.parse([
      line('Bill Date: 18/08/2026', 10),
    ], now: now);

    expect(result.billDateAd, '2026-08-18');
  });

  test('does not mistake a mobile number for PAN', () {
    final result = parser.parse([
      line('Phone: 9812345678', 10),
    ], now: now);

    expect(result.panNumber, isNull);
  });

  test('leaves equally plausible PAN values blank', () {
    final result = parser.parse([
      line('123456789', 10),
      line('987654321', 30),
    ], now: now);

    expect(result.panNumber, isNull);
  });

  test('rejects future and impossible dates', () {
    final future = parser.parse([
      line('Bill Date: 2026-08-25', 10),
    ], now: now);
    final impossible = parser.parse([
      line('Bill Date: 2026-02-31', 10),
    ], now: now);

    expect(future.billDateAd, isNull);
    expect(impossible.billDateAd, isNull);
  });

  test('returns partial results and leaves missing fields null', () {
    final result = parser.parse([
      line('PAN/VAT: 123456789', 10),
      line('Total: unreadable', 30),
    ], now: now);

    expect(result.detectedFieldCount, 1);
    expect(result.panNumber, '123456789');
    expect(result.billDateAd, isNull);
    expect(result.totalAmount, isNull);
  });

  test('repairs common OCR digit substitutions in important fields', () {
    final result = parser.parse([
      line('Seller PAN: I23O45S89', 10),
      line('Invoice Date: 2O26/O8/I8', 30),
      line('Grand Total NPR I,24B.OO', 100),
    ], now: now);

    expect(result.panNumber, '123045589');
    expect(result.billDateAd, '2026-08-18');
    expect(result.totalAmount, '1248');
  });

  test('prefers seller PAN over customer PAN', () {
    final result = parser.parse([
      line('Seller PAN: 123456789', 10),
      line('Customer PAN: 987654321', 30),
    ], now: now);

    expect(result.panNumber, '123456789');
  });

  test('prefers invoice date over due date', () {
    final result = parser.parse([
      line('Invoice Date: Aug 18, 2026', 10),
      line('Due Date: Aug 22, 2026', 30),
    ], now: now);

    expect(result.billDateAd, '2026-08-18');
  });

  test('extracts a total value printed on the following line', () {
    final result = parser.parse([
      line('Grand Total', 100),
      line('Rs. 1,250.50', 120),
    ], now: now);

    expect(result.totalAmount, '1250.50');
  });

  test('prefers total including VAT over subtotal and VAT amount', () {
    final result = parser.parse([
      line('Sub Total Rs 1,100.00', 80),
      line('VAT Amount Rs 143.00', 100),
      line('Total Including VAT Rs 1,243.00', 140),
    ], now: now);

    expect(result.totalAmount, '1243');
  });
}
