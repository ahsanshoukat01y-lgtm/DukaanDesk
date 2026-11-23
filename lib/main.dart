// ignore_for_file: prefer_const_constructors, prefer_const_literals_to_create_immutables, prefer_const_declarations
import 'dart:convert';
import 'dart:async';
import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'local_database.dart';
import 'firebase_options.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'cloud_sync_service.dart';

// =============================================================
//  DUKAAN DESK - MOBILE SHOP MANAGEMENT
//  POS  Khata/Udhaar Godam  Roznamcha  Repair  Reports Staff  Settings
//  Roman-Urdu (default) / English toggle  Money stored in paisa
//  Offline local storage + Firebase shared-shop snapshot sync.
// =============================================================

// Change the app name / tagline here (one place):
String appName = 'DukaanDesk';
String appTagline = 'Aap ki dukaan, aap ka hisaab.';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase initialize
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if (kIsWeb) {
      await FirebaseAuth.instance.setPersistence(Persistence.LOCAL);
      debugPrint('Firebase Web auth persistence set to LOCAL.');
    }
    debugPrint('Firebase connected successfully.');
  } catch (e) {
    debugPrint('Firebase initialization error: $e');
  }

  // Initialize local database safely.
  try {
    await LocalDatabase.instance.database;
    await store.loadFromDatabase();
    debugPrint('Local database loaded successfully.');
  } catch (e, stackTrace) {
    debugPrint('Local database startup error: $e');
    debugPrint('$stackTrace');
  }

  // Always start UI, even if database initialization fails.
  runApp(const DukaanDeskApp());
}

// ---------- THEME (dynamic: dark / light / system + accent colour) ----------
bool get isDark {
  switch (store.themeMode) {
    case ThemeMode.dark:
      return true;
    case ThemeMode.light:
      return false;
    case ThemeMode.system:
      return WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark;
  }
}

Color get bg => isDark ? Color(0xFF0D1117) : Color(0xFFF1F5F3);
Color get panel => isDark ? Color(0xFF161B22) : Colors.white;
Color get brand => store.accent;
Color get brandLight => isDark
    ? HSLColor.fromColor(store.accent).withLightness(0.62).toColor()
    : store.accent;
Color get muted => isDark ? Color(0xFF9AA4B2) : Color(0xFF5F6B76);
Color get borderColor => isDark ? Color(0xFF30363D) : Color(0xFFD8E0DD);

// ---------- HELPERS ----------
String t(String en, String ur) => store.roman ? ur : en;

String money(int p) {
  final n = p.abs();
  final r = (n ~/ 100).toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  final ps = n % 100;
  return '${p < 0 ? '-' : ''}${store.currency} $r${ps == 0 ? '' : '.${ps.toString().padLeft(2, '0')}'}';
}

int toPaisa(String s) =>
    ((double.tryParse(s.trim().replaceAll(',', '')) ?? 0) * 100).round();

double toQty(String s) => double.tryParse(s.trim()) ?? 0;

String qtyStr(double q) => q == q.roundToDouble()
    ? q.toInt().toString()
    : q.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');

String compact(int paisa) {
  final r = paisa / 100;
  if (r >= 100000) return '${(r / 1000).toStringAsFixed(0)}k';
  return r.toStringAsFixed(0);
}

String two(int n) => n.toString().padLeft(2, '0');
String fmtDate(DateTime d) =>
    '${d.day}/${d.month}/${d.year} ${two(d.hour)}:${two(d.minute)}';

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

void toast(BuildContext c, String m, {bool ok = false}) {
  final s = ScaffoldMessenger.of(c);
  s.hideCurrentSnackBar();
  s.showSnackBar(
    SnackBar(content: Text(m), backgroundColor: ok ? brand : null),
  );
}

Widget box({
  required Widget child,
  EdgeInsets pad = const EdgeInsets.all(16),
}) => Container(
  padding: pad,
  decoration: BoxDecoration(
    color: panel,
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: borderColor),
  ),
  child: child,
);

Widget header(String title, String sub, {List<Widget> actions = const []}) =>
    Padding(
      padding: EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(sub, style: TextStyle(color: muted)),
              ],
            ),
          ),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ),
    );

Widget statCard(String title, String value, IconData icon, {Color? color}) =>
    SizedBox(
      width: 210,
      child: box(
        child: Row(
          children: [
            Icon(icon, color: color ?? brandLight, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(color: muted, fontSize: 12)),
                  SizedBox(height: 4),
                  Text(
                    value,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

Widget tf(
  TextEditingController c,
  String label, {
  bool num = false,
  bool phone = false,
  IconData? icon,
  ValueChanged<String>? onChanged,
  ValueChanged<String>? onSubmit,
  String? hint,
  bool pad = true,
  FocusNode? focusNode,
}) => Padding(
  padding: EdgeInsets.only(bottom: pad ? 12 : 0),
  child: TextField(
    controller: c,
    focusNode: focusNode,
    keyboardType: num
        ? TextInputType.numberWithOptions(decimal: true)
        : phone
        ? TextInputType.phone
        : TextInputType.text,
    onChanged: onChanged,
    onSubmitted: onSubmit ?? (_) => FocusManager.instance.primaryFocus?.nextFocus(),
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      isDense: true,
      prefixIcon: icon == null ? null : Icon(icon),
    ),
  ),
);

Widget dd(
  String label,
  String value,
  List<String> opts,
  ValueChanged<String> on,
) => Padding(
  padding: EdgeInsets.only(bottom: 12),
  child: DropdownButtonFormField<String>(
    initialValue: opts.contains(value) ? value : opts.first,
    isExpanded: true,
    decoration: InputDecoration(labelText: label, isDense: true),
    items: [for (final o in opts) DropdownMenuItem(value: o, child: Text(o))],
    onChanged: (v) {
      if (v != null) on(v);
    },
  ),
);

Widget partyDd(
  String label,
  Party? value,
  List<Party> list,
  ValueChanged<Party?> on, {
  String? none,
}) => Padding(
  padding: EdgeInsets.only(bottom: 12),
  child: DropdownButtonFormField<Party?>(
    key: ValueKey('pd${value?.id}${list.length}'),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label, isDense: true),
    items: [
      if (none != null)
        DropdownMenuItem<Party?>(value: null, child: Text(none)),
      for (final p in list)
        DropdownMenuItem<Party?>(value: p, child: Text(p.name)),
    ],
    onChanged: on,
  ),
);

/// Generic dialog. [body] gets a StateSetter so dropdowns can refresh.
/// [onOk] returns true to close the dialog.
void formDialog(
  BuildContext context,
  String title,
  Widget Function(StateSetter set) body,
  String ok,
  bool Function() onOk,
) {
  var submitting = false;

  void submit(StateSetter set, BuildContext dialogContext) {
    if (submitting) return;
    submitting = true;
    try {
      if (onOk()) {
        Navigator.pop(dialogContext);
      } else {
        submitting = false;
        set(() {});
      }
    } catch (_) {
      submitting = false;
      rethrow;
    }
  }

  showDialog(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (ctx, set) => Focus(
        onKeyEvent: (node, event) {
          final enterPressed = event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter);
          if (!enterPressed) return KeyEventResult.ignored;

          // Keep Enter as a newline inside multi-line fields (IMEI, notes, etc.).
          final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
          if (focusedWidget is EditableText &&
              (focusedWidget.maxLines == null || focusedWidget.maxLines! > 1)) {
            return KeyEventResult.ignored;
          }

          submit(set, ctx);
          return KeyEventResult.handled;
        },
        child: AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Padding(padding: EdgeInsets.only(top: 6), child: body(set)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(d),
              child: Text('Cancel'),
            ),
            FilledButton(
              onPressed: submitting ? null : () => submit(set, d),
              child: Text(ok),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget detailRow(String l, String v) => Padding(
  padding: EdgeInsets.symmetric(vertical: 4),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        flex: 2,
        child: Text(l, style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      Expanded(flex: 3, child: Text(v)),
    ],
  ),
);

/// "Infinix Panel (X6525)" - item name with its model in brackets.
String itemLabel(Product p) =>
    p.model.trim().isEmpty ? p.name : '${p.name} (${p.model.trim()})';

/// "Color: Black | 8GB / 256GB | Warranty: 1 Year" (only the filled fields).
String itemSpecs(Product p) {
  final parts = <String>[];
  if (p.color.trim().isNotEmpty) parts.add('Color: ${p.color.trim()}');
  final mem = [
    p.ram.trim(),
    p.storage.trim(),
  ].where((e) => e.isNotEmpty).join(' / ');
  if (mem.isNotEmpty) parts.add(mem);
  if (p.warranty.trim().isNotEmpty) {
    parts.add('Warranty: ${p.warranty.trim()}');
  }
  if (p.category.toLowerCase() == 'mobile phone' &&
      p.condition.trim().isNotEmpty &&
      p.condition.trim().toLowerCase() != 'new') {
    parts.add(p.condition.trim());
  }
  return parts.join(' | ');
}

/// Both IMEI numbers of one physical phone: "IMEI 1: x | IMEI 2: y".
String itemImeis(Product p) {
  final a = p.imei.trim(), b = p.imei2.trim();
  return [
    if (a.isNotEmpty) 'IMEI 1: $a',
    if (b.isNotEmpty) 'IMEI 2: $b',
  ].join(' | ');
}

/// IMEI summary of every phone sold in a bill.
String saleImeiLine(Sale s) {
  final parts = <String>[];
  for (final l in s.lines) {
    final i = itemImeis(l.p);
    if (i.isNotEmpty) parts.add('${itemLabel(l.p)}: $i');
  }
  return parts.join('  Ã¢â‚¬Â¢  ');
}

/// Same phone model = one group (each phone keeps its own IMEI record).
List<List<Product>> groupProducts(Iterable<Product> items) {
  final map = <String, List<Product>>{};
  for (final p in items) {
    final key = p.category.toLowerCase() == 'mobile phone'
        ? 'PHONE|${p.name.trim().toLowerCase()}|${p.model.trim().toLowerCase()}'
        : 'ITEM|${p.id}';
    map.putIfAbsent(key, () => <Product>[]).add(p);
  }
  return map.values.toList();
}

bool groupIsLow(List<Product> g) {
  final shop = g.fold<double>(0, (a, p) => a + p.shopQty);
  final limit = g.fold<double>(0, (h, p) => p.lowAt > h ? p.lowAt : h);
  return shop <= limit;
}

// ---------- MODELS ----------
class Product {
  final String id;
  String name, category, unit, imei, imei2, model;
  String condition, ram, storage, color, warranty;
  List<String> barcodes;
  int cost, price;
  double shopQty, godamQty, lowAt;

  Product({
    required this.id,
    required this.name,
    this.category = 'General',
    this.unit = 'pcs',
    this.imei = '',
    this.imei2 = '',
    this.model = '',
    this.condition = 'New',
    this.ram = '',
    this.storage = '',
    this.color = '',
    this.warranty = '',
    List<String>? barcodes,
    this.cost = 0,
    this.price = 0,
    this.shopQty = 0,
    this.godamQty = 0,
    this.lowAt = 0,
  }) : barcodes = barcodes ?? [];

  bool get low => shopQty <= lowAt;
}
class LedgerRow {
  final DateTime date;
  final String note;
  final int amount; // + = party owes us more (lena), - = reduces
  LedgerRow(this.date, this.note, this.amount);
}

class Party {
  final String id;
  String name, phone;
  bool customer, supplier;
  int balance = 0; // + lena (receive), - dena (pay)
  String address = '', note = '';
  final List<LedgerRow> rows = [];
  Party(this.id, this.name, this.phone, this.customer, this.supplier);
}

class JLine {
  final String acct;
  final int dr, cr;
  JLine(this.acct, {this.dr = 0, this.cr = 0});
}

class Journal {
  final int no;
  final DateTime date;
  final String memo;
  final List<JLine> lines;
  Journal(this.no, this.date, this.memo, this.lines);
}

class CartLine {
  final Product p;
  double qty;
  int price;
  CartLine(this.p, this.qty, this.price);
  int get total => (price * qty).round();
}

class Sale {
  final String invoice, customer;
  final DateTime date;
  final List<CartLine> lines;
  final int total, cash, card, udhaar, cost, tax;
  final String? partyId;
  final int discount;
  Sale(
    this.invoice,
    this.customer,
    this.date,
    this.lines,
    this.total,
    this.cash,
    this.card,
    this.udhaar,
    this.cost,
    this.tax, {
    this.partyId,
    this.discount = 0,
  });

  /// Bill amount before discount and tax.
  int get subtotal => total - tax + discount;

  String receipt() {
        int remainingUdhaar = udhaar;

    if (udhaar > 0 && partyId != null) {
      for (final p in store.parties) {
        if (p.id == partyId) {
          remainingUdhaar =
              saleOutstandingByInvoice(p)[invoice] ?? udhaar;
          break;
        }
      }
    }

    remainingUdhaar = remainingUdhaar.clamp(0, udhaar);
    final receivedUdhaar = udhaar - remainingUdhaar;

    final paymentStatus = remainingUdhaar <= 0
        ? 'Received'
        : remainingUdhaar < udhaar
            ? 'Partially Received'
            : 'Udhaar';
    final b = StringBuffer('${store.shopName}\n');
    if (store.shopPhone.isNotEmpty) b.writeln('Ph: ${store.shopPhone}');
    if (store.shopAddress.isNotEmpty) b.writeln(store.shopAddress);
    b.writeln('--------------------------');
    b.writeln('$invoice   ${fmtDate(date)}');
    b.writeln('Customer: $customer');
    b.writeln('--------------------------');
    for (final l in lines) {
      b.writeln(
        '${itemLabel(l.p)}  ${qtyStr(l.qty)} ${l.p.unit} x ${money(l.price)} = ${money(l.total)}',
      );
      final specs = itemSpecs(l.p);
      if (specs.isNotEmpty) b.writeln('  $specs');
      if (l.p.imei.trim().isNotEmpty) {
        b.writeln('  IMEI 1: ${l.p.imei.trim()}');
      }
      if (l.p.imei2.trim().isNotEmpty) {
        b.writeln('  IMEI 2: ${l.p.imei2.trim()}');
      }
    }
    b.writeln('--------------------------');
    if (discount > 0 || tax > 0) {
      b.writeln('Subtotal: ${money(subtotal)}');
    }
    if (discount > 0) b.writeln('Discount: -${money(discount)}');
    if (tax > 0) {
      b.writeln('Tax (${qtyStr(store.taxRate)}%): ${money(tax)}');
    }
    b.writeln('TOTAL: ${money(total)}');
    if (cash > 0) b.writeln('Cash: ${money(cash)}');
    if (card > 0) b.writeln('Card/Bank: ${money(card)}');
        if (udhaar > 0) {
      b.writeln('Original Udhaar: ${money(udhaar)}');
      b.writeln('Udhaar Received: ${money(receivedUdhaar)}');
      b.writeln('Remaining Balance: ${money(remainingUdhaar)}');
      b.writeln('Payment Status: $paymentStatus');
    }
    b.writeln(store.receiptFooter);
    return b.toString();
  }
}

// ---------- RECEIPT PRINTING (PDF) ----------
String pdfMoney(int p) => money(p).replaceAll('Ã¢â€šÂ¨', 'Rs');

// Printing needs the "pdf" and "printing" packages. This build has them removed,
// so the buttons only show a hint. Use main.dart (with packages) for real printing.
Future<void> printReceipt(BuildContext context, Sale sale) async {
  toast(
    context,
    'Print ke liye "flutter pub add pdf printing" chalayein aur main.dart (print wali) use karein.',
  );
}

Future<void> shareReceiptPdf(BuildContext context, Sale sale) async {
  toast(
    context,
    'PDF ke liye "flutter pub add pdf printing" chalayein aur main.dart (print wali) use karein.',
  );
}

void showReceipt(BuildContext context, Sale sale) {
  showDialog(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(sale.invoice),
      content: SingleChildScrollView(
        child: SelectableText(
          sale.receipt(),
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: sale.receipt()));
            toast(
              context,
              'Receipt copy ho gayi (WhatsApp mein paste karein).',
              ok: true,
            );
          },
          icon: const Icon(Icons.copy),
          label: const Text('Copy'),
        ),
        TextButton.icon(
          onPressed: () => shareReceiptPdf(context, sale),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('PDF'),
        ),
        FilledButton.icon(
          onPressed: () => printReceipt(context, sale),
          icon: const Icon(Icons.print_outlined),
          label: const Text('Print'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

/// One spare part taken from stock for a repair job.
class RepairPart {
  final String id, productId, name;
  final double qty;
  final int unitCost;
  final DateTime date;
  RepairPart(
    this.id,
    this.productId,
    this.name,
    this.qty,
    this.unitCost,
    this.date,
  );
  int get cost => (unitCost * qty).round();
}

Map<String, dynamic> repairPartToMap(RepairPart u) => {
  'id': u.id,
  'productId': u.productId,
  'name': u.name,
  'qty': u.qty,
  'unitCost': u.unitCost,
  'date': u.date.toIso8601String(),
};

RepairPart repairPartFromMap(Map<String, dynamic> m) {
  return RepairPart(
    m['id'] as String? ?? '',
    m['productId'] as String? ?? '',
    m['name'] as String? ?? '',
    (m['qty'] as num?)?.toDouble() ?? 0,
    (m['unitCost'] as num?)?.toInt() ?? 0,
    DateTime.tryParse(m['date'] as String? ?? '') ?? DateTime.now(),
  );
}

class RepairJob {
  final String id, customer, phone, brand, model, imei, issue;
  final int charges, parts, advance;
  final DateTime date;
  int extraPaid = 0;
  String status = 'Received';

  /// New jobs: parts are the shop's own cost and are NOT added to the
  /// customer's bill. Old jobs (false) keep the old "charges + parts" total.
  bool partsInternal = false;

  /// Spare parts taken from stock (stock is deducted when they are added).
  final List<RepairPart> partsUsed = [];

  RepairJob(
    this.id,
    this.customer,
    this.phone,
    this.brand,
    this.model,
    this.imei,
    this.issue,
    this.charges,
    this.parts,
    this.advance,
    this.date,
  );
  int get partsCost => parts + partsUsed.fold<int>(0, (a, u) => a + u.cost);
  int get total => charges + (partsInternal ? 0 : parts);
  int get paid => advance + extraPaid;
  int get remaining => total - paid;
}

/// Customer copy of a repair bill: only the repair charges are shown,
/// never the spare-part prices or a total that includes them.
String repairReceipt(RepairJob j) {
  final b = StringBuffer('${store.shopName}\n');
  if (store.shopPhone.isNotEmpty) b.writeln('Ph: ${store.shopPhone}');
  if (store.shopAddress.isNotEmpty) b.writeln(store.shopAddress);
  b.writeln('--------------------------');
  b.writeln('REPAIR RECEIPT');
  b.writeln('Job: ${j.id}   ${fmtDate(j.date)}');
  b.writeln('Customer: ${j.customer}');
  b.writeln('Phone: ${j.phone}');
  b.writeln('Device: ${('${j.brand} ${j.model}').trim()}');
  if (j.imei.trim().isNotEmpty) b.writeln('IMEI: ${j.imei.trim()}');
  b.writeln('Problem: ${j.issue}');
  b.writeln('Status: ${j.status}');
  b.writeln('--------------------------');
  b.writeln('Repair Charges: ${money(j.charges)}');
  if (j.paid > 0) b.writeln('Paid: ${money(j.paid)}');
  b.writeln('Balance: ${money(j.remaining < 0 ? 0 : j.remaining)}');
  b.writeln('--------------------------');
  b.writeln(store.receiptFooter);
  return b.toString();
}

Future<void> printRepairReceipt(BuildContext context, RepairJob j) async {
  toast(
    context,
    'Print ke liye "flutter pub add pdf printing" chalayein aur main.dart (print wali) use karein.',
  );
}

Future<void> shareRepairReceiptPdf(BuildContext context, RepairJob j) async {
  toast(
    context,
    'PDF ke liye "flutter pub add pdf printing" chalayein aur main.dart (print wali) use karein.',
  );
}

void showRepairReceipt(BuildContext context, RepairJob j) {
  final text = repairReceipt(j);
  showDialog(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Repair ${j.id}'),
      content: SingleChildScrollView(
        child: SelectableText(
          text,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
            toast(
              context,
              'Receipt copy ho gayi (WhatsApp mein paste karein).',
              ok: true,
            );
          },
          icon: const Icon(Icons.copy),
          label: const Text('Copy'),
        ),
        TextButton.icon(
          onPressed: () => shareRepairReceiptPdf(context, j),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('PDF'),
        ),
        FilledButton.icon(
          onPressed: () => printRepairReceipt(context, j),
          icon: const Icon(Icons.print_outlined),
          label: const Text('Print'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

class Staff {
  final String id;
  String name, role;
  int salary, advances = 0;
  Staff(this.id, this.name, this.role, this.salary);
}

// ---------- SQLITE DATA SERIALIZATION ----------

// PRODUCT
Map<String, dynamic> productToMap(Product p) => {
  'id': p.id,
  'name': p.name,
  'category': p.category,
  'unit': p.unit,
  'imei': p.imei,
  'imei2': p.imei2,
  'model': p.model,
  'condition': p.condition,
  'ram': p.ram,
  'storage': p.storage,
  'color': p.color,
  'warranty': p.warranty,
  'barcodes': p.barcodes,
  'cost': p.cost,
  'price': p.price,
  'shopQty': p.shopQty,
  'godamQty': p.godamQty,
  'lowAt': p.lowAt,
};

Product productFromMap(Map<String, dynamic> m) {
  return Product(
    id: m['id'] as String? ?? '',
    name: m['name'] as String? ?? '',
    category: m['category'] as String? ?? 'General',
    unit: m['unit'] as String? ?? 'pcs',
    imei: m['imei'] as String? ?? '',
    imei2: m['imei2'] as String? ?? '',
    model: m['model'] as String? ?? '',
    condition: m['condition'] as String? ?? 'New',
    ram: m['ram'] as String? ?? '',
    storage: m['storage'] as String? ?? '',
    color: m['color'] as String? ?? '',
    warranty: m['warranty'] as String? ?? '',
    barcodes: (m['barcodes'] as List? ?? [])
        .map((e) => e.toString()).toList(),
    cost: (m['cost'] as num?)?.toInt() ?? 0,
    price: (m['price'] as num?)?.toInt() ?? 0,
    shopQty: (m['shopQty'] as num?)?.toDouble() ?? 0,
    godamQty: (m['godamQty'] as num?)?.toDouble() ?? 0,
    lowAt: (m['lowAt'] as num?)?.toDouble() ?? 0,
  );
}

// PARTY LEDGER
Map<String, dynamic> ledgerRowToMap(LedgerRow r) => {
  'date': r.date.toIso8601String(),
  'note': r.note,
  'amount': r.amount,
};

LedgerRow ledgerRowFromMap(Map<String, dynamic> m) {
  return LedgerRow(
    DateTime.parse(m['date'] as String),
    m['note'] as String? ?? '',
    (m['amount'] as num?)?.toInt() ?? 0,
  );
}

// PARTY
Map<String, dynamic> partyToMap(Party p) => {
  'id': p.id,
  'name': p.name,
  'phone': p.phone,
  'customer': p.customer,
  'supplier': p.supplier,
  'balance': p.balance,
  'address': p.address,
  'note': p.note,
  'rows': p.rows.map(ledgerRowToMap).toList(),
};

Party partyFromMap(Map<String, dynamic> m) {
  final p = Party(
    m['id'] as String? ?? '',
    m['name'] as String? ?? '',
    m['phone'] as String? ?? '',
    m['customer'] as bool? ?? false,
    m['supplier'] as bool? ?? false,
  );

  p.balance = (m['balance'] as num?)?.toInt() ?? 0;
  p.address = m['address'] as String? ?? '';
  p.note = m['note'] as String? ?? '';

  final rows = m['rows'] as List? ?? [];
  p.rows.addAll(
    rows.map((e) => ledgerRowFromMap(Map<String, dynamic>.from(e as Map))),
  );

  return p;
}

// JOURNAL LINE
Map<String, dynamic> jLineToMap(JLine l) => {
  'acct': l.acct,
  'dr': l.dr,
  'cr': l.cr,
};

JLine jLineFromMap(Map<String, dynamic> m) {
  return JLine(
    m['acct'] as String? ?? '',
    dr: (m['dr'] as num?)?.toInt() ?? 0,
    cr: (m['cr'] as num?)?.toInt() ?? 0,
  );
}

// JOURNAL
Map<String, dynamic> journalToMap(Journal j) => {
  'no': j.no,
  'date': j.date.toIso8601String(),
  'memo': j.memo,
  'lines': j.lines.map(jLineToMap).toList(),
};

Journal journalFromMap(Map<String, dynamic> m) {
  final lines = m['lines'] as List? ?? [];

  return Journal(
    (m['no'] as num?)?.toInt() ?? 0,
    DateTime.parse(m['date'] as String),
    m['memo'] as String? ?? '',
    lines
        .map((e) => jLineFromMap(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}

// SALE CART LINE
Map<String, dynamic> cartLineToMap(CartLine l) => {
  'product': productToMap(l.p),
  'qty': l.qty,
  'price': l.price,
};

CartLine cartLineFromMap(Map<String, dynamic> m) {
  return CartLine(
    productFromMap(Map<String, dynamic>.from(m['product'] as Map)),
    (m['qty'] as num?)?.toDouble() ?? 0,
    (m['price'] as num?)?.toInt() ?? 0,
  );
}

// SALE
Map<String, dynamic> saleToMap(Sale s) => {
  'invoice': s.invoice,
  'customer': s.customer,
  'date': s.date.toIso8601String(),
  'lines': s.lines.map(cartLineToMap).toList(),
  'total': s.total,
  'cash': s.cash,
  'card': s.card,
  'udhaar': s.udhaar,
  'cost': s.cost,
  'tax': s.tax,
  'partyId': s.partyId,
  'discount': s.discount,
};

Sale saleFromMap(Map<String, dynamic> m) {
  final lines = m['lines'] as List? ?? [];

  return Sale(
    m['invoice'] as String? ?? '',
    m['customer'] as String? ?? 'Walk-in',
    DateTime.parse(m['date'] as String),
    lines
        .map((e) => cartLineFromMap(Map<String, dynamic>.from(e as Map)))
        .toList(),
    (m['total'] as num?)?.toInt() ?? 0,
    (m['cash'] as num?)?.toInt() ?? 0,
    (m['card'] as num?)?.toInt() ?? 0,
    (m['udhaar'] as num?)?.toInt() ?? 0,
    (m['cost'] as num?)?.toInt() ?? 0,
    (m['tax'] as num?)?.toInt() ?? 0,
    partyId: m['partyId'] as String?,
    discount: (m['discount'] as num?)?.toInt() ?? 0,
  );
}

// REPAIR JOB
Map<String, dynamic> repairToMap(RepairJob r) => {
  'id': r.id,
  'customer': r.customer,
  'phone': r.phone,
  'brand': r.brand,
  'model': r.model,
  'imei': r.imei,
  'issue': r.issue,
  'charges': r.charges,
  'parts': r.parts,
  'advance': r.advance,
  'date': r.date.toIso8601String(),
  'extraPaid': r.extraPaid,
  'status': r.status,
  'partsInternal': r.partsInternal,
  'partsUsed': r.partsUsed.map(repairPartToMap).toList(),
};

RepairJob repairFromMap(Map<String, dynamic> m) {
  final r = RepairJob(
    m['id'] as String? ?? '',
    m['customer'] as String? ?? '',
    m['phone'] as String? ?? '',
    m['brand'] as String? ?? '',
    m['model'] as String? ?? '',
    m['imei'] as String? ?? '',
    m['issue'] as String? ?? '',
    (m['charges'] as num?)?.toInt() ?? 0,
    (m['parts'] as num?)?.toInt() ?? 0,
    (m['advance'] as num?)?.toInt() ?? 0,
    DateTime.parse(m['date'] as String),
  );

  r.extraPaid = (m['extraPaid'] as num?)?.toInt() ?? 0;
  r.status = m['status'] as String? ?? 'Received';
  r.partsInternal = m['partsInternal'] as bool? ?? false;
  for (final e in (m['partsUsed'] as List? ?? [])) {
    r.partsUsed.add(repairPartFromMap(Map<String, dynamic>.from(e as Map)));
  }

  return r;
}

// STAFF
Map<String, dynamic> staffToMap(Staff s) => {
  'id': s.id,
  'name': s.name,
  'role': s.role,
  'salary': s.salary,
  'advances': s.advances,
};

Staff staffFromMap(Map<String, dynamic> m) {
  final s = Staff(
    m['id'] as String? ?? '',
    m['name'] as String? ?? '',
    m['role'] as String? ?? '',
    (m['salary'] as num?)?.toInt() ?? 0,
  );

  s.advances = (m['advances'] as num?)?.toInt() ?? 0;
  return s;
}

// ---------- STORE (in-memory, offline) ----------
const accounts = [
  'Cash',
  'Card/Bank',
  'Receivable (Lena)',
  'Inventory',
  'Staff Advances',
  'COGS',
  'Expenses',
  'Salaries',
  'Payable (Dena)',
  'Capital',
  'Sales',
  'Sales Tax',
  'Repair Income',
];

class Store extends ChangeNotifier {
  bool _databaseReady = false;
  bool _suppressCloudUpload = false;
  String? cloudShopId;
  String cloudStatus = 'Not connected';
  bool _cloudSyncEnabled = false;
  String? _localShopId;
  int _cloudRevision = 0;
  Timer? _cloudTimer;
  Future<void> _cloudQueue = Future<void>.value();
  Future<void> _saveQueue = Future<void>.value();

  Future<void> loadFromDatabase() async {
    final data = await LocalDatabase.instance.load();

    if (data != null) {
      _localShopId = data['_shopId'] as String?;
      roman = data['roman'] ?? false;
      role = data['role'] ?? 'Owner';

      themeMode = ThemeMode.values.firstWhere(
        (e) => e.name == data['themeMode'],
        orElse: () => ThemeMode.light,
      );

      accent = Color(
        (data['accent'] as num?)?.toInt() ?? 0xFF0E7A5F,
      );

      textScale = (data['textScale'] as num?)?.toDouble() ?? 1.0;
      shopName = data['shopName'] ?? 'My Mobile Shop';
      shopPhone = data['shopPhone'] ?? '';
      shopAddress = data['shopAddress'] ?? '';
      receiptFooter = data['receiptFooter'] ?? 'Shukriya! Dobara tashreef layein.';
      currency = data['currency']?.toString() == 'PKR' ? 'PKR' : 'Rs';
      taxOn = data['taxOn'] ?? false;
      taxRate = (data['taxRate'] as num?)?.toDouble() ?? 0;
      allowNegative = data['allowNegative'] ?? false;
      paper = data['paper'] ?? '80mm';
      autoPrint = data['autoPrint'] ?? false;

      _jn = data['_jn'] ?? 0;
      _inv = data['_inv'] ?? 0;
      _ean = data['_ean'] ?? 0;
      _id = data['_id'] ?? 0;
      _rid = data['_rid'] ?? 0;

      List<dynamic> items(String key) => data[key] as List? ?? [];

      products
        ..clear()
        ..addAll(items('products').map((e) =>
            productFromMap(Map<String, dynamic>.from(e))));

      parties
        ..clear()
        ..addAll(items('parties').map((e) =>
            partyFromMap(Map<String, dynamic>.from(e))));

      sales
        ..clear()
        ..addAll(items('sales').map((e) =>
            saleFromMap(Map<String, dynamic>.from(e))));

      journals
        ..clear()
        ..addAll(items('journals').map((e) =>
            journalFromMap(Map<String, dynamic>.from(e))));

      repairs
        ..clear()
        ..addAll(items('repairs').map((e) =>
            repairFromMap(Map<String, dynamic>.from(e))));

      staff
        ..clear()
        ..addAll(items('staff').map((e) =>
            staffFromMap(Map<String, dynamic>.from(e))));
    }

    _databaseReady = true;
  }

  // Cloud se aane wala snapshot isi existing parser se local store mein load hota hai.
  Future<void> loadFromCloudData(Map<String, dynamic> data) async {
    _suppressCloudUpload = true;
    _databaseReady = false;
    _localShopId = data['_shopId'] as String? ?? _localShopId;
    roman = data['roman'] ?? false;
    // Role belongs to the signed-in user profile, not shared shop data.
    themeMode = ThemeMode.values.firstWhere(
      (e) => e.name == data['themeMode'],
      orElse: () => ThemeMode.light,
    );
    accent = Color((data['accent'] as num?)?.toInt() ?? 0xFF0E7A5F);
    textScale = (data['textScale'] as num?)?.toDouble() ?? 1.0;
    shopName = data['shopName'] ?? 'My Mobile Shop';
    shopPhone = data['shopPhone'] ?? '';
    shopAddress = data['shopAddress'] ?? '';
    receiptFooter = data['receiptFooter'] ?? 'Shukriya! Dobara tashreef layein.';
    currency = data['currency']?.toString() == 'PKR' ? 'PKR' : 'Rs';
    taxOn = data['taxOn'] ?? false;
    taxRate = (data['taxRate'] as num?)?.toDouble() ?? 0;
    allowNegative = data['allowNegative'] ?? false;
    paper = data['paper'] ?? '80mm';
    autoPrint = data['autoPrint'] ?? false;
    _jn = data['_jn'] ?? 0;
    _inv = data['_inv'] ?? 0;
    _ean = data['_ean'] ?? 0;
    _id = data['_id'] ?? 0;
    _rid = data['_rid'] ?? 0;
    List<dynamic> items(String key) => data[key] as List? ?? [];
    products..clear()..addAll(items('products').map((e) => productFromMap(Map<String, dynamic>.from(e))));
    parties..clear()..addAll(items('parties').map((e) => partyFromMap(Map<String, dynamic>.from(e))));
    sales..clear()..addAll(items('sales').map((e) => saleFromMap(Map<String, dynamic>.from(e))));
    journals..clear()..addAll(items('journals').map((e) => journalFromMap(Map<String, dynamic>.from(e))));
    repairs..clear()..addAll(items('repairs').map((e) => repairFromMap(Map<String, dynamic>.from(e))));
    staff..clear()..addAll(items('staff').map((e) => staffFromMap(Map<String, dynamic>.from(e))));
    _databaseReady = true;
    if (_localShopId != null) {
      await LocalDatabase.instance.saveForShop(_localShopId!, toDatabaseMap());
    } else {
      await LocalDatabase.instance.save(toDatabaseMap());
    }
    _suppressCloudUpload = false;
    notifyListeners();
  }

  Future<void> activateLocalShop(String shopId) async {
    final scoped = await LocalDatabase.instance.loadForShop(shopId);
    if (scoped != null) {
      await loadFromCloudData(scoped);
      return;
    }

    // Migrate the old single-shop local snapshot only when it already belongs
    // to this exact shop. Never expose another shop's legacy data.
    final legacy = await LocalDatabase.instance.load();
    if (legacy != null && legacy['_shopId'] == shopId) {
      _localShopId = shopId;
      await loadFromCloudData(legacy);
      await LocalDatabase.instance.saveForShop(shopId, toDatabaseMap());
      return;
    }

    // Start this account with an empty local snapshot. The old legacy record
    // is intentionally left untouched as a recovery copy.
    await loadFromCloudData({'_shopId': shopId});
  }

  Future<void> bindLocalShopId(String shopId) async {
    _localShopId = shopId;
    await LocalDatabase.instance.saveForShop(shopId, toDatabaseMap());
  }

  /// Deletes an invoice without changing stock quantities.
  /// Credit invoices can only be deleted when no payment was received.
  String? deleteSaleInvoice(Sale sale) {
    if (!sales.any((s) => s.invoice == sale.invoice)) {
      return 'Invoice not found.';
    }

    if (sale.udhaar > 0) {
      Party? party;
      for (final p in parties) {
        if (p.id == sale.partyId) {
          party = p;
          break;
        }
      }

      final due = party == null
          ? sale.udhaar
          : (saleOutstandingByInvoice(party)[sale.invoice] ?? sale.udhaar);

      if (due < sale.udhaar) {
        return 'This udhaar invoice has received payment. Deletion is blocked to protect payment history.';
      }

      if (party != null) {
        party.rows.removeWhere(
          (row) => row.note == '${sale.invoice} udhaar' && row.amount > 0,
        );
        party.balance -= sale.udhaar;
      }
    }

    journals.removeWhere((entry) => entry.memo == 'Sale ${sale.invoice}');
    sales.removeWhere((entry) => entry.invoice == sale.invoice);
    // Deliberately do not restore product quantities here.
    notifyListeners();
    return null;
  }

  bool get hasBusinessData => products.isNotEmpty || parties.isNotEmpty ||
      sales.isNotEmpty || journals.isNotEmpty || repairs.isNotEmpty || staff.isNotEmpty;

  void enableCloudSync(String shopId, {int revision = 0, String? status}) {
    cloudShopId = shopId;
    _cloudRevision = revision;
    _cloudSyncEnabled = true;
    cloudStatus = status ?? 'Cloud connected';
    notifyListeners();
  }

  void disableCloudSync() {
    _cloudTimer?.cancel();
    _cloudSyncEnabled = false;
    cloudShopId = null;
    cloudStatus = 'Not connected';
  }

  Map<String, dynamic> toDatabaseMap() => {
    '_shopId': _localShopId,
    'roman': roman,
    'role': role,
    'themeMode': themeMode.name,
    'accent': accent.toARGB32(),
    'textScale': textScale,
    'shopName': shopName,
    'shopPhone': shopPhone,
    'shopAddress': shopAddress,
    'receiptFooter': receiptFooter,
    'currency': currency,
    'taxOn': taxOn,
    'taxRate': taxRate,
    'allowNegative': allowNegative,
    'paper': paper,
    'autoPrint': autoPrint,
    '_jn': _jn,
    '_inv': _inv,
    '_ean': _ean,
    '_id': _id,
    '_rid': _rid,
    'products': products.map(productToMap).toList(),
    'parties': parties.map(partyToMap).toList(),
    'sales': sales.map(saleToMap).toList(),
    'journals': journals.map(journalToMap).toList(),
    'repairs': repairs.map(repairToMap).toList(),
    'staff': staff.map(staffToMap).toList(),
  };

  void _notifyCloudStatus() {
    super.notifyListeners();
  }

  void _scheduleSave() {
    if (!_databaseReady) return;
    final snapshot = toDatabaseMap();
    _saveQueue = _saveQueue.then((_) async {
      try {
        if (_localShopId != null) {
          await LocalDatabase.instance.saveForShop(_localShopId!, snapshot);
        } else {
          await LocalDatabase.instance.save(snapshot);
        }
      } catch (e) {
        debugPrint('Local database save error: $e');
      }
    });

    // Debounce frequent UI changes so each edit does not create a Firestore write.
    if (_cloudSyncEnabled && !_suppressCloudUpload && cloudShopId != null) {
      _cloudTimer?.cancel();
      _cloudTimer = Timer(const Duration(milliseconds: 1400), () {
        final latest = toDatabaseMap();
        final shopId = cloudShopId!;
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid == null) return;
        cloudStatus = 'Syncing...';
        _notifyCloudStatus();
        _cloudQueue = _cloudQueue.then((_) async {
          try {
            _cloudRevision = await CloudSyncService.instance.uploadSnapshot(
              shopId: shopId, uid: uid, data: latest,
              expectedRevision: _cloudRevision,
            );
            cloudStatus = 'Synced';
          } catch (e) {
            cloudStatus = e.toString().contains('Cloud data kisi doosre device')
                ? 'Sync conflict'
                : 'Offline / pending';
            debugPrint('Cloud sync error: $e');
          }
          _notifyCloudStatus();
        });
      });
    }
  }

  Future<void> flush({bool throwOnLocalError = false}) async {
    _cloudTimer?.cancel();

    // Save latest data locally before attempting cloud sync.
    try {
      await _saveQueue;
      if (_localShopId != null) {
        await LocalDatabase.instance.saveForShop(_localShopId!, toDatabaseMap());
      } else {
        await LocalDatabase.instance.save(toDatabaseMap());
      }
    } catch (e) {
      cloudStatus = 'Local save failed';
      debugPrint('Local database flush error: $e');
      _notifyCloudStatus();

      if (throwOnLocalError) {
        rethrow;
      }
      return;
    }

    // Cloud sync is best-effort; local data is already saved.
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final shopId = cloudShopId;

    if (_cloudSyncEnabled && uid != null && shopId != null) {
      final latest = toDatabaseMap();

      _cloudQueue = _cloudQueue.catchError((_) {}).then((_) async {
        _cloudRevision = await CloudSyncService.instance.uploadSnapshot(
          shopId: shopId,
          uid: uid,
          data: latest,
          expectedRevision: _cloudRevision,
        );
      });

      try {
        await _cloudQueue;
        cloudStatus = 'Synced';
      } catch (e) {
        cloudStatus = 'Offline / pending';
        debugPrint('Cloud flush error: $e');
      }
    } else {
      cloudStatus = 'Cloud setup needed';
    }

    _notifyCloudStatus();
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    _scheduleSave();
  }
  bool roman = false;
  String role = 'Owner';

  // --- settings ---
  ThemeMode themeMode = ThemeMode.light;
  Color accent = const Color(0xFF0E7A5F);
  double textScale = 1.0;
  String shopName = 'My Mobile Shop';
  String shopPhone = '';
  String shopAddress = '';
  String receiptFooter = 'Shukriya! Dobara tashreef layein.';
  String currency = 'Rs';
  bool taxOn = false;
  double taxRate = 0;
  bool allowNegative = false;
  String paper = '80mm'; // receipt paper: 80mm / 58mm / A4
  bool autoPrint = false; // open print dialog after every sale

  void update(VoidCallback f) {
    f();
    notifyListeners();
  }

  int taxOf(int sub) => taxOn ? (sub * taxRate / 100).round() : 0;

  final List<Product> products = [];
  final List<Party> parties = [];
  final List<Sale> sales = [];
  final List<Journal> journals = [];
  final List<RepairJob> repairs = [];
  final List<Staff> staff = [];
  int _jn = 0, _inv = 0, _ean = 0, _id = 0, _rid = 0;

  String nid(String p) => '$p${++_id}';

  void refresh() => notifyListeners();

  void setRoman(bool v) {
    roman = v;
    notifyListeners();
  }

  void post(String memo, List<JLine> lines) {
    final ls = lines.where((l) => l.dr != 0 || l.cr != 0).toList();
    final dr = ls.fold<int>(0, (s, l) => s + l.dr);
    final cr = ls.fold<int>(0, (s, l) => s + l.cr);
    assert(dr == cr, 'Journal not balanced');
    journals.insert(0, Journal(++_jn, DateTime.now(), memo, ls));
  }

  /// net (debit - credit) for an account since [from]
  int net(String acct, DateTime from) {
    var s = 0;
    for (final j in journals) {
      if (j.date.isBefore(from)) continue;
      for (final l in j.lines) {
        if (l.acct == acct) s += l.dr - l.cr;
      }
    }
    return s;
  }

  int get cashInDrawer => net('Cash', DateTime(2000));
  int get lena =>
      parties.fold<int>(0, (s, p) => p.balance > 0 ? s + p.balance : s);
  int get dena =>
      parties.fold<int>(0, (s, p) => p.balance < 0 ? s - p.balance : s);

  // --- products ---
  Product? findByCode(String c) {
    for (final p in products) {
      if (p.barcodes.contains(c) ||
    (p.imei.isNotEmpty && p.imei == c) ||
    (p.imei2.isNotEmpty && p.imei2 == c)) {
        return p;
      }
    }
    return null;
  }

  String genEan() {
    final base = '200${(++_ean + 100000).toString().padLeft(9, '0')}';
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      final d = int.parse(base[i]);
      sum += i.isEven ? d : d * 3;
    }
    return '$base${(10 - sum % 10) % 10}';
  }

  String? createProduct(
    Product p, {
    String funding = 'Opening',
    Party? supplier,
  }) {
    if (p.name.trim().isEmpty) {
      return 'Item name zaroori hai.';
    }

    if (p.barcodes.isEmpty) {
      p.barcodes.add(genEan());
    }

    for (final b in p.barcodes) {
      if (findByCode(b) != null) {
        return 'Ye barcode pehle se maujood hai.';
      }
    }

    final i1 = p.imei.trim();
    final i2 = p.imei2.trim();
    final pattern = RegExp(r'^\d{15}$');

    if (i1.isNotEmpty || i2.isNotEmpty) {
      if (i1.isNotEmpty && !pattern.hasMatch(i1)) {
        return 'IMEI 1 15 digits ka hona chahiye.';
      }

      if (i2.isNotEmpty && !pattern.hasMatch(i2)) {
        return 'IMEI 2 15 digits ka hona chahiye.';
      }

      if (i1.isNotEmpty && i2.isNotEmpty && i1 == i2) {
        return 'IMEI 1 aur IMEI 2 same nahi ho sakte.';
      }

      for (final code in [i1, i2]) {
        if (code.isNotEmpty && findByCode(code) != null) {
          return 'Ye IMEI pehle se stock mein mojood hai: $code';
        }
      }

      if (p.shopQty + p.godamQty > 1) {
        return 'Har physical phone ki quantity 1 honi chahiye.';
      }
    }

    if (funding == 'Udhaar' && supplier == null) {
      return 'Supplier select karein.';
    }

    final sq = p.shopQty;
    final gq = p.godamQty;

    p.shopQty = 0;
    p.godamQty = 0;

    products.insert(0, p);

    stockIn(p, sq, gq, funding, supplier);

    return null;
  }

  void stockIn(
    Product p,
    double shop,
    double godam,
    String funding,
    Party? supplier,
  ) {
    p.shopQty += shop;
    p.godamQty += godam;
    final amt = (p.cost * (shop + godam)).round();
    if (amt > 0) {
      final memo = 'Stock in: ${p.name}';
      if (funding == 'Cash') {
        post(memo, [JLine('Inventory', dr: amt), JLine('Cash', cr: amt)]);
      } else if (funding == 'Udhaar' && supplier != null) {
        post(memo, [
          JLine('Inventory', dr: amt),
          JLine('Payable (Dena)', cr: amt),
        ]);
        supplier.balance -= amt;
        supplier.rows.add(LedgerRow(DateTime.now(), memo, -amt));
      } else {
        post(memo, [JLine('Inventory', dr: amt), JLine('Capital', cr: amt)]);
      }
    }
    notifyListeners();
  }

  String? transfer(Product p, double qty, bool toGodam) {
    if (qty <= 0) return 'Valid quantity likhein.';
    if (toGodam) {
      if (p.shopQty < qty) return 'Shop mein itna stock nahi.';
      p.shopQty -= qty;
      p.godamQty += qty;
    } else {
      if (p.godamQty < qty) return 'Godam mein itna stock nahi.';
      p.godamQty -= qty;
      p.shopQty += qty;
    }
    notifyListeners();
    return null;
  }

  // --- parties / khata ---
  Party addParty(String name, String phone, bool cust, bool supp, int opening) {
    final p = Party(nid('P'), name, phone, cust, supp);
    parties.insert(0, p);
    if (opening != 0) {
      p.balance = opening;
      p.rows.add(LedgerRow(DateTime.now(), 'Opening balance', opening));
      if (opening > 0) {
        post('Opening: $name', [
          JLine('Receivable (Lena)', dr: opening),
          JLine('Capital', cr: opening),
        ]);
      } else {
        post('Opening: $name', [
          JLine('Capital', dr: -opening),
          JLine('Payable (Dena)', cr: -opening),
        ]);
      }
    }
    notifyListeners();
    return p;
  }

  void deleteParty(Party p) {
    parties.remove(p);
    notifyListeners();
  }

  void partyPayment(Party p, int amt, bool received) {
    if (received) {
      post('Received from ${p.name}', [
        JLine('Cash', dr: amt),
        JLine('Receivable (Lena)', cr: amt),
      ]);
      p.balance -= amt;
      p.rows.add(LedgerRow(DateTime.now(), 'Payment received', -amt));
    } else {
      post('Paid to ${p.name}', [
        JLine('Payable (Dena)', dr: amt),
        JLine('Cash', cr: amt),
      ]);
      p.balance += amt;
      p.rows.add(LedgerRow(DateTime.now(), 'Payment made', amt));
    }
    notifyListeners();
  }

  // --- selling ---
  String? checkout(
    List<CartLine> cart,
    Party? party,
    int cash,
    int card,
    int udhaar, {
    int discount = 0,
  }) {
    if (cart.isEmpty) return 'Cart khali hai.';
    final sub = cart.fold<int>(0, (s, l) => s + l.total);
    if (discount < 0 || discount > sub) {
      return 'Discount bill ki raqam se zyada nahi ho sakta.';
    }
    final net = sub - discount;
    final tax = taxOf(net);
    final total = net + tax;
    if (cash < 0 || card < 0 || udhaar < 0) {
      return 'Amount negative nahi ho sakti.';
    }
    if (cash + card + udhaar != total) {
      return 'Payment ka total bill (${money(total)}) ke barabar hona chahiye.';
    }
    if (udhaar > 0 && party == null) {
      return 'Udhaar ke liye customer select karein.';
    }
    final need = <Product, double>{};
    for (final l in cart) {
      need[l.p] = (need[l.p] ?? 0) + l.qty;
    }
    if (!allowNegative) {
      for (final e in need.entries) {
        if (e.key.shopQty < e.value - 1e-9) {
          return 'Stock kam hai: ${e.key.name}';
        }
      }
    }
    var cost = 0;
    for (final l in cart) {
      l.p.shopQty -= l.qty;
      cost += (l.p.cost * l.qty).round();
    }
    final inv = 'INV-${(++_inv).toString().padLeft(4, '0')}';
    sales.insert(
      0,
      Sale(
        inv,
        party?.name ?? 'Walk-in',
        DateTime.now(),
        // Product is copied so the sold phone's IMEI 1 + IMEI 2, color, RAM,
        // storage and warranty stay in the sale record even if stock is edited.
        cart
            .map(
              (l) => CartLine(
                productFromMap(productToMap(l.p)),
                l.qty,
                l.price,
              ),
            )
            .toList(),
        total,
        cash,
        card,
        udhaar,
        cost,
        tax,
        partyId: party?.id,
        discount: discount,
      ),
    );
    post('Sale $inv', [
      JLine('Cash', dr: cash),
      JLine('Card/Bank', dr: card),
      JLine('Receivable (Lena)', dr: udhaar),
      JLine('Sales', cr: net),
      JLine('Sales Tax', cr: tax),
      JLine('COGS', dr: cost),
      JLine('Inventory', cr: cost),
    ]);
    if (udhaar > 0) {
      party!.balance += udhaar;
      party.rows.add(LedgerRow(DateTime.now(), '$inv udhaar', udhaar));
    }
    notifyListeners();
    return null;
  }

  // --- expenses, repairs, payroll ---
  void addExpense(String memo, int amt) {
    post('Expense: $memo', [
      JLine('Expenses', dr: amt),
      JLine('Cash', cr: amt),
    ]);
    notifyListeners();
  }

  void addRepair(RepairJob j) {
    repairs.insert(0, j);
    if (j.advance > 0) {
      post('Repair advance ${j.id}', [
        JLine('Cash', dr: j.advance),
        JLine('Repair Income', cr: j.advance),
      ]);
    }
    notifyListeners();
  }

  String nextRepairId() => 'R-${(++_rid).toString().padLeft(4, '0')}';

  /// Checks that shop stock covers every part (nothing is changed).
  String? validateRepairParts(List<RepairPart> parts) {
    final need = <String, double>{};
    for (final u in parts) {
      need[u.productId] = (need[u.productId] ?? 0) + u.qty;
    }
    for (final e in need.entries) {
      final p = products.where((x) => x.id == e.key).firstOrNull;
      if (p == null) return 'Part stock mein nahi mila.';
      if (!allowNegative && p.shopQty < e.value - 1e-9) {
        return 'Stock kam hai: ${itemLabel(p)}';
      }
    }
    return null;
  }

  void _consumePart(RepairJob j, RepairPart u) {
    final p = products.where((x) => x.id == u.productId).firstOrNull;
    if (p != null) p.shopQty -= u.qty;
    final cost = u.cost;
    if (cost > 0) {
      post('Repair part ${j.id}: ${u.name} x${qtyStr(u.qty)}', [
        JLine('COGS', dr: cost),
        JLine('Inventory', cr: cost),
      ]);
    }
  }

  /// New repair job: its used parts leave shop stock exactly once.
  String? createRepair(RepairJob j) {
    final err = validateRepairParts(j.partsUsed);
    if (err != null) return err;
    j.partsInternal = true;
    for (final u in j.partsUsed) {
      _consumePart(j, u);
    }
    addRepair(j);
    return null;
  }

  /// Add one more part to an existing repair (stock is deducted once;
  /// the same [partId] can never deduct twice).
  String? addRepairPart(
    RepairJob j,
    Product p,
    double qty, {
    required String partId,
  }) {
    if (j.partsUsed.any((x) => x.id == partId)) return null;
    if (qty <= 0) return 'Valid quantity likhein.';
    final u = RepairPart(
      partId,
      p.id,
      itemLabel(p),
      qty,
      p.cost,
      DateTime.now(),
    );
    final err = validateRepairParts([u]);
    if (err != null) return err;
    j.partsUsed.add(u);
    _consumePart(j, u);
    notifyListeners();
    return null;
  }

  void receiveRepair(RepairJob j, int amt) {
    if (amt <= 0) return;
    j.extraPaid += amt;
    post('Repair payment ${j.id}', [
      JLine('Cash', dr: amt),
      JLine('Repair Income', cr: amt),
    ]);
    notifyListeners();
  }

  void addStaff(String name, String role, int salary) {
    staff.insert(0, Staff(nid('S'), name, role, salary));
    notifyListeners();
  }

  void giveAdvance(Staff s, int amt) {
    post('Advance: ${s.name}', [
      JLine('Staff Advances', dr: amt),
      JLine('Cash', cr: amt),
    ]);
    s.advances += amt;
    notifyListeners();
  }

  void paySalary(Staff s) {
    final adv = s.advances > s.salary ? s.salary : s.advances;
    final netPay = s.salary - adv;
    post('Salary: ${s.name}', [
      JLine('Salaries', dr: s.salary),
      JLine('Cash', cr: netPay),
      JLine('Staff Advances', cr: adv),
    ]);
    s.advances -= adv;
    notifyListeners();
  }

  String exportJson() {
    final m = {
      'app': appName,
      'exportedAt': DateTime.now().toIso8601String(),
      'products': [
        for (final p in products)
          {
            'name': p.name,
            'category': p.category,
            'model': p.model,
            'unit': p.unit,
            'imei': p.imei,
            'imei2': p.imei2,
            'barcodes': p.barcodes,
            'cost': p.cost,
            'price': p.price,
            'shopQty': p.shopQty,
            'godamQty': p.godamQty,
          },
      ],
      'parties': [
        for (final p in parties)
          {
            'name': p.name,
            'phone': p.phone,
            'customer': p.customer,
            'supplier': p.supplier,
            'balance': p.balance,
          },
      ],
      'sales': [
        for (final x in sales)
          {
            'invoice': x.invoice,
            'customer': x.customer,
            'date': x.date.toIso8601String(),
            'total': x.total,
            'cash': x.cash,
            'card': x.card,
            'udhaar': x.udhaar,
            'tax': x.tax,
            'discount': x.discount,
            'items': [
              for (final l in x.lines)
                {
                  'name': itemLabel(l.p),
                  'imei': l.p.imei,
                  'imei2': l.p.imei2,
                  'qty': l.qty,
                  'price': l.price,
                },
            ],
          },
      ],
      'journals': [
        for (final j in journals)
          {
            'no': j.no,
            'date': j.date.toIso8601String(),
            'memo': j.memo,
            'lines': [
              for (final l in j.lines)
                {'account': l.acct, 'dr': l.dr, 'cr': l.cr},
            ],
          },
      ],
      'repairs': [
        for (final r in repairs)
          {
            'id': r.id,
            'customer': r.customer,
            'device': '${r.brand} ${r.model}',
            'issue': r.issue,
            'total': r.total,
            'paid': r.paid,
            'status': r.status,
          },
      ],
      'staff': [
        for (final x in staff)
          {
            'name': x.name,
            'role': x.role,
            'salary': x.salary,
            'advances': x.advances,
          },
      ],
    };
    return JsonEncoder.withIndent('  ').convert(m);
  }

  void clearAll() {
    products.clear();
    parties.clear();
    sales.clear();
    journals.clear();
    repairs.clear();
    staff.clear();
    _jn = 0;
    _inv = 0;
    _ean = 0;
    _id = 0;
    _rid = 0;
    notifyListeners();
  }

  void loadDemo() {
    final ali = addParty('Ali Traders', '03001234567', false, true, 0);
    addParty('Usman Khan', '03121234567', true, false, 500000);
    addParty('Bilal Ahmed', '03331234567', true, false, 0);
    createProduct(
      Product(
        id: nid('I'),
        name: 'Samsung Galaxy A15',
        category: 'Mobile Phone',
        imei: '356938035643809',
        cost: 3800000,
        price: 4200000,
        shopQty: 1,
      ),
      funding: 'Udhaar',
      supplier: ali,
    );
    createProduct(
      Product(
        id: nid('I'),
        name: 'Tempered Glass',
        category: 'Accessory',
        cost: 8000,
        price: 25000,
        shopQty: 50,
        lowAt: 10,
      ),
    );
    createProduct(
      Product(
        id: nid('I'),
        name: 'Type-C Charger',
        category: 'Accessory',
        cost: 45000,
        price: 90000,
        shopQty: 20,
        godamQty: 30,
        lowAt: 5,
      ),
    );
    createProduct(
      Product(
        id: nid('I'),
        name: 'Screen Panel (Spare)',
        category: 'Spare Part',
        cost: 250000,
        price: 450000,
        shopQty: 6,
        lowAt: 2,
      ),
    );
    addStaff('Hamza', 'Cashier', 3500000);
  }
}

final Store store = Store();

// ---------- APP ----------
class DukaanDeskApp extends StatefulWidget {
  const DukaanDeskApp({super.key});
  @override
  State<DukaanDeskApp> createState() => _DukaanDeskAppState();
}

class _DukaanDeskAppState extends State<DukaanDeskApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

    @override
  void didChangePlatformBrightness() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.inactive) {
      store.flush();
    }
  }


  ThemeData buildTheme(Brightness b) {
    final dark = b == Brightness.dark;
    return ThemeData(
      brightness: b,
      useMaterial3: true,
      scaffoldBackgroundColor: dark ? Color(0xFF0D1117) : Color(0xFFF1F5F3),
      colorScheme: ColorScheme.fromSeed(
        seedColor: store.accent,
        brightness: b,
      ).copyWith(primary: store.accent, onPrimary: Colors.white),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(),
        filled: true,
        fillColor: dark ? Color(0xFF0D1117) : Colors.white,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dark ? Color(0xFF161B22) : Colors.white,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: '$appName - Mobile Shop',
        themeMode: store.themeMode,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(store.textScale)),
          child: child!,
        ),
        home: Uri.base.queryParameters['mode'] == 'resetPassword' &&
        (Uri.base.queryParameters['oobCode'] ?? '').isNotEmpty
    ? PasswordResetPage(
        oobCode: Uri.base.queryParameters['oobCode']!,
      )
    : const AuthSessionGate(),
      ),
    );
  }
}


// Restores an existing Firebase session after refresh/relaunch.
// Explicit logout clears Firebase's persisted session, so this gate then shows LoginPage.
class AuthSessionGate extends StatefulWidget {
  const AuthSessionGate({super.key});

  @override
  State<AuthSessionGate> createState() => _AuthSessionGateState();
}


class _AuthSessionGateState extends State<AuthSessionGate> {
  bool _checking = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      // A fresh app data install must go through Login before restoring Firebase.
      // This marker is set only after a successful Login or Account creation.
      final prefs = await SharedPreferences.getInstance();
      const installLoginKey = 'dukaandesk_login_completed';
      final hasCompletedLogin = prefs.getBool(installLoginKey) ?? false;
      if (!hasCompletedLogin) {
        if (FirebaseAuth.instance.currentUser != null) {
          await FirebaseAuth.instance.signOut();
        }
        if (mounted) setState(() => _checking = false);
        return;
      }
      final user = await FirebaseAuth.instance.authStateChanges().first;
      if (user == null) {
        if (mounted) setState(() => _checking = false);
        return;
      }

      final profile = await FirebaseFirestore.instance
          .collection('users').doc(user.uid).get();
      if (!profile.exists) {
        await FirebaseAuth.instance.signOut();
        if (mounted) setState(() => _checking = false);
        return;
      }
      final data = profile.data() ?? <String, dynamic>{};
      final role = data['role'] as String?;
      const allowedRoles = {
        'Owner', 'Manager', 'Staff', 'Worker', 'Accountant', 'Cashier'
      };
      if (role == null || !allowedRoles.contains(role)) {
        await FirebaseAuth.instance.signOut();
        if (mounted) setState(() => _checking = false);
        return;
      }

      store.role = role;
      final shopInfo = await CloudSyncService.instance.ensureShopForOwner(
        user: user, profile: data,
      );
      final shopId = shopInfo['shopId'] as String;
      await store.activateLocalShop(shopId);
      final cloudResult = await CloudSyncService.instance.syncInitialSnapshot(
        shopId: shopId,
        uid: user.uid,
        localData: store.toDatabaseMap(),
        allowLegacyUpload: shopInfo['createdNow'] == true ||
            store.toDatabaseMap()['_shopId'] == shopId,
        onCloudData: store.loadFromCloudData,
      );
      await store.bindLocalShopId(shopId);
      final revision = await CloudSyncService.instance.currentRevision(shopId);
      store.enableCloudSync(shopId, revision: revision, status: cloudResult);
      store.refresh();

      if (!mounted){
         return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => Shell()),
      );
    } catch (e) {
      debugPrint('Session restore error: $e');
     if (mounted) {
  setState(() {
    _error = 'Session restore failed. Please login again.';
    _checking = false;
  });
}
    }
  }


  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Session could not be restored.'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const LoginPage()),
              ),
              child: const Text('Go to Login'),
            ),
          ]),
        ),
      );
    }
    return const LoginPage();
  }
}


// ---------- LOGIN ----------
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final idC = TextEditingController();
  final pwC = TextEditingController();
  final passwordFocus = FocusNode();
  bool hide = true;
  bool isLoggingIn = false;
  String role = 'Owner';

  @override
  void dispose() {
    idC.dispose();
    pwC.dispose();
    passwordFocus.dispose();
    super.dispose();
  }

  Future<void> login() async {
  if (isLoggingIn) return;
  final email = idC.text.trim();
  final password = pwC.text;

  if (email.isEmpty || password.isEmpty) {
    toast(context, 'Please enter your email and password.');
    return;
  }

  setState(() => isLoggingIn = true);
  try {
    final credential =
        await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email,
      password: password,
    );

    final user = credential.user;
    if (user == null) {
      if (mounted) toast(context, 'Login failed. Please try again.');
      return;
    }

    var profile = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    var recoveredMissingProfile = false;

    // Recover an Auth-only account left behind by failed signup.
    // Create a new isolated shop/profile; do not upload legacy device data.
    if (!profile.exists) {
      recoveredMissingProfile = true;
      final recoveredName = (user.displayName ?? '').trim().isNotEmpty
          ? user.displayName!.trim()
          : email.split('@').first;
      final shopRef = FirebaseFirestore.instance.collection('shops').doc();
      final userRef = FirebaseFirestore.instance.collection('users').doc(user.uid);
      final batch = FirebaseFirestore.instance.batch();
      batch.set(shopRef, {
        'name': '$recoveredName Shop',
        'ownerUid': user.uid,
        'createdAt': FieldValue.serverTimestamp(),
        'schemaVersion': 1,
      });
      batch.set(userRef, {
        'name': recoveredName,
        'email': user.email ?? email,
        'phone': '',
        'role': 'Owner',
        'shopId': shopRef.id,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
      profile = await userRef.get();
    }

    if (!profile.exists) {
      await FirebaseAuth.instance.signOut();
      if (mounted) toast(context, 'Profile recovery failed. Please try again.');
      return;
    }

    final profileData = profile.data() ?? <String, dynamic>{};
    final assignedRole = profileData['role'] as String?;

    const allowedRoles = {
      'Owner',
      'Manager',
      'Staff',
      'Worker',
      'Accountant',
      'Cashier',
    };

    if (assignedRole == null || !allowedRoles.contains(assignedRole)) {
      await FirebaseAuth.instance.signOut();
      if (mounted) {
        toast(context, 'Invalid account role. Contact the owner.');
      }
      return;
    }

    if (!mounted) return;

    store.role = assignedRole;
    try {
      final shopInfo = await CloudSyncService.instance.ensureShopForOwner(
        user: user, profile: profileData,
      );
      final shopId = shopInfo['shopId'] as String;
      await store.activateLocalShop(shopId);
      final cloudResult = await CloudSyncService.instance.syncInitialSnapshot(
        shopId: shopId,
        uid: user.uid,
        localData: store.toDatabaseMap(),
        allowLegacyUpload: !recoveredMissingProfile &&
            (shopInfo['createdNow'] == true ||
            store.toDatabaseMap()['_shopId'] == shopId),
        onCloudData: store.loadFromCloudData,
      );
      await store.bindLocalShopId(shopId);
      final cloudRevision = await CloudSyncService.instance.currentRevision(shopId);
      store.enableCloudSync(shopId, revision: cloudRevision, status: cloudResult);
      store.refresh();
    } catch (e) {
      debugPrint('Initial cloud sync could not finish: $e');
      store.cloudStatus = 'Cloud setup needed';
      store.refresh();
      if (mounted) toast(context, 'Login ho gaya; cloud sync issue: $e');
    }
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dukaandesk_login_completed', true);
    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => Shell()),
    );
  } on FirebaseAuthException catch (e) {
    if (!mounted) return;

    final message = switch (e.code) {
      'user-not-found' => 'No account found with this email.',
      'wrong-password' || 'invalid-credential' =>
        'Incorrect email or password.',
      'invalid-email' => 'Please enter a valid email address.',
      'too-many-requests' => 'Too many attempts. Try again later.',
      _ => e.message ?? 'Login failed.',
    };

    toast(context, message);
  } catch (e) {
    if (mounted) toast(context, 'Login error: $e');
  } finally {
    if (mounted) setState(() => isLoggingIn = false);
  }
}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 420),
            child: box(
              pad: EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/images/DukaanDesk_logo.webp',
                    width: 250,
                    height: 190,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.storefront, size: 64, color: brandLight),
                        SizedBox(height: 8),
                        Text(appName.toUpperCase(), style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2,
                        )),
                        Text(appTagline, style: TextStyle(color: muted)),
                      ],
                    ),
                  ),
                  SizedBox(height: 22),
                  tf(idC, 'Email', icon: Icons.person_outline, onSubmit: (_) => passwordFocus.requestFocus()),
                  // Password: eye closed (visibility_off) = hidden,
                  //           eye open (visibility)       = visible.
                  TextField(
                    controller: pwC,
                    focusNode: passwordFocus,
                    obscureText: hide,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => login(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      isDense: true,
                      prefixIcon: Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: hide ? 'Show password' : 'Hide password',
                        onPressed: () => setState(() => hide = !hide),
                        icon: Icon(
                          hide
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => ForgotPasswordPage()),
                      ),
                      child: Text('Forgot Password'),
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: isLoggingIn ? null : login,
                      icon: isLoggingIn
                          ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(Icons.login),
                      label: Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Login'),
                      ),
                    ),
                  ),
                  SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => CreateAccountPage()),
                      ),
                      icon: Icon(Icons.person_add_alt_1),
                      label: Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Create New Account'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CreateAccountPage extends StatefulWidget {
  const CreateAccountPage({super.key});
  @override
  State<CreateAccountPage> createState() => _CreateAccountPageState();
}

class _CreateAccountPageState extends State<CreateAccountPage> {
  final nameC = TextEditingController();
  final emailC = TextEditingController();
  final phoneC = TextEditingController();
  final pwC = TextEditingController();
  final cfC = TextEditingController();
  final nameFocus = FocusNode();
  final emailFocus = FocusNode();
  final phoneFocus = FocusNode();
  final passwordFocus = FocusNode();
  final confirmPasswordFocus = FocusNode();
  String selectedCountryCode = '+92';
  String selectedCountryFlag = '🇵🇰';
  String selectedCountryName = 'Pakistan';
  bool hidePw = true;
  bool hideCf = true;
  bool creating = false;
  String selectedRole = 'Owner';

  @override
  void dispose() {
    for (final c in [nameC, emailC, phoneC, pwC, cfC]) {
      c.dispose();
    }
    nameFocus.dispose();
    emailFocus.dispose();
    phoneFocus.dispose();
    passwordFocus.dispose();
    confirmPasswordFocus.dispose();
    super.dispose();
  }

Future<void> create() async {
  if (creating) return;

  final name = nameC.text.trim();
  final email = emailC.text.trim();
  final digits = phoneC.text.trim();
  final phone = digits.isEmpty ? '' : '$selectedCountryCode$digits';

  if (name.isEmpty) {
    nameFocus.requestFocus();
    toast(context, 'Please enter your full name.');
    return;
  }
  if (email.isEmpty ||
      !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    emailFocus.requestFocus();
    toast(context, 'Please enter a valid email address.');
    return;
  }
  if (pwC.text.length < 6) {
    passwordFocus.requestFocus();
    toast(context, 'Password must be at least 6 characters.');
    return;
  }
  if (cfC.text.isEmpty || pwC.text != cfC.text) {
    confirmPasswordFocus.requestFocus();
    toast(context, 'Please confirm your password correctly.');
    return;
  }
  // Existing local business data must not block a new signup.
  // New accounts activate an isolated shop snapshot below, so old data stays scoped to its shop.

  setState(() => creating = true);
  User? user;
  try {
    // Create auth account once. If a previous attempt created Auth but failed
    // profile setup, sign in and safely resume provisioning instead of duplicating.
    try {
      final credential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: pwC.text,
      );
      user = credential.user;
    } on FirebaseAuthException catch (e) {
      if (e.code != 'email-already-in-use') rethrow;
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: pwC.text,
      );
      user = credential.user;
      if (user == null) rethrow;
      final existingProfile = await FirebaseFirestore.instance
          .collection('users').doc(user.uid).get();
      if (existingProfile.exists) {
        await FirebaseAuth.instance.signOut();
        if (mounted) toast(context, 'This email is already registered. Please login.');
        return;
      }
      // Auth-only account from a failed earlier signup: continue setup below.
    }


    if (user == null) {
      if (mounted) toast(context, 'Account creation failed. Please try again.');
      return;
    }

    await user.updateDisplayName(name);
    final shopRef = FirebaseFirestore.instance.collection('shops').doc();
    final userRef = FirebaseFirestore.instance.collection('users').doc(user.uid);
    final batch = FirebaseFirestore.instance.batch();
    batch.set(shopRef, {
      'name': '$name Shop',
      'ownerUid': user.uid,
      'createdAt': FieldValue.serverTimestamp(),
      'schemaVersion': 1,
    });
    batch.set(userRef, {
      'name': name,
      'email': email,
      'phone': phone,
      'role': selectedRole,
      'shopId': shopRef.id,
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();

    if (!mounted) return;
    store.role = selectedRole;
    if (store.shopName == 'My Mobile Shop') store.shopName = '$name Shop';
    await store.activateLocalShop(shopRef.id);
    await store.bindLocalShopId(shopRef.id);

    String syncStatus = 'Cloud connected';
    int cloudRevision = 0;
    try {
      syncStatus = await CloudSyncService.instance.syncInitialSnapshot(
        shopId: shopRef.id,
        uid: user.uid,
        localData: store.toDatabaseMap(),
        // A newly created account must start with its own empty shop snapshot.
        // Never upload legacy device data into this new shop during signup.
        allowLegacyUpload: false,
        onCloudData: store.loadFromCloudData,
      );
      cloudRevision = await CloudSyncService.instance.currentRevision(shopRef.id);
    } catch (e) {
      debugPrint('Initial cloud sync after signup error: $e');
      syncStatus = 'Offline / pending';
    }
    if (!mounted) return;
    store.enableCloudSync(shopRef.id, revision: cloudRevision, status: syncStatus);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dukaandesk_login_completed', true);
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => Shell()),
      (route) => false,
    );
  } on FirebaseAuthException catch (e) {
    if (!mounted) return;
    final message = switch (e.code) {
      'email-already-in-use' => 'This email is already registered. Please login.',
      'invalid-email' => 'Invalid email address.',
      'weak-password' => 'Please choose a stronger password.',
      'wrong-password' || 'invalid-credential' => 'Email is registered but password is incorrect. Please login or reset password.',
      _ => e.message ?? 'Account creation failed.',
    };
    toast(context, message);
  } catch (e) {
    if (mounted) toast(context, 'Account setup could not finish: $e. Please try Login with the same email/password to resume.');
  } finally {
    if (mounted) setState(() => creating = false);
  }
}

  Widget passwordField(
    TextEditingController c,
    String label,
    bool hidden,
    VoidCallback toggle,
    IconData icon,
    {FocusNode? focusNode, ValueChanged<String>? onSubmitted}
  ) {
    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        focusNode: focusNode,
        onSubmitted: onSubmitted,
        textInputAction: onSubmitted == null ? TextInputAction.next : TextInputAction.done,
        obscureText: hidden,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          prefixIcon: Icon(icon),
          suffixIcon: IconButton(
            tooltip: hidden ? 'Show password' : 'Hide password',
            onPressed: toggle,
            icon: Icon(
              hidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Create Account'), backgroundColor: panel),
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 440),
            child: box(
              pad: EdgeInsets.all(26),
              child: Column(
                children: [
                  tf(nameC, 'Full Name', icon: Icons.person_outline, onSubmit: (_) => emailFocus.requestFocus(), focusNode: nameFocus),
                  dd(
                    'Account Role',
                    selectedRole,
                    ['Owner', 'Manager', 'Accountant', 'Worker'],
                    (v) => setState(() => selectedRole = v),
                  ),
                  tf(emailC, 'Email', icon: Icons.email_outlined, onSubmit: (_) => phoneFocus.requestFocus(), focusNode: emailFocus),
                

    
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 145,
                        child: InkWell(
                          onTap: () {
                            showCountryPicker(
                              context: context,
                              showPhoneCode: true,
                              favorite: ['PK'],
                              countryListTheme: CountryListThemeData(
                                backgroundColor: panel,
                                textStyle: TextStyle(
                                  color: isDark ? Colors.white : Colors.black,
                                ),
                                searchTextStyle: TextStyle(
                                  color: isDark ? Colors.white : Colors.black,
                                ),
                                inputDecoration: const InputDecoration(
                                  hintText: 'Search country',
                                  prefixIcon: Icon(Icons.search),
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              onSelect: (Country country) {
                                setState(() {
                                  selectedCountryCode = '+${country.phoneCode}';
                                  selectedCountryFlag = country.flagEmoji;
                                  selectedCountryName = country.name;
                                });
                              },
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 17,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(color: borderColor),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  selectedCountryFlag,
                                  style: const TextStyle(fontSize: 20),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    selectedCountryCode,
                                    style: TextStyle(
                                      color: brand,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const Icon(Icons.arrow_drop_down),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: tf(
                          phoneC,
                          'Mobile Number',
                          phone: true,
                          icon: Icons.phone_outlined,
                          hint: '3001234567',
                          onSubmit: (_) => passwordFocus.requestFocus(),
                          focusNode: phoneFocus,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

 
const SizedBox(height: 12),

                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('This account will be the $selectedRole of a new shop.'),
                  ),
                  passwordField(
                    pwC,
                    'Password',
                    hidePw,
                    () => setState(() => hidePw = !hidePw),
                    Icons.lock_outline,
                    focusNode: passwordFocus,
                    onSubmitted: (_) => confirmPasswordFocus.requestFocus(),
                  ),
                  passwordField(
                    cfC,
                    'Confirm Password',
                    hideCf,
                    () => setState(() => hideCf = !hideCf),
                    Icons.lock_reset,
                    focusNode: confirmPasswordFocus,
                    onSubmitted: (_) => create(),
                  ),
                  SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: creating ? null : create,
                      child: Text(
                        creating ? 'Creating & Syncing...' : 'Create Account',
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: creating ? null : () => Navigator.pop(context),
                    child: Text('Already have an account? Login'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});
  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final c = TextEditingController();
  bool sending = false;

  Future<void> sendReset() async {
    if (sending) return;
    final email = c.text.trim();
    if (email.isEmpty || !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      toast(context, 'Please enter a valid email address.');
      return;
    }
    setState(() => sending = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      toast(context, 'Password reset email sent. Please check your inbox.', ok: true);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final message = switch (e.code) {
        'user-not-found' => 'No account found with this email.',
        'invalid-email' => 'Invalid email address.',
        'too-many-requests' => 'Please try again later.',
        _ => e.message ?? 'Password reset failed.',
      };
      toast(context, message);
    } catch (e) {
      if (mounted) toast(context, 'Error sending reset email: $e');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Password Reset'), backgroundColor: panel),
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 420),
            child: box(
              pad: EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_reset, size: 60, color: brandLight),
                  SizedBox(height: 16),
                  Text(
  'Enter your registered email address.',
  style: TextStyle(color: muted),
),
SizedBox(height: 18),
tf(c, 'Email Address', icon: Icons.email_outlined, onSubmit: (_) => sendReset()),
SizedBox(
  width: double.infinity,
  child: FilledButton(
    onPressed: sending ? null : sendReset,
    child: Padding(
      padding: EdgeInsets.all(12),
      child: Text(sending ? 'Sending...' : 'Reset Karein'),
    ),
  ),
),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text('Again Login'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
class PasswordResetPage extends StatefulWidget {
  final String oobCode;

  const PasswordResetPage({
    super.key,
    required this.oobCode,
  });

  @override
  State<PasswordResetPage> createState() =>
      _PasswordResetPageState();
}

class _PasswordResetPageState
    extends State<PasswordResetPage> {
  final newC = TextEditingController();
  final confirmC = TextEditingController();

  bool loading = true;
  bool saving = false;
  bool hideNew = true;
  bool hideConfirm = true;
  bool success = false;

  String email = '';
  String errorText = '';

  @override
  void initState() {
    super.initState();
    verifyCode();
  }

  Future<void> verifyCode() async {
    try {
      email = await FirebaseAuth.instance
          .verifyPasswordResetCode(widget.oobCode);
    } on FirebaseAuthException catch (e) {
      errorText = e.code == 'expired-action-code'
          ? 'This reset link has expired.'
          : 'Invalid or already used reset link.';
    } catch (_) {
      errorText = 'Unable to verify reset link.';
    }

    if (mounted) {
      setState(() => loading = false);
    }
  }

  Future<void> updatePassword() async {
    final password = newC.text;
    final confirm = confirmC.text;

    if (password.length < 6) {
      toast(context, 'Password must be at least 6 characters.');
      return;
    }

    if (password != confirm) {
      toast(context, 'Passwords do not match.');
      return;
    }

    setState(() => saving = true);

    try {
      await FirebaseAuth.instance.confirmPasswordReset(
        code: widget.oobCode,
        newPassword: password,
      );

      if (!mounted) return;

      setState(() => success = true);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      final message = switch (e.code) {
        'weak-password' => 'Please choose a stronger password.',
        'expired-action-code' => 'Reset link has expired.',
        'invalid-action-code' => 'Reset link is invalid or already used.',
        _ => e.message ?? 'Password update failed.',
      };

      toast(context, message);
    } catch (_) {
      if (mounted) {
        toast(context, 'Something went wrong.');
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  @override
  void dispose() {
    newC.dispose();
    confirmC.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('DukaanDesk - Password Reset'),
        backgroundColor: panel,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 420),
            child: box(
              pad: EdgeInsets.all(28),
              child: loading
                  ? Center(child: CircularProgressIndicator())
                  : errorText.isNotEmpty
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.error_outline,
                                size: 55, color: Colors.red),
                            SizedBox(height: 15),
                            Text(errorText),
                            SizedBox(height: 20),
                            FilledButton(
                              onPressed: () {
                                Navigator.pushAndRemoveUntil(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => LoginPage(),
                                  ),
                                  (_) => false,
                                );
                              },
                              child: Text('Back to Login'),
                            ),
                          ],
                        )
                      : success
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_circle,
                                    size: 60, color: Colors.green),
                                SizedBox(height: 15),
                                Text(
                                  'Password updated successfully!',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                                SizedBox(height: 20),
                                FilledButton(
                                  onPressed: () {
                                    Navigator.pushAndRemoveUntil(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => LoginPage(),
                                      ),
                                      (_) => false,
                                    );
                                  },
                                  child: Text('Go to Login'),
                                ),
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.lock_reset,
                                    size: 60, color: brandLight),
                                SizedBox(height: 15),
                                Text(
                                  'Create New Password',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold),
                                ),
                                SizedBox(height: 8),
                                Text(email,
                                    style: TextStyle(color: muted)),
                                SizedBox(height: 22),
                                TextField(
                                  controller: newC,
                                  obscureText: hideNew,
                                  decoration: InputDecoration(
                                    labelText: 'New Password',
                                    prefixIcon: Icon(Icons.lock_outline),
                                    suffixIcon: IconButton(
                                      onPressed: () => setState(
                                          () => hideNew = !hideNew),
                                      icon: Icon(hideNew
                                          ? Icons.visibility_off
                                          : Icons.visibility),
                                    ),
                                  ),
                                ),
                                SizedBox(height: 15),
                                TextField(
                                  controller: confirmC,
                                  obscureText: hideConfirm,
                                  decoration: InputDecoration(
                                    labelText: 'Confirm Password',
                                    prefixIcon: Icon(Icons.lock_reset),
                                    suffixIcon: IconButton(
                                      onPressed: () => setState(
                                          () => hideConfirm = !hideConfirm),
                                      icon: Icon(hideConfirm
                                          ? Icons.visibility_off
                                          : Icons.visibility),
                                    ),
                                  ),
                                ),
                                SizedBox(height: 22),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton(
                                    onPressed:
                                        saving ? null : updatePassword,
                                    child: Padding(
                                      padding: EdgeInsets.all(12),
                                      child: Text(
                                        saving
                                            ? 'Updating...'
                                            : 'Update Password',
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------- SHELL / NAVIGATION ----------
class NavItem {
  final String en, ur;
  final IconData icon;
  final Set<String> roles;
  final Widget Function() build;
  NavItem(this.en, this.ur, this.icon, this.roles, this.build);
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int idx = 0;
  static const all = {
    'Owner', 
    'Manager', 
    'Cashier', 
    'Accountant',
    'Staff',
    'Worker',
  };

  List<NavItem> items() => [
    NavItem(
      'Dashboard',
      'Dashboard',
      Icons.dashboard_outlined,
      all,
      () => DashboardPage(onGo: go),
    ),
    NavItem('Counter (POS)', 'Counter', Icons.point_of_sale, {
      'Owner',
      'Manager',
      'Cashier',
    }, () => CounterPage()),
    NavItem(
      'Sales History',
      'Sales History',
      Icons.history,
      all,
      () => SalesHistoryPage(),
    ),
    NavItem(
      'Khata & Udhaar',
      'Khata & Udhaar',
      Icons.menu_book_outlined,
      all,
      () => KhataPage(),
    ),
    NavItem(
      'Customers',
      'Customers',
      Icons.people_outline,
      all,
      () => CustomersPage(),
    ),
    NavItem(
      'Inventory & Godam',
      'Godam / Stock',
      Icons.inventory_2_outlined,
      {'Owner', 'Manager', 'Cashier'},
      () => GodamPage(),
    ),
        NavItem(
      'Mobile Inventory',
      'Mobile Stock',
      Icons.phone_android,
      {'Owner', 'Manager', 'Cashier'},
      () => MobileInventoryPage(),
    ),
    NavItem('Repairs', 'Repair', Icons.build_outlined, {
      'Owner',
      'Manager',
      'Cashier',
    }, () => RepairPage()),
    NavItem('Day Book', 'Roznamcha', Icons.receipt_long_outlined, {
      'Owner',
      'Manager',
      'Accountant',
    }, () => RoznamchaPage()),
    NavItem('Reports', 'Reports / Hisaab', Icons.bar_chart, {
      'Owner',
      'Manager',
      'Accountant',
    }, () => ReportsPage()),
    NavItem('Staff & Payroll', 'Staff & Tankhwah', Icons.badge_outlined, {
      'Owner',
      'Accountant',
    }, () => StaffPage()),
    NavItem(
      'Settings',
      'Settings',
      Icons.settings_outlined,
      all,
      () => SettingsPage(),
    ),
  ];

  List<NavItem> visible() => items(); 


  void go(String en) {
    final v = visible();
    final i = v.indexWhere((e) => e.en == en);
    if (i >= 0) setState(() => idx = i);
  }

  Widget sidebar(List<NavItem> v, {bool drawer = false}) => Container(
    width: 236,
    color: panel,
    child: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 22),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/images/DukaanDesk_logo.webp',
                  width: 190,
                  height: 76,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.storefront, color: brandLight, size: 30),
                      SizedBox(width: 10),
                      Text(appName.toUpperCase(), style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                      )),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                for (var i = 0; i < v.length; i++)
                  ListTile(
                    selected: i == idx,
                    selectedTileColor: brand.withAlpha(70),
                    selectedColor: brandLight,
                    leading: Icon(v[i].icon),
                    title: Text(t(v[i].en, v[i].ur)),
                    onTap: () {
                      setState(() => idx = i);
                      if (drawer) Navigator.pop(context);
                    },
                  ),
              ],
            ),
          ),
          ListTile(
            leading: Icon(Icons.logout, color: Colors.redAccent),
            title: Text('Logout'),
            onTap: () async {
              final navigator = Navigator.of(context);
              final messenger = ScaffoldMessenger.of(context);

              // Save local data before signing out.
              try {
                await store.flush(throwOnLocalError: true);
              } catch (e) {
                if (messenger.mounted) {
                  messenger.hideCurrentSnackBar();
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        'Data save nahi hua. Logout cancel kar diya gaya. Error: $e',
                      ),
                    ),
                  );
                }
                return;
              }

              store.disableCloudSync();
              await FirebaseAuth.instance.signOut();

              if (!navigator.mounted) return;

              navigator.pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => LoginPage()),
                (route) => false,
              );
            },
          ),
        ],
      ),
    ),
  );

  Widget topBar(String title, {bool compact = false}) => Container(
    height: 64,
    padding: EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      color: panel,
      border: Border(bottom: BorderSide(color: borderColor)),
    ),
    child: Row(
      children: [
        if (!compact)
          Expanded(
            child: Text(
              title,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          )
        else
          Spacer(),
        TextButton.icon(
          onPressed: () => store.setRoman(!store.roman),
          icon: Icon(Icons.translate, size: 18),
          label: Text(store.roman ? 'Roman Urdu' : 'English'),
        ),
        SizedBox(width: 6),
        Icon(Icons.cloud_done_outlined, size: 18, color: brandLight),
        SizedBox(width: 4),
        if (!compact)
          Text(store.cloudStatus, style: TextStyle(fontSize: 12)),
        SizedBox(width: 10),
        Chip(
          label: Text(store.role),
          avatar: Icon(Icons.person, size: 16),
          visualDensity: VisualDensity.compact,
        ),
      ],
    ),
  );

  KeyEventResult _handleModuleKeys(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final key = event.logicalKey;
    final primary = FocusManager.instance.primaryFocus;
    final focusedWidget = primary?.context?.widget;
    final editingText = focusedWidget is EditableText;

    // Text fields keep their normal cursor/selection keys. POS has its own
    // child handler for product selection while its search field is focused.
    if (editingText) return KeyEventResult.ignored;


    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final ctx = primary?.context;
      if (ctx != null) {
        Actions.maybeInvoke(ctx, const ActivateIntent());
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // Up/Down move through focusable controls and records in the current page.
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final direction = key == LogicalKeyboardKey.arrowDown
          ? TraversalDirection.down
          : TraversalDirection.up;
      final moved = primary?.focusInDirection(direction) ?? false;
      return moved ? KeyEventResult.handled : KeyEventResult.ignored;
    }

    // Left/Right are reserved for switching modules (not Up/Down).
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowLeft) {
      final v = visible();
      final delta = key == LogicalKeyboardKey.arrowRight ? 1 : -1;
      setState(() => idx = (idx + delta + v.length) % v.length);
      node.requestFocus();
      return KeyEventResult.handled;
    }

    // Ctrl+PageDown / Ctrl+PageUp provide an alternative module shortcut.
    if (event.logicalKey == LogicalKeyboardKey.pageDown &&
        HardwareKeyboard.instance.isControlPressed) {
      final v = visible();
      setState(() => idx = (idx + 1) % v.length);
      node.requestFocus();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.pageUp &&
        HardwareKeyboard.instance.isControlPressed) {
      final v = visible();
      setState(() => idx = (idx - 1 + v.length) % v.length);
      node.requestFocus();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _handleModuleKeys,
      child: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final v = visible();
        if (idx >= v.length) idx = 0;
        final wide = MediaQuery.of(context).size.width >= 900;
        final body = FocusTraversalGroup(
          policy: ReadingOrderTraversalPolicy(),
          child: IndexedStack(
            index: idx,
            children: [
              for (var pageIndex = 0; pageIndex < v.length; pageIndex++)
                Focus(
                  skipTraversal: true,
                  descendantsAreFocusable: pageIndex == idx,
                  descendantsAreTraversable: pageIndex == idx,
                  child: v[pageIndex].build(),
                ),
            ],
          ),
        );
        final title = t(v[idx].en, v[idx].ur);

        if (wide) {
          return Scaffold(
            body: Row(
              children: [
                sidebar(v),
                Expanded(
                  child: Column(
                    children: [
                      topBar(title),
                      Expanded(child: body),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(
            backgroundColor: panel,
            title: Text(title),
            actions: [
              IconButton(
                tooltip: 'Language',
                onPressed: () => store.setRoman(!store.roman),
                icon: Icon(Icons.translate),
              ),
              Padding(
                padding: EdgeInsets.only(right: 12),
                child: Icon(Icons.cloud_done_outlined, color: brandLight),
              ),
            ],
          ),
          drawer: Drawer(child: sidebar(v, drawer: true)),
          body: body,
        );
      },
    ),
    );
  }
}

// ---------- DASHBOARD ----------
class DashboardPage extends StatelessWidget {
  final void Function(String) onGo;
  const DashboardPage({super.key, required this.onGo});

  Widget weekChart() {
    final now = DateTime.now();
    final days = [
      for (var i = 6; i >= 0; i--)
        DateTime(now.year, now.month, now.day).subtract(Duration(days: i)),
    ];
    final vals = [
      for (final d in days)
        store.sales
            .where((x) => sameDay(x.date, d))
            .fold<int>(0, (a, x) => a + x.total),
    ];
    final mx = vals.fold<int>(0, (a, b) => b > a ? b : a);
    final names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return box(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('Last 7 days sales', 'Pichle 7 din ki Sales'),
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 12),
          SizedBox(
            height: 140,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            vals[i] == 0 ? '' : compact(vals[i]),
                            style: TextStyle(fontSize: 10, color: muted),
                          ),
                          SizedBox(height: 4),
                          Container(
                            height: mx == 0
                                ? 2.0
                                : (90 * vals[i] / mx).clamp(2, 90).toDouble(),
                            decoration: BoxDecoration(
                              color: i == 6 ? brandLight : brand.withAlpha(150),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            names[days[i].weekday - 1],
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget lowStockList() {
    final low = groupProducts(store.products).where(groupIsLow).take(5).toList();
    if (low.isEmpty) return SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: 24),
        Text(
          t('Low stock alert', 'Kam stock alert'),
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: 12),
        for (final g in low)
          Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: box(
              pad: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.warning_amber, color: Colors.redAccent, size: 20),
                  SizedBox(width: 10),
                  Expanded(child: Text(itemLabel(g.first))),
                  Text(
                    '${qtyStr(g.fold<double>(0, (a, p) => a + p.shopQty))} ${g.first.unit} bacha',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todaySales = store.sales.where((s) => sameDay(s.date, now));
    final salesTotal = todaySales.fold<int>(0, (s, e) => s + e.total);
    final margin = todaySales.fold<int>(0, (s, e) => s + e.total - e.cost);
    final lowCount = groupProducts(store.products).where(groupIsLow).length;
    final openRepairs = store.repairs
        .where((r) => r.status != 'Delivered')
        .length;
    final todayCash = store.net('Cash', today);

    return SingleChildScrollView(
      padding: EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header(
            'Welcome back!',
            t('Here is today\'s shop overview.', 'Aaj ki dukaan ka khulasa.'),
          ),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              statCard(
                t('Today\'s Sales', 'Aaj ki Sales'),
                money(salesTotal),
                Icons.payments_outlined,
              ),
              statCard(
                t('Today\'s Margin', 'Aaj ka Munafa'),
                money(margin),
                Icons.trending_up,
                color: Colors.lightGreenAccent,
              ),
              statCard(
                t('Cash in Drawer', 'Galla (Cash)'),
                money(store.cashInDrawer),
                Icons.account_balance_wallet_outlined,
                color: Colors.amber,
              ),
              statCard(
                t('Today\'s Cash Flow', 'Aaj ka Cash Flow'),
                money(todayCash),
                Icons.swap_vert,
                color: Colors.cyanAccent,
              ),
              statCard(
                'Lena (Receivable)',
                money(store.lena),
                Icons.south_west,
                color: Colors.greenAccent,
              ),
              statCard(
                'Dena (Payable)',
                money(store.dena),
                Icons.north_east,
                color: Colors.orangeAccent,
              ),
              statCard(
                t('Low Stock', 'Kam Stock'),
                '$lowCount',
                Icons.warning_amber,
                color: Colors.redAccent,
              ),
              statCard(
                t('Open Repairs', 'Open Repairs'),
                '$openRepairs',
                Icons.build_outlined,
                color: Colors.orange,
              ),
            ],
          ),
          SizedBox(height: 24),
          Text(
            t('Quick Actions', 'Fori Kaam'),
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => onGo('Counter (POS)'),
                icon: Icon(Icons.add_shopping_cart),
                label: Text(t('New Sale', 'Nayi Sale')),
              ),
              FilledButton.tonalIcon(
                onPressed: () => onGo('Khata & Udhaar'),
                icon: Icon(Icons.menu_book),
                label: Text('Khata'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => onGo('Inventory & Godam'),
                icon: Icon(Icons.inventory),
                label: Text(t('Add Stock', 'Stock Add')),
              ),
              FilledButton.tonalIcon(
                onPressed: () => onGo('Repairs'),
                icon: Icon(Icons.build),
                label: Text(t('New Repair', 'Nayi Repair')),
              ),
            ],
          ),
          SizedBox(height: 24),
          weekChart(),
          lowStockList(),
          SizedBox(height: 24),
          Text(
            t('Recent Sales', 'Haalia Sales'),
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 12),
          if (store.sales.isEmpty)
            box(
              child: Column(
                children: [
                  Icon(Icons.receipt_long, color: muted, size: 40),
                  SizedBox(height: 8),
                  Text(
                    t('No sales yet.', 'Abhi koi sale nahi.'),
                    style: TextStyle(color: muted),
                  ),
                  if (store.products.isEmpty) ...[
                    SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: store.loadDemo,
                      icon: Icon(Icons.science_outlined),
                      label: Text(t('Load demo data', 'Demo data load karein')),
                    ),
                  ],
                ],
              ),
            )
          else
            for (final s in store.sales.take(6))
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: box(
                  pad: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      Text(s.invoice, style: TextStyle(color: brandLight)),
                      SizedBox(width: 12),
                      Expanded(child: Text(s.customer)),
                      Text(
                        money(s.total),
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

// ---------- COUNTER (POS) ----------
class CounterPage extends StatefulWidget {
  const CounterPage({super.key});
  @override
  State<CounterPage> createState() => _CounterPageState();
}

class _CounterPageState extends State<CounterPage> {
  final search = TextEditingController();
  final cashC = TextEditingController();
  final cardC = TextEditingController();
  final udhaarC = TextEditingController();
  final cart = <CartLine>[];
  Party? party;
  final discountC = TextEditingController();
  bool discountPercent = true; // true = %, false = fixed Rs
  int selectedProductIndex = 0;

  List<Product> get matchingProducts {
    final q = search.text.trim().toLowerCase();
    return store.products.where((p) =>
      q.isEmpty ||
      p.name.toLowerCase().contains(q) ||
      p.model.toLowerCase().contains(q) ||
      p.color.toLowerCase().contains(q) ||
      p.ram.toLowerCase().contains(q) ||
      p.storage.toLowerCase().contains(q) ||
      p.category.toLowerCase().contains(q) ||
      p.imei.contains(q) ||
      p.imei2.contains(q) ||
      p.barcodes.any((b) => b.contains(q))
    ).take(60).toList();
  }

  int get subtotal => cart.fold<int>(0, (s, l) => s + l.total);

  /// Discount in paisa (percentage or fixed amount, never above the bill).
  int get discount {
    final text = discountC.text.trim().replaceAll(',', '');
    final raw = double.tryParse(text) ?? 0;
    if (raw <= 0 || subtotal <= 0) return 0;
    final d = discountPercent
        ? (subtotal * (raw > 100 ? 100 : raw) / 100).round()
        : (raw * 100).round();
    return d > subtotal ? subtotal : d;
  }

  int get tax => store.taxOf(subtotal - discount);
  int get total => subtotal - discount + tax;

  @override
  void dispose() {
    for (final c in [search, cashC, cardC, udhaarC, discountC]) {
      c.dispose();
    }
    super.dispose();
  }

  void addToCart(Product p) {
    if (p.shopQty <= 0 && !store.allowNegative) {
      return toast(context, '${p.name}: shop mein stock nahi.');
    }
    if (p.unit != 'pcs') return askQty(p);
    final i = cart.indexWhere((l) => l.p == p);
    if (i >= 0) {
      if (p.imei.isNotEmpty || p.imei2.isNotEmpty) {
        return toast(context, 'Ye IMEI wala phone pehle se bill mein hai.');
      }
      setState(() => cart[i].qty += 1);
    } else {
      setState(() => cart.add(CartLine(p, 1, p.price)));
    }
  }

  void askQty(Product p) {
    final q = TextEditingController();
    formDialog(
      context,
      '${p.name} (${p.unit})',
      (set) => Column(
        children: [
          Text(
            'Rate: ${money(p.price)} / ${p.unit}',
            style: TextStyle(color: muted),
          ),
          SizedBox(height: 12),
          tf(q, 'Quantity (${p.unit})', num: true),
        ],
      ),
      'Add',
      () {
        final v = toQty(q.text);
        if (v <= 0) {
          toast(context, 'Valid quantity likhein.');
          return false;
        }
        final i = cart.indexWhere((l) => l.p == p);
        setState(() {
          if (i >= 0) {
            cart[i].qty += v;
          } else {
            cart.add(CartLine(p, v, p.price));
          }
        });
        return true;
      },
    );
  }

  void editLine(CartLine l) {
    final q = TextEditingController(text: qtyStr(l.qty));
    final pr = TextEditingController(text: (l.price / 100).toString());
    formDialog(
      context,
      itemLabel(l.p),
      (set) => Column(
        children: [
          tf(q, 'Quantity (${l.p.unit})', num: true),
          tf(pr, 'Price per ${l.p.unit} (Rs)', num: true),
        ],
      ),
      'Update',
      () {
        final nq = toQty(q.text), np = toPaisa(pr.text);
        if (nq <= 0 || np < 0) {
          toast(context, 'Quantity/price theek likhein.');
          return false;
        }
        setState(() {
          l.qty = nq;
          l.price = np;
        });
        return true;
      },
    );
  }

  void onScan(String v) {
    final code = v.trim();
    Product? p = store.findByCode(code);
    if (p == null) {
      final matches = matchingProducts;
      if (matches.isNotEmpty) {
        final safeIndex = selectedProductIndex.clamp(0, matches.length - 1).toInt();
        p = matches[safeIndex];
      }
    }
    if (p == null) {
      toast(context, 'Koi matching item nahi mila.');
    } else {
      addToCart(p);
      search.clear();
      selectedProductIndex = 0;
      setState(() {});
    }
  }

  KeyEventResult _handlePosKeys(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final focused = FocusManager.instance.primaryFocus?.context?.widget;
    final isSearchField = focused is EditableText &&
        focused.controller == search;
    if (!isSearchField) return KeyEventResult.ignored;

    final matches = matchingProducts;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (matches.isEmpty) return KeyEventResult.ignored;
      setState(() => selectedProductIndex =
          (selectedProductIndex + 1).clamp(0, matches.length - 1).toInt());
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (matches.isEmpty) return KeyEventResult.ignored;
      setState(() => selectedProductIndex =
          (selectedProductIndex - 1).clamp(0, matches.length - 1).toInt());
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (matches.isEmpty) return KeyEventResult.ignored;
      final index = selectedProductIndex.clamp(0, matches.length - 1).toInt();
      addToCart(matches[index]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void fill({int cash = 0, int card = 0, int ud = 0}) {
    cashC.text = cash == 0 ? '' : (cash / 100).toString();
    cardC.text = card == 0 ? '' : (card / 100).toString();
    udhaarC.text = ud == 0 ? '' : (ud / 100).toString();
    setState(() {});
  }

  void complete() {
    final t0 = total;
    var cash = toPaisa(cashC.text), card = toPaisa(cardC.text);
    final ud = toPaisa(udhaarC.text);
    if (cashC.text.trim().isEmpty &&
        cardC.text.trim().isEmpty &&
        udhaarC.text.trim().isEmpty) {
      cash = t0;
    }
    final disc = discount;
    final err = store.checkout(cart, party, cash, card, ud, discount: disc);
    if (err != null) return toast(context, err);
    final sale = store.sales.first;
    setState(() {
      cart.clear();
      party = null;
      search.clear();
      discountC.clear();
      discountPercent = true;
    });
    fill();
    showReceipt(context, sale);
    if (store.autoPrint) printReceipt(context, sale);
  }

  Widget productPane(bool wide) {
    final list = matchingProducts;
    if (selectedProductIndex >= list.length) selectedProductIndex = 0;
    final listView = list.isEmpty
        ? Center(
            child: Text(
              store.products.isEmpty
                  ? 'Pehle Godam mein items add karein.'
                  : 'Koi item nahi mila.',
              style: TextStyle(color: muted),
            ),
          )
        : ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, _) => Divider(height: 1),
           itemBuilder: (_, i) {
  final p = list[i];

  return ListTile(
    dense: true,
    selected: i == selectedProductIndex,
    selectedTileColor: brand.withAlpha(65),
    title: Text(itemLabel(p)),
    isThreeLine: itemSpecs(p).isNotEmpty || itemImeis(p).isNotEmpty,
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${p.category} | Shop: ${qtyStr(p.shopQty)} ${p.unit}',
          style: TextStyle(
            color: p.shopQty <= 0 ? Colors.redAccent : muted,
          ),
        ),
        if (itemSpecs(p).isNotEmpty)
          Text(itemSpecs(p), style: TextStyle(color: muted)),
        if (itemImeis(p).isNotEmpty)
          Text(itemImeis(p), style: TextStyle(color: muted)),
      ],
    ),
    trailing: Text(
      '${money(p.price)}/${p.unit}',
      style: TextStyle(fontWeight: FontWeight.bold),
    ),
    onTap: () {
      setState(() => selectedProductIndex = i);
      addToCart(p);
    },
  );
},
          );
    return box(
      pad: EdgeInsets.all(12),
      child: Column(
        children: [
          tf(
            search,
            t('Search / scan barcode or IMEI', 'Naam / barcode / IMEI'),
            icon: Icons.qr_code_scanner,
            onChanged: (_) => setState(() => selectedProductIndex = 0),
            onSubmit: onScan,
          ),
          wide
              ? Expanded(child: listView)
              : SizedBox(height: 280, child: listView),
        ],
      ),
    );
  }

  Widget cartPane() {
    final t0 = total;
    final paid =
        toPaisa(cashC.text) + toPaisa(cardC.text) + toPaisa(udhaarC.text);
    final noneEntered =
        cashC.text.trim().isEmpty &&
        cardC.text.trim().isEmpty &&
        udhaarC.text.trim().isEmpty;
    return box(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shopping_cart_outlined, color: brandLight),
              SizedBox(width: 8),
              Text(
                'Bill (${cart.length})',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Spacer(),
              if (cart.isNotEmpty)
                TextButton(
                  onPressed: () => setState(cart.clear),
                  child: Text(t('Clear', 'Saaf')),
                ),
            ],
          ),
          Divider(),
          if (cart.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  t('Tap an item to add it.', 'Item par tap karein.'),
                  style: TextStyle(color: muted),
                ),
              ),
            )
          else
            for (final l in cart)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(itemLabel(l.p)),
                isThreeLine:
                    itemSpecs(l.p).isNotEmpty || itemImeis(l.p).isNotEmpty,
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${qtyStr(l.qty)} ${l.p.unit} x ${money(l.price)}',
                      style: TextStyle(color: muted),
                    ),
                    if (itemSpecs(l.p).isNotEmpty)
                      Text(itemSpecs(l.p), style: TextStyle(color: muted)),
                    if (itemImeis(l.p).isNotEmpty)
                      Text(itemImeis(l.p), style: TextStyle(color: muted)),
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      money(l.total),
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      onPressed: () => editLine(l),
                      icon: Icon(Icons.edit_outlined, size: 18),
                    ),
                    IconButton(
                      onPressed: () => setState(() => cart.remove(l)),
                      icon: Icon(
                        Icons.close,
                        size: 18,
                        color: Colors.redAccent,
                      ),
                    ),
                  ],
                ),
              ),
          Divider(),
          if (cart.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: tf(
                    discountC,
                    discountPercent ? 'Discount (%)' : 'Discount (Rs)',
                    num: true,
                    icon: Icons.local_offer_outlined,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                SizedBox(width: 8),
                ChoiceChip(
                  label: Text('%'),
                  selected: discountPercent,
                  onSelected: (_) => setState(() => discountPercent = true),
                ),
                SizedBox(width: 6),
                ChoiceChip(
                  label: Text('Rs'),
                  selected: !discountPercent,
                  onSelected: (_) => setState(() => discountPercent = false),
                ),
              ],
            ),
          if (discount > 0 || (store.taxOn && tax > 0)) ...[
            Row(
              children: [
                Text('Subtotal', style: TextStyle(color: muted)),
                Spacer(),
                Text(money(subtotal)),
              ],
            ),
            if (discount > 0) ...[
              SizedBox(height: 4),
              Row(
                children: [
                  Text('Discount', style: TextStyle(color: muted)),
                  Spacer(),
                  Text(
                    '-${money(discount)}',
                    style: TextStyle(color: Colors.greenAccent),
                  ),
                ],
              ),
            ],
            if (store.taxOn && tax > 0) ...[
              SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    'Tax (${qtyStr(store.taxRate)}%)',
                    style: TextStyle(color: muted),
                  ),
                  Spacer(),
                  Text(money(tax)),
                ],
              ),
            ],
            SizedBox(height: 8),
          ],
          Row(
            children: [
              Text(
                'TOTAL',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              Spacer(),
              Text(
                money(t0),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: brandLight,
                ),
              ),
            ],
          ),
          SizedBox(height: 14),
          partyDd(
            'Customer',
            party,
            store.parties.where((p) => p.customer).toList(),
            (v) {
              setState(() => party = v);
            },
            none: 'Walk-in customer',
          ),
          Row(
            children: [
              Expanded(
                child: tf(
                  cashC,
                  'Cash',
                  num: true,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: tf(
                  cardC,
                  'Card/Bank',
                  num: true,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: tf(
                  udhaarC,
                  'Udhaar',
                  num: true,
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              ActionChip(
                label: Text('Full Cash'),
                onPressed: () => fill(cash: t0),
              ),
              ActionChip(
                label: Text('Full Card'),
                onPressed: () => fill(card: t0),
              ),
              ActionChip(
                label: Text('Full Udhaar'),
                onPressed: () => fill(ud: t0),
              ),
            ],
          ),
          if (!noneEntered && paid != t0)
            Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                paid < t0
                    ? 'Baqi allocate karna: ${money(t0 - paid)}'
                    : 'Zyada: ${money(paid - t0)}',
                style: TextStyle(color: Colors.orangeAccent),
              ),
            ),
          SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: cart.isEmpty ? null : complete,
              icon: Icon(Icons.check_circle_outline),
              label: Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text(t('Complete Sale', 'Sale Mukammal Karein')),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _handlePosKeys,
      child: ListenableBuilder(
      listenable: store,
      builder: (context, _) => LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth >= 900) {
            return Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: productPane(true)),
                  SizedBox(width: 16),
                  SizedBox(
                    width: 430,
                    child: SingleChildScrollView(child: cartPane()),
                  ),
                ],
              ),
            );
          }
          return SingleChildScrollView(
            padding: EdgeInsets.all(12),
            child: Column(
              children: [productPane(false), SizedBox(height: 12), cartPane()],
            ),
          );
        },
      ),
      ),
    );
  }
}

// ---------- KHATA ----------
class KhataPage extends StatefulWidget {
  const KhataPage({super.key});
  @override
  State<KhataPage> createState() => _KhataPageState();
}

void paymentDialog(BuildContext context, Party p) {
  final amt = TextEditingController();
  var received = p.balance >= 0;
  formDialog(
    context,
    'Payment - ${p.name}',
    (set) => Column(
      children: [
        Row(
          children: [
            ChoiceChip(
              label: Text('Wasool kiya (received)'),
              selected: received,
              onSelected: (_) => set(() => received = true),
            ),
            SizedBox(width: 8),
            ChoiceChip(
              label: Text('Ada kiya (paid)'),
              selected: !received,
              onSelected: (_) => set(() => received = false),
            ),
          ],
        ),
        SizedBox(height: 14),
        tf(amt, 'Amount (Rs)', num: true),
      ],
    ),
    'Save',
    () {
      final v = toPaisa(amt.text);
      if (v <= 0) {
        toast(context, 'Valid amount likhein.');
        return false;
      }
      store.partyPayment(p, v, received);
      toast(context, 'Payment save ho gayi.', ok: true);
      return true;
    },
  );
}

class _KhataPageState extends State<KhataPage> {
  final search = TextEditingController();
  String filter = 'All';

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void addPartyDialog() {
    final n = TextEditingController(), ph = TextEditingController();
    final op = TextEditingController();
    var cust = true, supp = false, dir = 'Lena (unhon ne dene hain)';
    formDialog(
      context,
      t('New Party', 'Nayi Party'),
      (set) => Column(
        children: [
          tf(n, 'Naam *'),
          tf(ph, 'Phone', phone: true),
          SwitchListTile(
            dense: true,
            title: Text('Customer'),
            value: cust,
            onChanged: (v) => set(() => cust = v),
          ),
          SwitchListTile(
            dense: true,
            title: Text('Supplier'),
            value: supp,
            onChanged: (v) => set(() => supp = v),
          ),
          dd('Opening balance type', dir, [
            'Lena (unhon ne dene hain)',
            'Dena (humne dene hain)',
          ], (v) => set(() => dir = v)),
          tf(op, 'Opening balance (Rs)', num: true),
        ],
      ),
      'Save',
      () {
        if (n.text.trim().isEmpty) {
          toast(context, 'Naam zaroori hai.');
          return false;
        }
        if (!cust && !supp) {
          toast(context, 'Customer ya Supplier select karein.');
          return false;
        }
        var o = toPaisa(op.text);
        if (dir.startsWith('Dena')) o = -o;
        store.addParty(n.text.trim(), ph.text.trim(), cust, supp, o);
        return true;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final q = search.text.trim().toLowerCase();
        final list = store.parties.where((p) {
          final m =
              q.isEmpty ||
              p.name.toLowerCase().contains(q) ||
              p.phone.contains(q);
          final f = switch (filter) {
            'Customers' => p.customer,
            'Suppliers' => p.supplier,
            'Lena' => p.balance > 0,
            'Dena' => p.balance < 0,
            _ => true,
          };
          return m && f;
        }).toList();

        return SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header(
                'Khata & Udhaar',
                t(
                  'Running ledger of every customer and supplier.',
                  'Har customer aur supplier ka khata.',
                ),
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  statCard(
                    'Lena (receive)',
                    money(store.lena),
                    Icons.south_west,
                    color: Colors.greenAccent,
                  ),
                  statCard(
                    'Dena (pay)',
                    money(store.dena),
                    Icons.north_east,
                    color: Colors.orangeAccent,
                  ),
                  statCard(
                    'Parties',
                    '${store.parties.length}',
                    Icons.people_outline,
                  ),
                ],
              ),
              SizedBox(height: 16),
              tf(
                search,
                'Naam ya phone search karein',
                icon: Icons.search,
                onChanged: (_) => setState(() {}),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in [
                    'All',
                    'Customers',
                    'Suppliers',
                    'Lena',
                    'Dena',
                  ])
                    ChoiceChip(
                      label: Text(f),
                      selected: filter == f,
                      onSelected: (_) => setState(() => filter = f),
                    ),
                ],
              ),
              SizedBox(height: 12),
              if (list.isEmpty)
                box(
                  child: Center(
                    child: Text(
                      t('No parties yet.', 'Abhi koi party nahi.'),
                      style: TextStyle(color: muted),
                    ),
                  ),
                )
              else
                for (final p in list)
                  Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: box(
                      pad: EdgeInsets.zero,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: brand,
                          child: Text(
                            p.name.isEmpty ? '?' : p.name[0].toUpperCase(),
                          ),
                        ),
                        title: Text(p.name),
                        subtitle: Text(
                          '${p.phone.isEmpty ? '-' : p.phone} • ${[if (p.customer) 'Customer', if (p.supplier) 'Supplier'].join(' & ')}',
                          style: TextStyle(color: muted),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              money(p.balance.abs()),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: p.balance > 0
                                    ? Colors.greenAccent
                                    : p.balance < 0
                                    ? Colors.orangeAccent
                                    : muted,
                              ),
                            ),
                            Text(
                              p.balance > 0
                                  ? 'Lena'
                                  : p.balance < 0
                                  ? 'Dena'
                                  : 'Clear',
                              style: TextStyle(color: muted, fontSize: 11),
                            ),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PartyLedgerPage(party: p),
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class PartyLedgerPage extends StatelessWidget {
  final Party party;
  const PartyLedgerPage({super.key, required this.party});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        var run = 0;
        final rows = <(LedgerRow, int)>[];
        for (final r in party.rows) {
          run += r.amount;
          rows.add((r, run));
        }
        final reminder = party.balance > 0
            ? 'Assalam o Alaikum ${party.name}, aap ka ${money(party.balance)} baqi hai. Meharbani farma kar ada kar dein. Shukriya.'
            : '';
        return Scaffold(
          appBar: AppBar(title: Text(party.name), backgroundColor: panel),
          body: SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                box(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              party.phone.isEmpty ? 'No phone' : party.phone,
                              style: TextStyle(color: muted),
                            ),
                            SizedBox(height: 6),
                            Text(
                              party.balance > 0
                                  ? 'Lena: ${money(party.balance)}'
                                  : party.balance < 0
                                  ? 'Dena: ${money(-party.balance)}'
                                  : 'Hisaab saaf hai',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: () => paymentDialog(context, party),
                            icon: Icon(Icons.payments_outlined),
                            label: Text('Payment'),
                          ),
                          if (party.balance > 0)
                            OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: reminder),
                                );
                                toast(
                                  context,
                                  'Reminder copy ho gaya - WhatsApp mein paste karein.',
                                  ok: true,
                                );
                              },
                              icon: Icon(Icons.chat_outlined),
                              label: Text('Reminder'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 16),
                Text(
                  'Khata Entries',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                if (rows.isEmpty)
                  box(
                    child: Center(
                      child: Text(
                        'Abhi koi entry nahi.',
                        style: TextStyle(color: muted),
                      ),
                    ),
                  )
                else
                  for (final e in rows.reversed)
                    Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: box(
                        pad: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(e.$1.note),
                                  Text(
                                    fmtDate(e.$1.date),
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${e.$1.amount >= 0 ? '+' : '-'}${money(e.$1.amount.abs())}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: e.$1.amount >= 0
                                        ? Colors.orangeAccent
                                        : Colors.greenAccent,
                                  ),
                                ),
                                Text(
                                  'Bal: ${money(e.$2)}',
                                  style: TextStyle(color: muted, fontSize: 11),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}
// ---------- MOBILE INVENTORY ----------
class MobileInventoryPage extends StatefulWidget {
  const MobileInventoryPage({super.key});

  @override
  State<MobileInventoryPage> createState() =>
      _MobileInventoryPageState();
}

class _MobileInventoryPageState extends State<MobileInventoryPage> {
  final TextEditingController search = TextEditingController();
  String filter = 'All';

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void editMobileDialog(Product p) {
    final nameC = TextEditingController(text: p.name);
    final modelC = TextEditingController(text: p.model);
    final ramC = TextEditingController(text: p.ram);
    final storageC = TextEditingController(text: p.storage);
    final colorC = TextEditingController(text: p.color);
    final warrantyC = TextEditingController(text: p.warranty);
    final imei1C = TextEditingController(text: p.imei);
    final imei2C = TextEditingController(text: p.imei2);
    final barcodeC = TextEditingController(text: p.barcodes.join(', '));
    final costC = TextEditingController(
      text: (p.cost / 100).toStringAsFixed(2),
    );
    final priceC = TextEditingController(
      text: (p.price / 100).toStringAsFixed(2),
    );
    final shopC = TextEditingController(text: qtyStr(p.shopQty));
    final godamC = TextEditingController(text: qtyStr(p.godamQty));
    final lowC = TextEditingController(text: qtyStr(p.lowAt));

    var condition = p.condition;

    formDialog(
      context,
      'Edit Phone - ${p.name}',
      (set) => Column(
        children: [
          tf(nameC, 'Phone Name *'),
          tf(modelC, 'Model'),
          dd(
            'Condition',
            condition,
            ['New', 'Used'],
            (v) => set(() => condition = v),
          ),
          tf(ramC, 'RAM'),
          tf(storageC, 'Storage'),
          tf(colorC, 'Color'),
          tf(warrantyC, 'Warranty'),
          tf(imei1C, 'IMEI 1 (15 digits)'),
          tf(imei2C, 'IMEI 2 (15 digits)'),
          tf(barcodeC, 'Barcodes (comma separated)'),
          tf(costC, 'Cost Price (Rs)', num: true),
          tf(priceC, 'Selling Price (Rs)', num: true),
          tf(shopC, 'Shop Quantity', num: true),
          tf(godamC, 'Godam Quantity', num: true),
          tf(lowC, 'Low Stock Alert', num: true),
          const SizedBox(height: 8),
          Text(
            'Category: Mobile Phone | Unit: pcs (fixed)',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          Text(
            'Stock valuation changes will create an accounting adjustment.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
      'Update Phone',
      () {
        final newName = nameC.text.trim();
        final newImei1 = imei1C.text.trim();
        final newImei2 = imei2C.text.trim();

        final newBarcodes = barcodeC.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();

        final sq = toQty(shopC.text);
        final gq = toQty(godamC.text);
        final lowQty = toQty(lowC.text);
        final newCost = toPaisa(costC.text);
        final newPrice = toPaisa(priceC.text);

        if (newName.isEmpty ||
            sq < 0 || gq < 0 || lowQty < 0 ||
            newCost < 0 || newPrice < 0) {
          toast(context, 'Phone details aur quantities check karein.');
          return false;
        }

        final pattern = RegExp(r'^\d{15}$');

        if (newImei1.isNotEmpty && !pattern.hasMatch(newImei1)) {
          toast(context, 'IMEI 1 exactly 15 digits ka hona chahiye.');
          return false;
        }

        if (newImei2.isNotEmpty && !pattern.hasMatch(newImei2)) {
          toast(context, 'IMEI 2 exactly 15 digits ka hona chahiye.');
          return false;
        }

        if (newImei1.isNotEmpty &&
            newImei2.isNotEmpty &&
            newImei1 == newImei2) {
          toast(context, 'Dono IMEI same nahi ho sakte.');
          return false;
        }

        if ((newImei1.isNotEmpty || newImei2.isNotEmpty) &&
            (sq + gq > 1 ||
                sq != sq.roundToDouble() ||
                gq != gq.roundToDouble())) {
          toast(context, 'IMEI wale phone ki quantity maximum 1 honi chahiye.');
          return false;
        }

        final allCodes = [
          ...newBarcodes,
          if (newImei1.isNotEmpty) newImei1,
          if (newImei2.isNotEmpty) newImei2,
        ];

        if (allCodes.toSet().length != allCodes.length) {
          toast(context, 'Duplicate barcode ya IMEI enter kiya gaya hai.');
          return false;
        }

        for (final other in store.products) {
          if (other.id == p.id) continue;

          for (final code in allCodes) {
            if (other.imei == code ||
                other.imei2 == code ||
                other.barcodes.contains(code)) {
              toast(context, 'Ye IMEI/barcode kisi aur item mein mojood hai: $code');
              return false;
            }
          }
        }

        final oldValue =
            (p.cost * (p.shopQty + p.godamQty)).round();
        final newValue = (newCost * (sq + gq)).round();
        final difference = newValue - oldValue;

        store.update(() {
          p.name = newName;
          p.model = modelC.text.trim();
          p.condition = condition;
          p.ram = ramC.text.trim();
          p.storage = storageC.text.trim();
          p.color = colorC.text.trim();
          p.warranty = warrantyC.text.trim();
          p.imei = newImei1;
          p.imei2 = newImei2;
          p.barcodes = newBarcodes;
          p.cost = newCost;
          p.price = newPrice;
          p.shopQty = sq;
          p.godamQty = gq;
          p.lowAt = lowQty;

          if (difference > 0) {
            store.post(
              'Inventory value increase: ${p.name}',
              [
                JLine('Inventory', dr: difference),
                JLine('Capital', cr: difference),
              ],
            );
          } else if (difference < 0) {
            store.post(
              'Inventory value decrease: ${p.name}',
              [
                JLine('COGS', dr: -difference),
                JLine('Inventory', cr: -difference),
              ],
            );
          }
        });

        toast(context, 'Phone details successfully updated.', ok: true);
        return true;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, child) {
        final mobiles = store.products.where((p) {
          return p.category.toLowerCase() == 'mobile phone' &&
              (p.shopQty > 0 || p.godamQty > 0);
        }).toList();

        final q = search.text.trim().toLowerCase();

        final filtered = mobiles.where((p) {
          final matchesSearch =
              q.isEmpty ||
              p.name.toLowerCase().contains(q) ||
              p.model.toLowerCase().contains(q) ||
              p.imei.toLowerCase().contains(q) ||
              p.imei2.toLowerCase().contains(q) ||
              p.barcodes.any(
                (b) => b.toLowerCase().contains(q),
              );

          final matchesCondition =
              filter == 'All' || p.condition == filter;

          return matchesSearch && matchesCondition;
        }).toList();

        final newCount = mobiles
            .where((p) => p.condition == 'New')
            .fold<double>(0, (acc, p) => acc + p.shopQty + p.godamQty)
            .round();

        final usedCount = mobiles
            .where((p) => p.condition == 'Used')
            .fold<double>(0, (acc, p) => acc + p.shopQty + p.godamQty)
            .round();

        final totalStock = mobiles.fold<double>(
          0,
          (acc, p) => acc + p.shopQty + p.godamQty,
        );

        final stockCost = mobiles.fold<int>(
          0,
          (acc, p) =>
              acc + (p.cost * (p.shopQty + p.godamQty)).round(),
        );

        final expectedProfit = mobiles.fold<int>(
          0,
          (acc, p) =>
              acc +
              ((p.price - p.cost) *
                      (p.shopQty + p.godamQty))
                  .round(),
        );

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mobile Inventory',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 5),
              const Text(
                'New and used phones, IMEI tracking and stock reports',
              ),
              const SizedBox(height: 20),

              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _mobileStat(
                    'Total Phones',
                    totalStock.toStringAsFixed(0),
                    Icons.phone_android,
                  ),
                  _mobileStat(
                    'New Phones',
                    '$newCount',
                    Icons.new_releases_outlined,
                  ),
                  _mobileStat(
                    'Used Phones',
                    '$usedCount',
                    Icons.phone_in_talk_outlined,
                  ),
                  _mobileStat(
                    'Stock Cost',
                    money(stockCost),
                    Icons.inventory_2_outlined,
                  ),
                  _mobileStat(
                    'Expected Profit',
                    money(expectedProfit),
                    Icons.trending_up,
                  ),
                ],
              ),

              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search IMEI 1, IMEI 2, barcode or model',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: filter,
                      decoration: const InputDecoration(
                        labelText: 'Condition',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'All',
                          child: Text('All Phones'),
                        ),
                        DropdownMenuItem(
                          value: 'New',
                          child: Text('New'),
                        ),
                        DropdownMenuItem(
                          value: 'Used',
                          child: Text('Used'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => filter = v);
                        }
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              Text(
                'Phone Records (${filtered.length})',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 10),

              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text('No mobile phones found'),
                      )
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final p = filtered[index];
                          final qty = p.shopQty + p.godamQty;
                          final profit = p.price - p.cost;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              isThreeLine: true,
                              leading: CircleAvatar(
                                child: Icon(Icons.phone_android),
                              ),
                              title: Text(
                                '${p.name} ${p.model}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                'Condition: ${p.condition} | '
                                '${p.ram} RAM | ${p.storage}\n'
                                'IMEI 1: ${p.imei.isEmpty ? "-" : p.imei}\n'
                                'IMEI 2: ${p.imei2.isEmpty ? "-" : p.imei2}\n'
                                'Color: ${p.color.isEmpty ? "-" : p.color} | '
                                'Warranty: ${p.warranty.isEmpty ? "-" : p.warranty}\n'
                                'Shop: ${p.shopQty} | Godam: ${p.godamQty} | '
                                'Total: $qty\n'
                                'Cost: Rs ${(p.cost / 100).toStringAsFixed(0)} | '
                                'Sale: Rs ${(p.price / 100).toStringAsFixed(0)} | '
                                'Expected Margin: Rs ${(profit / 100).toStringAsFixed(0)}',
                              ),
                              onTap: () => editMobileDialog(p),
                              trailing: IconButton(
                                tooltip: 'Edit Phone',
                                onPressed: () => editMobileDialog(p),
                                icon: Icon(Icons.edit_outlined),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _mobileStat(
    String title,
    String value,
    IconData icon,
  ) {
    return SizedBox(
      width: 175,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 22),
              const SizedBox(height: 8),
              Text(title),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
// ---------- GODAM / INVENTORY ----------
class GodamPage extends StatefulWidget {
  const GodamPage({super.key});
  @override
  State<GodamPage> createState() => _GodamPageState();
}

class _GodamPageState extends State<GodamPage> {
  final search = TextEditingController();
  String filter = 'All';

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  List<Party> get suppliers => store.parties.where((p) => p.supplier).toList();
void addProductDialog() {
  final name = TextEditingController();
  final bc = TextEditingController();
  final model = TextEditingController();
  final ram = TextEditingController();
  final storage = TextEditingController();
  final color = TextEditingController();
  final warranty = TextEditingController();

  final imei1List = TextEditingController();
  final imei2List = TextEditingController();

  final cost = TextEditingController();
  final price = TextEditingController();
  final shopQ = TextEditingController();
  final godamQ = TextEditingController();
  final low = TextEditingController();

  var category = 'Mobile Phone';
  var condition = 'New';
  var unit = 'pcs';
  var funding = 'Opening';
  Party? supplier;

  formDialog(
    context,
    t('Add Item', 'Naya Item'),
    (set) => Column(
      children: [
        dd('Category', category, [
          'Mobile Phone',
          'Accessory',
          'Spare Part',
          'General',
        ], (v) => set(() => category = v)),

        tf(name, 'Item Name *'),
        tf(model, 'Model'),
        if (category == 'Mobile Phone') ...[
  dd('Condition', condition, [
    'New',
    'Used',
  ], (v) => set(() => condition = v)),

  tf(ram, 'RAM (e.g. 4GB, 8GB)'),
  tf(storage, 'Storage (e.g. 128GB, 256GB)'),
  tf(color, 'Color'),
  tf(warranty, 'Warranty (e.g. 7 Days, 1 Month)'),
],

        dd('Unit', unit, [
          'pcs',
          'kg',
          'g',
          'L',
        ], (v) => set(() => unit = v)),

        if (category == 'Mobile Phone') ...[
          TextField(
            controller: imei1List,
            minLines: 3,
            maxLines: 6,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              labelText: 'IMEI 1',
              hintText: 'Har phone ka IMEI 1 alag line mein',
              border: OutlineInputBorder(),
            ),
          ),
          SizedBox(height: 12),
          TextField(
            controller: imei2List,
            minLines: 3,
            maxLines: 6,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              labelText: 'IMEI 2',
              hintText: 'Har phone ka IMEI 2 alag line mein',
              border: OutlineInputBorder(),
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Dono boxes mein IMEI same order mein likhein.',
            style: TextStyle(color: Colors.grey),
          ),
        ] else
          tf(bc, 'Barcode (khali = auto EAN-13)'),

        tf(cost, 'Cost Price (Rs)', num: true),
        tf(price, 'Selling Price (Rs)', num: true),

        Row(
          children: [
            Expanded(child: tf(shopQ, 'Shop Qty', num: true)),
            SizedBox(width: 8),
            Expanded(child: tf(godamQ, 'Godam Qty', num: true)),
          ],
        ),

        tf(low, 'Low-stock alert at', num: true),

        dd('Stock kaise aaya?', funding, [
          'Opening',
          'Cash',
          'Udhaar',
        ], (v) => set(() => funding = v)),

        if (funding == 'Udhaar')
          partyDd(
            'Supplier',
            supplier,
            suppliers,
            (v) => set(() => supplier = v),
          ),
      ],
    ),
    'Save',
    () {
      final sq = toQty(shopQ.text);
      final gq = toQty(godamQ.text);
      final lowQty = toQty(low.text);
      final c = toPaisa(cost.text);
      final pr = toPaisa(price.text);

      if (name.text.trim().isEmpty ||
          sq < 0 || gq < 0 ||
          lowQty < 0 || c < 0 || pr < 0) {
        toast(context, 'Item details check karein.');
        return false;
      }

      if (funding == 'Udhaar' && supplier == null) {
        toast(context, 'Supplier select karein.');
        return false;
      }

      if (category == 'Mobile Phone') {
        if (unit != 'pcs') {
          toast(context, 'Mobile Phone ka unit pcs hona chahiye.');
          return false;
        }

        if (sq != sq.roundToDouble() ||
            gq != gq.roundToDouble() ||
            sq + gq <= 0) {
          toast(context, 'Phone quantity poori number mein likhein.');
          return false;
        }

        final imei1s = imei1List.text
            .split(RegExp(r'[\r\n]+'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();

        final imei2s = imei2List.text
            .split(RegExp(r'[\r\n]+'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();

        final totalPhones = sq.toInt() + gq.toInt();

        if (imei1s.length != totalPhones ||
            imei2s.length != totalPhones) {
          toast(
            context,
            'Shop + Godam quantity aur dono IMEI lists ki lines barabar honi chahiye.',
          );
          return false;
        }

        final pattern = RegExp(r'^\d{15}$');
        final seen = <String>{};

        for (int i = 0; i < totalPhones; i++) {
          final a = imei1s[i];
          final b = imei2s[i];

          if (!pattern.hasMatch(a) || !pattern.hasMatch(b)) {
            toast(context, 'Har IMEI 15 digits ka hona chahiye.');
            return false;
          }

          if (a == b) {
            toast(context, 'Ek phone ke dono IMEI same nahi ho sakte.');
            return false;
          }

          for (final code in [a, b]) {
            if (!seen.add(code) || store.findByCode(code) != null) {
              toast(context, 'Duplicate IMEI mila: $code');
              return false;
            }
          }
        }

        for (int i = 0; i < totalPhones; i++) {
          final isShop = i < sq.toInt();

          final p = Product(
            id: store.nid('I'),
            name: name.text.trim(),
            model: model.text.trim(),
            category: category,
            unit: 'pcs',
           imei: imei1s[i],
imei2: imei2s[i],
condition: condition,
ram: ram.text.trim(),
storage: storage.text.trim(),
color: color.text.trim(),
warranty: warranty.text.trim(),
cost: c,
            price: pr,
            shopQty: isShop ? 1 : 0,
            godamQty: isShop ? 0 : 1,
            lowAt: lowQty,
          );

          final err = store.createProduct(
            p,
            funding: funding,
            supplier: supplier,
          );

          if (err != null) {
            toast(context, err);
            return false;
          }
        }

        toast(context, '$totalPhones phones add ho gaye.', ok: true);
        return true;
      }

      final p = Product(
        id: store.nid('I'),
        name: name.text.trim(),
        model: model.text.trim(),
        category: category,
        unit: unit,
        barcodes: bc.text.trim().isEmpty ? [] : [bc.text.trim()],
        cost: c,
        price: pr,
        shopQty: sq,
        godamQty: gq,
        lowAt: lowQty,
      );

      final err = store.createProduct(
        p,
        funding: funding,
        supplier: supplier,
      );

      if (err != null) {
        toast(context, err);
        return false;
      }

      toast(context, 'Item add ho gaya.', ok: true);
      return true;
    },
  );
}
 void editProductDialog(Product p) {
  final name = TextEditingController(text: p.name);
  final model = TextEditingController(text: p.model);
  final imei1 = TextEditingController(text: p.imei);
  final imei2 = TextEditingController(text: p.imei2);

  final ram = TextEditingController(text: p.ram);
  final storage = TextEditingController(text: p.storage);
  final color = TextEditingController(text: p.color);
  final warranty = TextEditingController(text: p.warranty);

  final barcode = TextEditingController(
    text: p.barcodes.join(', '),
  );

  final cost = TextEditingController(
    text: (p.cost / 100).toString(),
  );
  final price = TextEditingController(
    text: (p.price / 100).toString(),
  );

  final shop = TextEditingController(text: qtyStr(p.shopQty));
  final godam = TextEditingController(text: qtyStr(p.godamQty));
  final low = TextEditingController(text: qtyStr(p.lowAt));

  var condition = p.condition;

  formDialog(
    context,
    'Edit Item - ${p.name}',
    (set) => Column(
      children: [
        tf(name, 'Item Name *'),
        tf(model, 'Model'),

        if (p.category == 'Mobile Phone') ...[
          dd('Condition', condition, [
            'New',
            'Used',
          ], (v) => set(() => condition = v)),

          tf(ram, 'RAM (e.g. 4GB, 8GB)'),
          tf(storage, 'Storage (e.g. 128GB, 256GB)'),
          tf(color, 'Color'),
          tf(warranty, 'Warranty (e.g. 7 Days, 1 Month)'),

          tf(imei1, 'IMEI 1 (15 digits)'),
          tf(imei2, 'IMEI 2 (15 digits)'),
        ],

        tf(barcode, 'Barcodes (comma separated)'),
        tf(cost, 'Cost Price (Rs)', num: true),
        tf(price, 'Sale Price (Rs)', num: true),
        tf(shop, 'Shop Quantity', num: true),
        tf(godam, 'Godam Quantity', num: true),
        tf(low, 'Low Stock Alert', num: true),
      ],
    ),
    'Save Changes',
    () {
      final newName = name.text.trim();
      final newImei1 = imei1.text.trim();
      final newImei2 = imei2.text.trim();

      final newBarcodes = barcode.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final sq = toQty(shop.text);
      final gq = toQty(godam.text);
      final lowQty = toQty(low.text);
      final newCost = toPaisa(cost.text);
      final newPrice = toPaisa(price.text);

      if (newName.isEmpty ||
          sq < 0 || gq < 0 ||
          lowQty < 0 || newCost < 0 || newPrice < 0) {
        toast(context, 'Item details aur quantities check karein.');
        return false;
      }

      final pattern = RegExp(r'^\d{15}$');

      if (newImei1.isNotEmpty && !pattern.hasMatch(newImei1)) {
        toast(context, 'IMEI 1 15 digits ka hona chahiye.');
        return false;
      }

      if (newImei2.isNotEmpty && !pattern.hasMatch(newImei2)) {
        toast(context, 'IMEI 2 15 digits ka hona chahiye.');
        return false;
      }

      if (newImei1.isNotEmpty &&
          newImei2.isNotEmpty &&
          newImei1 == newImei2) {
        toast(context, 'Dono IMEI same nahi ho sakte.');
        return false;
      }

      if ((newImei1.isNotEmpty || newImei2.isNotEmpty) &&
          (sq + gq > 1 ||
              sq != sq.roundToDouble() ||
              gq != gq.roundToDouble())) {
        toast(context, 'IMEI wale phone ki quantity maximum 1 honi chahiye.');
        return false;
      }

      if (newBarcodes.toSet().length != newBarcodes.length) {
        toast(context, 'Duplicate barcode enter kiya gaya hai.');
        return false;
      }

      if (newBarcodes.contains(newImei1) ||
          newBarcodes.contains(newImei2)) {
        toast(context, 'IMEI aur barcode same nahi ho sakte.');
        return false;
      }

      for (final other in store.products) {
        if (other.id == p.id) continue;

        for (final code in [newImei1, newImei2]) {
          if (code.isNotEmpty &&
              (other.imei == code ||
                  other.imei2 == code ||
                  other.barcodes.contains(code))) {
            toast(context, 'Ye IMEI kisi aur item mein mojood hai.');
            return false;
          }
        }

        for (final b in newBarcodes) {
          if (other.barcodes.contains(b) ||
              other.imei == b ||
              other.imei2 == b) {
            toast(context, 'Barcode pehle se mojood hai: $b');
            return false;
          }
        }
      }

      p.name = newName;
      p.model = model.text.trim();
      p.imei = newImei1;
      p.imei2 = newImei2;

      if (p.category == 'Mobile Phone') {
        p.condition = condition;
        p.ram = ram.text.trim();
        p.storage = storage.text.trim();
        p.color = color.text.trim();
        p.warranty = warranty.text.trim();
      }

      p.barcodes = newBarcodes;
      p.cost = newCost;
      p.price = newPrice;
      p.shopQty = sq;
      p.godamQty = gq;
      p.lowAt = lowQty;

      store.refresh();
      toast(context, 'Item update ho gaya.', ok: true);
      return true;
    },
  );
}
void addPhonesToGroup(List<Product> group) {
  if (group.isEmpty) return;

  final base = group.first;

  final shop = TextEditingController(text: '0');
  final godam = TextEditingController(text: '0');
  final imei1List = TextEditingController();
  final imei2List = TextEditingController();

  formDialog(
    context,
    'Add Phones - ${base.name}',
    (set) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Existing phones: ${group.length}\n'
          'Model: ${base.model}\n'
          'New phones ke IMEI alag lines mein enter karein.',
          style: TextStyle(color: muted),
        ),
        SizedBox(height: 12),
        tf(shop, 'New Shop Quantity', num: true),
        tf(godam, 'New Godam Quantity', num: true),
        SizedBox(height: 10),
        TextField(
          controller: imei1List,
          keyboardType: TextInputType.multiline,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: 'IMEI 1 Ã¢â‚¬â€  one per line',
            border: OutlineInputBorder(),
          ),
        ),
        SizedBox(height: 10),
        TextField(
          controller: imei2List,
          keyboardType: TextInputType.multiline,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: 'IMEI 2 Ã¢â‚¬â€  one per line',
            border: OutlineInputBorder(),
          ),
        ),
        SizedBox(height: 8),
        Text(
          'Funding: Opening (fixed)',
          style: TextStyle(color: Colors.green),
        ),
      ],
    ),
    'Add Phones',
    () {
      final sq = toQty(shop.text);
      final gq = toQty(godam.text);

      if (sq < 0 ||
          gq < 0 ||
          sq != sq.roundToDouble() ||
          gq != gq.roundToDouble()) {
        toast(context, 'Quantity poori number mein enter karein.');
        return false;
      }

      final total = sq.toInt() + gq.toInt();

      if (total <= 0) {
        toast(context, 'Kam az kam 1 phone ki quantity enter karein.');
        return false;
      }

      final imei1s = imei1List.text
          .split(RegExp(r'[\r\n]+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final imei2s = imei2List.text
          .split(RegExp(r'[\r\n]+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      if (imei1s.length != total || imei2s.length != total) {
        toast(
          context,
          'Quantity aur dono IMEI lists ki lines barabar honi chahiye.',
        );
        return false;
      }

      final pattern = RegExp(r'^\d{15}$');
      final seen = <String>{};

      for (int i = 0; i < total; i++) {
        final pair = [imei1s[i], imei2s[i]];

        for (final code in pair) {
          if (!pattern.hasMatch(code)) {
            toast(context, 'Har IMEI 15 digits ka hona chahiye.');
            return false;
          }

          if (!seen.add(code)) {
            toast(context, 'New list mein duplicate IMEI hai: $code');
            return false;
          }

          if (store.findByCode(code) != null) {
            toast(context, 'Ye IMEI pehle se mojood hai: $code');
            return false;
          }
        }

        if (imei1s[i] == imei2s[i]) {
          toast(context, 'Ek phone ke dono IMEI same nahi ho sakte.');
          return false;
        }
      }

      for (int i = 0; i < total; i++) {
        final newPhone = Product(
          id: '${DateTime.now().microsecondsSinceEpoch}_$i',
          name: base.name,
          category: base.category,
          unit: base.unit,
          imei: imei1s[i],
          imei2: imei2s[i],
          model: base.model,
          condition: base.condition,
          ram: base.ram,
          storage: base.storage,
          color: base.color,
          warranty: base.warranty,
          cost: base.cost,
          price: base.price,
          shopQty: i < sq.toInt() ? 1 : 0,
          godamQty: i < sq.toInt() ? 0 : 1,
          lowAt: base.lowAt,
        );

        final error = store.createProduct(
          newPhone,
          funding: 'Opening',
        );

        if (error != null) {
          toast(context, 'Phone ${i + 1}: $error');
          return false;
        }
      }

      store.refresh();

      toast(
        context,
        '$total naye phones Opening stock mein add ho gaye.',
        ok: true,
      );

      return true;
    },
  );
}
void stockInDialog(Product p) {
    final s = TextEditingController(), g = TextEditingController();
    var funding = 'Cash';
    Party? supplier;
    formDialog(
      context,
      'Stock In - ${p.name}',
      (set) => Column(
        children: [
          if (p.imei.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'IMEI wala phone: naya phone alag item banayein.',
                style: TextStyle(color: Colors.orangeAccent),
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(child: tf(s, 'Shop Qty', num: true)),
                SizedBox(width: 8),
                Expanded(child: tf(g, 'Godam Qty', num: true)),
              ],
            ),
            dd('Payment', funding, [
              'Cash',
              'Udhaar',
              'Opening',
            ], (v) => set(() => funding = v)),
            if (funding == 'Udhaar')
              partyDd(
                'Supplier',
                supplier,
                suppliers,
                (v) => set(() => supplier = v),
              ),
          ],
        ],
      ),
      'Add Stock',
      () {
        if (p.imei.isNotEmpty) return true;
        final sq = toQty(s.text), gq = toQty(g.text);
        if (sq < 0 || gq < 0 || sq + gq <= 0) {
          toast(context, 'Valid quantity likhein.');
          return false;
        }
        if (funding == 'Udhaar' && supplier == null) {
          toast(context, 'Supplier select karein.');
          return false;
        }
        store.stockIn(p, sq, gq, funding, supplier);
        toast(context, 'Stock add ho gaya.', ok: true);
        return true;
      },
    );
}
  void transferDialog(Product p) {
    final q = TextEditingController();
    var toGodam = true;
    formDialog(
      context,
      'Transfer - ${p.name}',
      (set) => Column(
        children: [
          Text(
            'Shop: ${qtyStr(p.shopQty)} Ã¢â‚¬Â¢ Godam: ${qtyStr(p.godamQty)}',
            style: TextStyle(color: muted),
          ),
          SizedBox(height: 10),
          dd(
            'Direction',
            toGodam ? 'Shop Ã¢â€ â€™ Godam' : 'Godam Ã¢â€ â€™ Shop',
            ['Shop Ã¢â€ â€™ Godam', 'Godam Ã¢â€ â€™ Shop'],
            (v) => set(() => toGodam = v == 'Shop Ã¢â€ â€™ Godam'),
          ),
          tf(q, 'Quantity (${p.unit})', num: true),
        ],
      ),
      'Transfer',
      () {
        final err = store.transfer(p, toQty(q.text), toGodam);
        if (err != null) {
          toast(context, err);
          return false;
        }
        return true;
      },
    );
  }

  void barcodeDialog(Product p) {
    final b = TextEditingController();
    formDialog(
      context,
      'Barcodes - ${p.name}',
      (set) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final c in p.barcodes)
            Padding(
              padding: EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(Icons.qr_code_2, size: 18, color: muted),
                  SizedBox(width: 8),
                  Expanded(child: SelectableText(c)),
                ],
              ),
            ),
          SizedBox(height: 10),
          tf(b, 'Naya barcode (khali = auto EAN-13)'),
        ],
      ),
      'Add Barcode',
      () {
        final code = b.text.trim().isEmpty ? store.genEan() : b.text.trim();
        if (store.findByCode(code) != null) {
          toast(context, 'Ye barcode pehle se maujood hai.');
          return false;
        }
        p.barcodes.add(code);
        store.refresh();
        return true;
      },
    );
  }

  /// Pick any item (searchable) and open its edit dialog.
  void pickItemToEdit(List<List<Product>> groups) {
    if (groups.isEmpty) {
      toast(context, 'Pehle koi item add karein.');
      return;
    }
    final q = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (ctx, set) {
          final key = q.text.trim().toLowerCase();
          final shown = groups.where((g) {
            if (key.isEmpty) return true;
            return g.any(
              (p) =>
                  itemLabel(p).toLowerCase().contains(key) ||
                  p.category.toLowerCase().contains(key) ||
                  p.imei.contains(key) ||
                  p.imei2.contains(key) ||
                  p.barcodes.any((b) => b.contains(key)),
            );
          }).toList();
          return AlertDialog(
            title: Text('Select Item to Edit'),
            content: SizedBox(
              width: 440,
              height: 440,
              child: Column(
                children: [
                  tf(
                    q,
                    'Naam, model ya IMEI search karein',
                    icon: Icons.search,
                    onChanged: (_) => set(() {}),
                  ),
                  Expanded(
                    child: shown.isEmpty
                        ? Center(
                            child: Text(
                              'Koi item nahi mila.',
                              style: TextStyle(color: muted),
                            ),
                          )
                        : ListView.builder(
                            itemCount: shown.length,
                            itemBuilder: (context, index) {
                              final group = shown[index];
                              final p = group.first;
                              return ListTile(
                                title: Text(itemLabel(p)),
                                subtitle: Text(
                                  p.category.toLowerCase() == 'mobile phone'
                                      ? '${group.length} phones - Select to edit'
                                      : p.category,
                                ),
                                trailing: Icon(Icons.edit_outlined),
                                onTap: () {
                                  Navigator.pop(d);
                                  if (p.category.toLowerCase() == 'mobile phone') {
                                    editPhoneGroupDialog(group);
                                  } else {
                                    editProductDialog(p);
                                  }
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d),
                child: Text('Cancel'),
              ),
            ],
          );
        },
      ),
    );
  }

  void editPhoneGroupDialog(List<Product> group) {
    if (group.isEmpty) return;

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${group.first.name} - Phone Records'),
        content: SizedBox(
          width: 460,
          height: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < group.length; i++)
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Text('${i + 1}'),
                      ),
                      title: Text('Phone ${i + 1}'),
                      subtitle: Text(
                        'IMEI 1: ${group[i].imei.isEmpty ? "-" : group[i].imei}\n'
                        'IMEI 2: ${group[i].imei2.isEmpty ? "-" : group[i].imei2}\n'
                        'Shop: ${qtyStr(group[i].shopQty)} | '
                        'Godam: ${qtyStr(group[i].godamQty)}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Edit Phone ${i + 1}',
                        icon: Icon(Icons.edit_outlined),
                        onPressed: () {
                          final selectedPhone = group[i];
                          Navigator.pop(dialogContext);
                          editProductDialog(selectedPhone);
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text('Close'),
          ),
        ],
      ),
    );
  }
  void deleteDialog(Product p) {
    showDialog(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Item delete karein?'),
        content: Text('"${p.name}" stock list se hata diya jayega.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text('Cancel')),
          FilledButton(
            onPressed: () {
              store.products.remove(p);
              store.refresh();
              Navigator.pop(d);
            },
            child: Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final q = search.text.trim().toLowerCase();
       final groupsMap = <String, List<Product>>{};

// Same model ke phones ko ek group mein rakho.
for (final p in store.products) {
  if (p.shopQty <= 0 && p.godamQty <= 0) continue;
  final key = p.category.toLowerCase() == 'mobile phone'
      ? 'PHONE|${p.name.trim().toLowerCase()}|${p.model.trim().toLowerCase()}'
      : 'ITEM|${p.id}';

  groupsMap.putIfAbsent(key, () => <Product>[]).add(p);
}

double totalShop(List<Product> group) {
  return group.fold<double>(0, (acc, p) => acc + p.shopQty);
}

double totalGodam(List<Product> group) {
  return group.fold<double>(0, (acc, p) => acc + p.godamQty);
}

double lowThreshold(List<Product> group) {
  return group.fold<double>(
    0,
    (highest, p) => p.lowAt > highest ? p.lowAt : highest,
  );
}

final groupedList = groupsMap.values.where((group) {
  final matches = group.any((p) {
    return q.isEmpty ||
        p.name.toLowerCase().contains(q) ||
        p.model.toLowerCase().contains(q) ||
        p.category.toLowerCase().contains(q) ||
        p.imei.contains(q) ||
        p.imei2.contains(q) ||
        p.barcodes.any((b) => b.contains(q));
  });

  if (!matches) return false;

  final shop = totalShop(group);
  final godam = totalGodam(group);
  final isLow = shop <= lowThreshold(group);

  return switch (filter) {
    'Shop' => shop > 0,
    'Godam' => godam > 0,
    'Low stock' => isLow,
    _ => true,
  };
}).toList();
        final shopVal = store.products.fold<int>(
          0,
          (s, p) => s + (p.cost * p.shopQty).round(),
        );
        final godamVal = store.products.fold<int>(
          0,
          (s, p) => s + (p.cost * p.godamQty).round(),
        );

        return Padding(
          padding: EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header(
                'Inventory & Godam',
                t(
                  'Shop and warehouse stock, barcodes, low-stock alerts.',
                  'Shop aur godam ka stock, barcode, kam stock alert.',
                ),
                actions: [
  FilledButton.icon(
    onPressed: addProductDialog,
    icon: Icon(Icons.add),
    label: Text(t('Add Item', 'Item Add')),
  ),
  OutlinedButton.icon(
    onPressed: () => pickItemToEdit(groupsMap.values.toList()),
    icon: Icon(Icons.edit_outlined),
    label: Text(t('Edit Item', 'Item Edit')),
  ),
],
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  statCard(
                    'Items',
                    '${groupsMap.length}',
                    Icons.inventory_2,
                  ),
                  statCard(
                    'Units in Stock',
                    qtyStr(
                      store.products.fold<double>(
                        0,
                        (a, p) => a + p.shopQty + p.godamQty,
                      ),
                    ),
                    Icons.widgets_outlined,
                  ),
                  statCard('Shop Value', money(shopVal), Icons.storefront),
                  statCard(
                    'Godam Value',
                    money(godamVal),
                    Icons.warehouse_outlined,
                  ),
                  statCard(
                    t('Low Stock', 'Kam Stock'),
                    '${groupsMap.values.where(groupIsLow).length}',
                    Icons.warning_amber,
                    color: Colors.redAccent,
                  ),
                ],
              ),
              SizedBox(height: 14),
              tf(
                search,
                'Naam, barcode ya IMEI search karein',
                icon: Icons.search,
                onChanged: (_) => setState(() {}),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in ['All', 'Shop', 'Godam', 'Low stock'])
                    ChoiceChip(
                      label: Text(f),
                      selected: filter == f,
                      onSelected: (_) => setState(() => filter = f),
                    ),
                ],
              ),
              SizedBox(height: 12),
              Expanded(
                child: groupedList.isEmpty
                    ? Center(
                        child: Text(
                          t(
                            'No items yet. Tap Add Item.',
                            'Abhi koi item nahi. Item Add dabayein.',
                          ),
                          style: TextStyle(color: muted),
                        ),
                      )
                    : box(
                        pad: EdgeInsets.zero,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SingleChildScrollView(
                            child: DataTable(
                              columns: [
                                DataColumn(label: Text('Item Name')),
                                DataColumn(label: Text('Model')),
                                DataColumn(label: Text('Category')),
                                DataColumn(label: Text('Barcode / IMEI')),
                                DataColumn(label: Text('Shop')),
                                DataColumn(label: Text('Godam')),
                                DataColumn(label: Text('Total')),
                                DataColumn(label: Text('Cost')),
                                DataColumn(label: Text('Price')),
                                DataColumn(label: Text('Actions')),
                              ],
rows: [
  for (final group in groupedList)
    DataRow(
      cells: [
        DataCell(
          Text(group.first.name),
          onTap: () {
            if (group.first.category.toLowerCase() == 'mobile phone') {
              editPhoneGroupDialog(group);
            } else {
              editProductDialog(group.first);
            }
          },
        ),

        DataCell(
          Text(group.first.model.isEmpty ? '-' : group.first.model),
        ),

        DataCell(Text(group.first.category)),

        DataCell(
          Text(
            group.first.category.toLowerCase() == 'mobile phone'
                ? '${group.length} phones - View IMEI'
                : group.first.barcodes.isEmpty
                    ? '-'
                    : group.first.barcodes.first,
          ),
          onTap: group.first.category.toLowerCase() == 'mobile phone'
              ? () {
                  showDialog<void>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: Text('${group.first.name} - IMEI Details'),
                      content: SizedBox(
                        width: 420,
                        child: SingleChildScrollView(
                          child: Column(
                            children: [
                              for (int i = 0; i < group.length; i++)
                                ListTile(
                                  leading: CircleAvatar(
                                    child: Text('${i + 1}'),
                                  ),
                                  title: Text(
                                    'IMEI 1: ${group[i].imei.isEmpty ? '-' : group[i].imei}',
                                  ),
                                  subtitle: Text(
                                    'IMEI 2: ${group[i].imei2.isEmpty ? '-' : group[i].imei2}\n'
                                    'Shop: ${qtyStr(group[i].shopQty)} | '
                                    'Godam: ${qtyStr(group[i].godamQty)}',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(d),
                          child: Text('Close'),
                        ),
                      ],
                    ),
                  );
                }
              : null,
        ),

        DataCell(
          Text(
            '${qtyStr(totalShop(group))} ${group.first.unit}',
            style: TextStyle(
              color: totalShop(group) <= lowThreshold(group)
                  ? Colors.redAccent
                  : null,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),

        DataCell(
          Text('${qtyStr(totalGodam(group))} ${group.first.unit}'),
        ),

        DataCell(
          Text(
            '${qtyStr(totalShop(group) + totalGodam(group))} ${group.first.unit}',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),

        DataCell(
          Text(
            group.map((p) => p.cost).toSet().length == 1
                ? money(group.first.cost)
                : 'Mixed',
          ),
        ),

        DataCell(
          Text(
            group.map((p) => p.price).toSet().length == 1
                ? money(group.first.price)
                : 'Mixed',
          ),
        ),

        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Edit Item',
                onPressed: () {
                  if (group.first.category.toLowerCase() == 'mobile phone') {
                    editPhoneGroupDialog(group);
                  } else {
                    editProductDialog(group.first);
                  }
                },
                icon: Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Add Phones with IMEI',
                onPressed: () => addPhonesToGroup(group),
                icon: Icon(Icons.add_box_outlined),
                ),

              if (group.first.category.toLowerCase() != 'mobile phone') ...[
                IconButton(
                  tooltip: 'Stock In',
                  onPressed: () => stockInDialog(group.first),
                  icon: Icon(Icons.add_box_outlined),
                ),
                IconButton(
                  tooltip: 'Shop / Godam Transfer',
                  onPressed: () => transferDialog(group.first),
                  icon: Icon(Icons.swap_horiz),
                ),
                IconButton(
                  tooltip: 'Barcodes',
                  onPressed: () => barcodeDialog(group.first),
                  icon: Icon(Icons.qr_code_2),
                ),
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () => deleteDialog(group.first),
                  icon: Icon(
                    Icons.delete_outline,
                    color: Colors.redAccent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
 ],
          ),
                      ),
            ),
          ),
        ),
      ],
    ),
  );
      },
    );
  }
}

// ---------- REPAIRS ----------
class RepairPage extends StatefulWidget {
  const RepairPage({super.key});
  @override
  State<RepairPage> createState() => _RepairPageState();
}

class _RepairPageState extends State<RepairPage> {
  final search = TextEditingController();
  String filter = 'All';
  static const statuses = [
    'Received',
    'Diagnosing',
    'In Progress',
    'Ready',
    'Delivered',
  ];

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void askPartQty(Product p, void Function(Product p, double qty) onPicked) {
    final q = TextEditingController(text: '1');
    formDialog(
      context,
      itemLabel(p),
      (set) => Column(
        children: [
          Text(
            'Shop stock: ${qtyStr(p.shopQty)} ${p.unit}',
            style: TextStyle(color: muted),
          ),
          SizedBox(height: 12),
          tf(q, 'Quantity (${p.unit})', num: true),
        ],
      ),
      'Add Part',
      () {
        final v = toQty(q.text);
        if (v <= 0) {
          toast(context, 'Valid quantity likhein.');
          return false;
        }
        if (!store.allowNegative && p.shopQty < v - 1e-9) {
          toast(context, 'Stock kam hai: ${itemLabel(p)}');
          return false;
        }
        onPicked(p, v);
        return true;
      },
    );
  }

  /// Search the stock and pick a spare part (spare parts are listed first).
  void pickRepairPart(void Function(Product p, double qty) onPicked) {
    final q = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (ctx, set) {
          final key = q.text.trim().toLowerCase();
          final shown = store.products.where((p) {
            if (p.shopQty <= 0 && !store.allowNegative) return false;
            if (key.isEmpty) return true;
            return itemLabel(p).toLowerCase().contains(key) ||
                p.category.toLowerCase().contains(key) ||
                p.imei.contains(key) ||
                p.imei2.contains(key) ||
                p.barcodes.any((b) => b.contains(key));
          }).toList()
            ..sort((a, b) {
              final sa = a.category == 'Spare Part' ? 0 : 1;
              final sb = b.category == 'Spare Part' ? 0 : 1;
              if (sa != sb) return sa.compareTo(sb);
              return itemLabel(a).toLowerCase().compareTo(
                itemLabel(b).toLowerCase(),
              );
            });
          return AlertDialog(
            title: Text('Part chunein (stock se)'),
            content: SizedBox(
              width: 440,
              height: 440,
              child: Column(
                children: [
                  tf(
                    q,
                    'Naam, model ya IMEI search karein',
                    icon: Icons.search,
                    onChanged: (_) => set(() {}),
                  ),
                  Expanded(
                    child: shown.isEmpty
                        ? Center(
                            child: Text(
                              'Stock mein koi item nahi mila.',
                              style: TextStyle(color: muted),
                            ),
                          )
                        : ListView.builder(
                            itemCount: shown.length,
                            itemBuilder: (context, index) {
                              final p = shown[index];
                              return ListTile(
                                title: Text(itemLabel(p)),
                                subtitle: Text(
                                  '${p.category} Ã¢â‚¬Â¢ Stock: ${qtyStr(p.shopQty)} ${p.unit}',
                                ),
                                trailing: Icon(Icons.add_circle_outline),
                                onTap: () {
                                  Navigator.pop(d);
                                  askPartQty(p, onPicked);
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d),
                child: Text('Cancel'),
              ),
            ],
          );
        },
      ),
    );
  }

  void addDialog() {
    final cs = TextEditingController(), ph = TextEditingController();
    final br = TextEditingController(), mo = TextEditingController();
    final im = TextEditingController(), iss = TextEditingController();
    final ch = TextEditingController(), pa = TextEditingController();
    final ad = TextEditingController();
    final usedParts = <RepairPart>[];
    formDialog(
      context,
      t('New Repair Job', 'Nayi Repair'),
      (set) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tf(cs, 'Customer Name *'),
          tf(ph, 'Customer Phone *', phone: true),
          tf(br, 'Mobile Brand *'),
          tf(mo, 'Mobile Model *'),
          tf(im, 'IMEI (optional)'),
          tf(iss, 'Problem / Fault *'),
          tf(ch, 'Repair Charges (Rs) - receipt par yehi dikhegi', num: true),
          tf(
            pa,
            'Other Parts Cost (Rs) - internal, receipt par nahi',
            num: true,
          ),
          Text(
            'Used Parts (stock se khud kat jayenge)',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 6),
          for (final u in usedParts)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(u.name),
              subtitle: Text(
                'Qty: ${qtyStr(u.qty)}  Ã¢â‚¬Â¢  Cost: ${money(u.cost)}',
                style: TextStyle(color: muted),
              ),
              trailing: IconButton(
                onPressed: () => set(() => usedParts.remove(u)),
                icon: Icon(Icons.close, size: 18, color: Colors.redAccent),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => pickRepairPart((part, qty) {
                set(() {
                  usedParts.add(
                    RepairPart(
                      store.nid('RP'),
                      part.id,
                      itemLabel(part),
                      qty,
                      part.cost,
                      DateTime.now(),
                    ),
                  );
                });
              }),
              icon: Icon(Icons.add),
              label: Text('Add Part from Stock'),
            ),
          ),
          SizedBox(height: 12),
          tf(ad, 'Advance Received (Rs)', num: true),
        ],
      ),
      'Save Repair',
      () {
        if ([cs, ph, br, mo, iss].any((c) => c.text.trim().isEmpty)) {
          toast(context, 'Zaroori fields (*) poori karein.');
          return false;
        }
        final c = toPaisa(ch.text), p = toPaisa(pa.text), a = toPaisa(ad.text);
        if (c < 0 || p < 0 || a < 0) {
          toast(context, 'Amount negative nahi ho sakti.');
          return false;
        }
        if (a > c) {
          toast(context, 'Advance repair charges se zyada nahi ho sakta.');
          return false;
        }
        final stockErr = store.validateRepairParts(usedParts);
        if (stockErr != null) {
          toast(context, stockErr);
          return false;
        }
        final job = RepairJob(
          store.nextRepairId(),
          cs.text.trim(),
          ph.text.trim(),
          br.text.trim(),
          mo.text.trim(),
          im.text.trim(),
          iss.text.trim(),
          c,
          p,
          a,
          DateTime.now(),
        );
        job.partsUsed.addAll(usedParts);
        final err = store.createRepair(job);
        if (err != null) {
          toast(context, err);
          return false;
        }
        toast(context, 'Repair job add ho gayi.', ok: true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) showRepairReceipt(context, job);
        });
        return true;
      },
    );
  }

  void details(RepairJob j) {
    showDialog(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Repair ${j.id}'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              detailRow('Customer', j.customer),
              detailRow('Phone', j.phone),
              detailRow('Mobile', '${j.brand} ${j.model}'),
              detailRow('IMEI', j.imei.isEmpty ? 'Not provided' : j.imei),
              detailRow('Problem', j.issue),
              detailRow('Charges', money(j.charges)),
              if (j.partsInternal)
                detailRow('Parts cost (internal)', money(j.partsCost))
              else
                detailRow('Parts', money(j.parts)),
              detailRow('Total', money(j.total)),
              detailRow('Received', money(j.paid)),
              detailRow('Remaining', money(j.remaining)),
              detailRow('Status', j.status),
              if (j.partsUsed.isNotEmpty) ...[
                Divider(),
                Text(
                  'Used Parts (stock se deduct)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                for (final u in j.partsUsed)
                  detailRow(
                    u.name,
                    'x${qtyStr(u.qty)}  (cost ${money(u.cost)})',
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(d);
              showRepairReceipt(context, j);
            },
            child: Text('Receipt'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(d);
              pickRepairPart((part, qty) {
                final err = store.addRepairPart(
                  j,
                  part,
                  qty,
                  partId: store.nid('RP'),
                );
                toast(
                  context,
                  err ?? 'Part stock se kat gaya.',
                  ok: err == null,
                );
                details(j);
              });
            },
            child: Text('Add Part'),
          ),
          if (j.remaining > 0)
            TextButton(
              onPressed: () {
                store.receiveRepair(j, j.remaining);
                Navigator.pop(d);
                toast(context, 'Baqi raqam wasool ho gayi.', ok: true);
              },
              child: Text('Baqi wasool karein'),
            ),
          TextButton(onPressed: () => Navigator.pop(d), child: Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final q = search.text.trim().toLowerCase();
        final list = store.repairs.where((j) {
          final m =
              q.isEmpty ||
              j.customer.toLowerCase().contains(q) ||
              j.phone.contains(q) ||
              j.model.toLowerCase().contains(q) ||
              j.id.toLowerCase().contains(q) ||
              j.imei.contains(q);
          return m && (filter == 'All' || j.status == filter);
        }).toList();
        final out = store.repairs.fold<int>(0, (s, j) => s + j.remaining);

        return SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header(
                'Repair Management',
                t(
                  'Repair jobs, payments and delivery status.',
                  'Repair jobs, payment aur delivery status.',
                ),
                actions: [
                  FilledButton.icon(
                    onPressed: addDialog,
                    icon: Icon(Icons.add),
                    label: Text(t('New Repair', 'Nayi Repair')),
                  ),
                ],
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  statCard(
                    'Total Jobs',
                    '${store.repairs.length}',
                    Icons.build_outlined,
                  ),
                  statCard(
                    'In Progress',
                    '${store.repairs.where((j) => j.status == 'In Progress' || j.status == 'Diagnosing').length}',
                    Icons.handyman_outlined,
                    color: Colors.orange,
                  ),
                  statCard(
                    'Ready',
                    '${store.repairs.where((j) => j.status == 'Ready').length}',
                    Icons.check_circle_outline,
                    color: Colors.greenAccent,
                  ),
                  statCard(
                    'Outstanding',
                    money(out),
                    Icons.payments_outlined,
                    color: Colors.orangeAccent,
                  ),
                ],
              ),
              SizedBox(height: 14),
              tf(
                search,
                'Customer, phone, IMEI ya job ID',
                icon: Icons.search,
                onChanged: (_) => setState(() {}),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in ['All', ...statuses])
                    ChoiceChip(
                      label: Text(f),
                      selected: filter == f,
                      onSelected: (_) => setState(() => filter = f),
                    ),
                ],
              ),
              SizedBox(height: 12),
              if (list.isEmpty)
                box(
                  child: Center(
                    child: Text(
                      t('No repair jobs yet.', 'Abhi koi repair job nahi.'),
                      style: TextStyle(color: muted),
                    ),
                  ),
                )
              else
                for (final j in list)
                  Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: box(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(j.id, style: TextStyle(color: brandLight)),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${j.customer} | ${j.brand} ${j.model}',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Receipt',
                                onPressed: () => showRepairReceipt(context, j),
                                icon: Icon(Icons.receipt_long_outlined),
                              ),
                              IconButton(
                                tooltip: 'Details',
                                onPressed: () => details(j),
                                icon: Icon(Icons.visibility_outlined),
                              ),
                            ],
                          ),
                          Text(j.issue, style: TextStyle(color: muted)),
                          SizedBox(height: 8),
                          Wrap(
                            spacing: 16,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('Total: ${money(j.total)}'),
                              Text(
                                'Baqi: ${money(j.remaining)}',
                                style: TextStyle(
                                  color: j.remaining > 0
                                      ? Colors.orangeAccent
                                      : Colors.greenAccent,
                                ),
                              ),
                              DropdownButton<String>(
                                value: j.status,
                                dropdownColor: panel,
                                underline: SizedBox.shrink(),
                                items: [
                                  for (final s in statuses)
                                    DropdownMenuItem(value: s, child: Text(s)),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    j.status = v;
                                    store.refresh();
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

// ---------- ROZNAMCHA / TRIAL BALANCE ----------
class RoznamchaPage extends StatelessWidget {
  const RoznamchaPage({super.key});

  void expenseDialog(BuildContext context) {
    final m = TextEditingController(), a = TextEditingController();
    formDialog(
      context,
      t('Add Expense', 'Kharcha Add'),
      (set) => Column(
        children: [
          tf(m, 'Kis cheez ka kharcha? (rent, bijli...)'),
          tf(a, 'Amount (Rs)', num: true),
        ],
      ),
      'Save',
      () {
        final v = toPaisa(a.text);
        if (m.text.trim().isEmpty || v <= 0) {
          toast(context, 'Detail aur valid amount likhein.');
          return false;
        }
        store.addExpense(m.text.trim(), v);
        return true;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          var tdr = 0, tcr = 0;
          final rows = <(String, int, int)>[];
          for (final a in accounts) {
            final n = store.net(a, DateTime(2000));
            final dr = n > 0 ? n : 0, cr = n < 0 ? -n : 0;
            tdr += dr;
            tcr += cr;
            rows.add((a, dr, cr));
          }
          return Padding(
            padding: EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header(
                  'Roznamcha',
                  t(
                    'Day book - every entry posts automatically (double-entry).',
                    'Har entry khud ba khud post hoti hai (double-entry).',
                  ),
                  actions: [
                    FilledButton.icon(
                      onPressed: () => expenseDialog(context),
                      icon: Icon(Icons.remove_circle_outline),
                      label: Text(t('Add Expense', 'Kharcha')),
                    ),
                  ],
                ),
                TabBar(
                  tabs: [
                    Tab(text: 'Roznamcha'),
                    Tab(text: 'Trial Balance'),
                  ],
                ),
                SizedBox(height: 12),
                Expanded(
                  child: TabBarView(
                    children: [
                      store.journals.isEmpty
                          ? Center(
                              child: Text(
                                t('No entries yet.', 'Abhi koi entry nahi.'),
                                style: TextStyle(color: muted),
                              ),
                            )
                          : ListView(
                              children: [
                                for (final j in store.journals)
                                  Padding(
                                    padding: EdgeInsets.only(bottom: 8),
                                    child: box(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                '#${j.no}',
                                                style: TextStyle(
                                                  color: brandLight,
                                                ),
                                              ),
                                              SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  j.memo,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                fmtDate(j.date),
                                                style: TextStyle(
                                                  color: muted,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ],
                                          ),
                                          Divider(),
                                          for (final l in j.lines)
                                            Padding(
                                              padding: EdgeInsets.symmetric(
                                                vertical: 2,
                                              ),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      l.cr > 0
                                                          ? '    ${l.acct}'
                                                          : l.acct,
                                                    ),
                                                  ),
                                                  SizedBox(
                                                    width: 100,
                                                    child: Text(
                                                      l.dr > 0
                                                          ? 'Dr ${money(l.dr)}'
                                                          : '',
                                                      textAlign:
                                                          TextAlign.right,
                                                    ),
                                                  ),
                                                  SizedBox(
                                                    width: 100,
                                                    child: Text(
                                                      l.cr > 0
                                                          ? 'Cr ${money(l.cr)}'
                                                          : '',
                                                      textAlign:
                                                          TextAlign.right,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                      SingleChildScrollView(
                        child: box(
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Account',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 110,
                                    child: Text(
                                      'Debit',
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 110,
                                    child: Text(
                                      'Credit',
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Divider(),
                              for (final r in rows)
                                Padding(
                                  padding: EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    children: [
                                      Expanded(child: Text(r.$1)),
                                      SizedBox(
                                        width: 110,
                                        child: Text(
                                          r.$2 > 0 ? money(r.$2) : '-',
                                          textAlign: TextAlign.right,
                                        ),
                                      ),
                                      SizedBox(
                                        width: 110,
                                        child: Text(
                                          r.$3 > 0 ? money(r.$3) : '-',
                                          textAlign: TextAlign.right,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Divider(),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'TOTAL',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 110,
                                    child: Text(
                                      money(tdr),
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 110,
                                    child: Text(
                                      money(tcr),
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 10),
                              Text(
                                tdr == tcr
                                    ? 'Books balanced (Dr = Cr)'
                                    : 'Books not balanced',
                                style: TextStyle(
                                  color: tdr == tcr
                                      ? Colors.greenAccent
                                      : Colors.redAccent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------- REPORTS ----------
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  String period = 'Today';

  Widget line(String l, String v, {bool bold = false, Color? color}) => Padding(
    padding: EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(
            l,
            style: TextStyle(fontWeight: bold ? FontWeight.bold : null),
          ),
        ),
        Text(
          v,
          style: TextStyle(
            fontWeight: bold ? FontWeight.bold : null,
            color: color,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final now = DateTime.now();
        final from = switch (period) {
          'Today' => DateTime(now.year, now.month, now.day),
          'Last 7 days' => now.subtract(Duration(days: 7)),
          _ => DateTime(2000),
        };
        final salesAmt = -store.net('Sales', from);
        final cogs = store.net('COGS', from);
        final repairInc = -store.net('Repair Income', from);
        final exp = store.net('Expenses', from);
        final sal = store.net('Salaries', from);
        final gross = salesAmt - cogs;
        final netProfit = gross + repairInc - exp - sal;

        final inPeriod = store.sales
            .where((s) => !s.date.isBefore(from))
            .toList();
        final agg = <String, (double, int)>{};
        for (final s in inPeriod) {
          for (final l in s.lines) {
            final key = itemLabel(l.p);
            final cur = agg[key] ?? (0.0, 0);
            agg[key] = (cur.$1 + l.qty, cur.$2 + l.total);
          }
        }
        final top = agg.entries.toList()
          ..sort((a, b) => b.value.$2.compareTo(a.value.$2));
        double groupQty(List<Product> g) =>
            g.fold<double>(0, (a, p) => a + p.shopQty + p.godamQty);
        final slow = groupProducts(store.products)
            .where(
              (g) => !agg.containsKey(itemLabel(g.first)) && groupQty(g) > 0,
            )
            .take(5)
            .toList();
        final stockUnits = store.products.fold<double>(
          0,
          (a, p) => a + p.shopQty + p.godamQty,
        );
        final stockValue = store.products.fold<int>(
          0,
          (a, p) => a + (p.cost * (p.shopQty + p.godamQty)).round(),
        );

        return SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header(
                'Reports / Hisaab',
                t(
                  'Sales, profit, cash and best-selling items.',
                  'Sales, munafa, cash aur sab se zyada bikne wale items.',
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final p in ['Today', 'Last 7 days', 'All time'])
                    ChoiceChip(
                      label: Text(p),
                      selected: period == p,
                      onSelected: (_) => setState(() => period = p),
                    ),
                ],
              ),
              SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  statCard('Sales', money(salesAmt), Icons.payments_outlined),
                  statCard(
                    'Gross Profit',
                    money(gross),
                    Icons.trending_up,
                    color: Colors.lightGreenAccent,
                  ),
                  statCard(
                    'Net Profit',
                    money(netProfit),
                    Icons.account_balance,
                    color: netProfit >= 0
                        ? Colors.greenAccent
                        : Colors.redAccent,
                  ),
                  statCard('Bills', '${inPeriod.length}', Icons.receipt_long),
                ],
              ),
              SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, c) {
                  final w = c.maxWidth >= 800
                      ? (c.maxWidth - 16) / 2
                      : c.maxWidth;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      SizedBox(
                        width: w,
                        child: box(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Profit & Loss',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Divider(),
                              line('Sales', money(salesAmt)),
                              line('Cost of goods (COGS)', '- ${money(cogs)}'),
                              line('Gross profit', money(gross), bold: true),
                              line('Repair income', '+ ${money(repairInc)}'),
                              line('Expenses', '- ${money(exp)}'),
                              line('Salaries', '- ${money(sal)}'),
                              Divider(),
                              line(
                                'Net profit',
                                money(netProfit),
                                bold: true,
                                color: netProfit >= 0
                                    ? Colors.greenAccent
                                    : Colors.redAccent,
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: box(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Cash Position',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Divider(),
                              line('Cash in drawer', money(store.cashInDrawer)),
                              line(
                                'Card/Bank',
                                money(store.net('Card/Bank', DateTime(2000))),
                              ),
                              line('Lena (receivable)', money(store.lena)),
                              line('Dena (payable)', money(store.dena)),
                              line('Inventory (at cost)', money(stockValue)),
                              line('Stock units', qtyStr(stockUnits)),
                              line(
                                'Inventory (books)',
                                money(store.net('Inventory', DateTime(2000))),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: box(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t(
                                  'Best-selling items',
                                  'Zyada bikne wale items',
                                ),
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Divider(),
                              if (top.isEmpty)
                                Text(
                                  'Is period mein koi sale nahi.',
                                  style: TextStyle(color: muted),
                                )
                              else
                                for (final e in top.take(5))
                                  line(
                                    '${e.key}  (Ãƒâ€”${qtyStr(e.value.$1)})',
                                    money(e.value.$2),
                                  ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: box(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t('Slow-moving items', 'Na bikne wale items'),
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Divider(),
                              if (slow.isEmpty)
                                Text(
                                  'Koi nahi.',
                                  style: TextStyle(color: muted),
                                )
                              else
                                for (final g in slow)
                                  line(
                                    itemLabel(g.first),
                                    '${qtyStr(groupQty(g))} ${g.first.unit} in stock',
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------- STAFF & PAYROLL ----------
class StaffPage extends StatelessWidget {
  const StaffPage({super.key});

  void addDialog(BuildContext context) {
    final n = TextEditingController(), s = TextEditingController();
    var role = 'Cashier';
    formDialog(
      context,
      t('Add Staff', 'Staff Add'),
      (set) => Column(
        children: [
          tf(n, 'Naam *'),
          dd('Role', role, [
            'Manager',
            'Cashier',
            'Accountant',
            'Worker',
          ], (v) => set(() => role = v)),
          tf(s, 'Monthly Salary (Rs)', num: true),
        ],
      ),
      'Save',
      () {
        if (n.text.trim().isEmpty) {
          toast(context, 'Naam zaroori hai.');
          return false;
        }
        store.addStaff(n.text.trim(), role, toPaisa(s.text));
        return true;
      },
    );
  }

  void editDialog(BuildContext context, Staff staffMember) {
    final nameC = TextEditingController(text: staffMember.name);
    final salaryC = TextEditingController(
      text: (staffMember.salary / 100).toStringAsFixed(2),
    );

    var selectedRole = staffMember.role;

    final roles = <String>[
      'Manager',
      'Cashier',
      'Accountant',
      'Worker',
    ];

    if (!roles.contains(selectedRole)) {
      roles.add(selectedRole);
    }

    formDialog(
      context,
      t('Edit Staff', 'Staff Edit'),
      (set) => Column(
        children: [
          tf(nameC, 'Staff Name *'),
          dd(
            'Role',
            selectedRole,
            roles,
            (v) => set(() => selectedRole = v),
          ),
          tf(salaryC, 'Monthly Salary (Rs)', num: true),
        ],
      ),
      'Update Staff',
      () {
        final name = nameC.text.trim();
        final parsedSalary = double.tryParse(
          salaryC.text.trim().replaceAll(',', ''),
        );

        if (name.isEmpty) {
          toast(context, 'Staff name is required.');
          return false;
        }

        if (parsedSalary == null || parsedSalary < 0) {
          toast(context, 'Please enter a valid salary.');
          return false;
        }

        store.update(() {
          staffMember.name = name;
          staffMember.role = selectedRole;
          staffMember.salary = toPaisa(salaryC.text);
        });

        toast(context, 'Staff details updated successfully.', ok: true);
        return true;
      },
    );
  }

  void advanceDialog(BuildContext context, Staff s) {
    final a = TextEditingController();
    formDialog(
      context,
      'Advance - ${s.name}',
      (set) => tf(a, 'Amount (Rs)', num: true),
      'Give Advance',
      () {
        final v = toPaisa(a.text);
        if (v <= 0) {
          toast(context, 'Valid amount likhein.');
          return false;
        }
        store.giveAdvance(s, v);
        return true;
      },
    );
  }

  void payDialog(BuildContext context, Staff s) {
    final adv = s.advances > s.salary ? s.salary : s.advances;
    showDialog(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Salary - ${s.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            detailRow('Salary', money(s.salary)),
            detailRow('Advance kati', money(adv)),
            detailRow('Net ada', money(s.salary - adv)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text('Cancel')),
          FilledButton(
            onPressed: () {
              store.paySalary(s);
              Navigator.pop(d);
              toast(context, 'Salary ada ho gayi.', ok: true);
            },
            child: Text('Pay Salary'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            header(
              'Staff & Payroll',
              t(
                'Staff roles, advances and monthly salary.',
                'Staff, advance aur mahana tankhwah.',
              ),
              actions: [
                FilledButton.icon(
                  onPressed: () => addDialog(context),
                  icon: Icon(Icons.person_add_alt_1),
                  label: Text(t('Add Staff', 'Staff Add')),
                ),
              ],
            ),
            if (store.staff.isEmpty)
              box(
                child: Center(
                  child: Text(
                    t('No staff yet.', 'Abhi koi staff nahi.'),
                    style: TextStyle(color: muted),
                  ),
                ),
              )
            else
              for (final s in store.staff)
                Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: box(
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: brand,
                          child: Icon(Icons.person),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${s.role} Salary ${money(s.salary)}',
                                style: TextStyle(color: muted),
                              ),
                              if (s.advances > 0)
                                Text(
                                  'Advance baqi: ${money(s.advances)}',
                                  style: TextStyle(color: Colors.orangeAccent),
                                ),
                            ],
                          ),
                        ),
                        Wrap(
                          spacing: 6,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => editDialog(context, s),
                              icon: Icon(Icons.edit_outlined),
                              label: Text('Edit'),
                            ),
                            OutlinedButton(
                              onPressed: () => advanceDialog(context, s),
                              child: Text('Advance'),
                            ),
                            FilledButton(
                              onPressed: () => payDialog(context, s),
                              child: Text('Salary'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

// ---------- SALES HISTORY ----------
class SalesHistoryPage extends StatefulWidget {
  const SalesHistoryPage({super.key});
  @override
  State<SalesHistoryPage> createState() => _SalesHistoryPageState();
}

class _SalesHistoryPageState extends State<SalesHistoryPage> {
  Future<void> _deleteInvoice(Sale sale) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete invoice?'),
        content: Text(
          'Delete invoice ${sale.invoice}? Stock quantities will not be restored. '
          'Invoices with any received udhaar payment cannot be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final error = store.deleteSaleInvoice(sale);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ?? 'Invoice ${sale.invoice} deleted.'),
        backgroundColor: error == null ? Colors.green : Colors.red,
      ),
    );
  }

  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final q = search.text.trim().toLowerCase();
        final outstandingByParty = {
  for (final p in store.parties)
    p.id: saleOutstandingByInvoice(p),
};
        final list = store.sales
            .where(
              (x) =>
                  q.isEmpty ||
                  x.invoice.toLowerCase().contains(q) ||
                  x.customer.toLowerCase().contains(q) ||
                  x.lines.any(
                    (l) =>
                        itemLabel(l.p).toLowerCase().contains(q) ||
                        l.p.imei.contains(q) ||
                        l.p.imei2.contains(q) ||
                        l.p.color.toLowerCase().contains(q),
                  ),
            )
            .toList();
        final total = list.fold<int>(0, (a, x) => a + x.total);
        return SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header(
                'Sales History',
                t(
                  'All bills - tap one to view or copy the receipt.',
                  'Tamam bills - receipt dekhne ya copy karne ke liye tap karein.',
                ),
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  statCard('Bills', '${list.length}', Icons.receipt_long),
                  statCard('Total', money(total), Icons.payments_outlined),
                ],
              ),
              SizedBox(height: 14),
              tf(
                search,
                'Invoice, customer ya item search karein',
                icon: Icons.search,
                onChanged: (_) => setState(() {}),
              ),
              if (list.isEmpty)
                box(
                  child: Center(
                    child: Text(
                      t('No sales yet.', 'Abhi koi sale nahi.'),
                      style: TextStyle(color: muted),
                    ),
                  ),
                )
              else
                for (final x in list)
                  Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: box(
                      pad: EdgeInsets.zero,
                      child: ListTile(
                        onTap: () => showReceipt(context, x),
                        title: Row(
                          children: [
                            Text(
                              x.invoice,
                              style: TextStyle(color: brandLight),
                            ),
                            SizedBox(width: 10),
                            Expanded(child: Text(x.customer)),
                            Text(
                              money(x.total),
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${fmtDate(x.date)} | ${x.lines.map((l) => itemLabel(l.p)).join(', ')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                            if (saleImeiLine(x).isNotEmpty)
                              Text(
                                saleImeiLine(x),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: muted, fontSize: 12),
                              ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (x.udhaar > 0)
                              Builder(
                                builder: (context) {
                                  final due = outstandingByParty[x.partyId]?[x.invoice]
                                      ?? x.udhaar;
                                  final label = due <= 0
                                      ? 'Received'
                                      : due < x.udhaar
                                          ? 'Partially Received | ${money(due)}'
                                          : 'Udhaar ${money(due)}';
                                  return Chip(
                                    label: Text(label),
                                    visualDensity: VisualDensity.compact,
                                  );
                                },
                              ),
                            IconButton(
                              tooltip: 'Delete invoice',
                              icon: const Icon(Icons.delete_outline, color: Colors.red),
                              onPressed: () => _deleteInvoice(x),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

// ---------- SETTINGS ----------
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
    late Future<Map<String, String>> accountInfo = loadAccountInfo();

  Future<Map<String, String>> loadAccountInfo() async {
    final user = await FirebaseAuth.instance.authStateChanges().first;
    if (user == null) return {};

    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    final data = doc.data() ?? {};

    return {
      'name': data['name']?.toString() ?? user.displayName ?? '',
      'email': user.email ?? '',
      'phone': data['phone']?.toString() ?? '',
      'role': data['role']?.toString() ?? store.role,
    };
  }
  late final shopC = TextEditingController(text: store.shopName);
  late final phoneC = TextEditingController(text: store.shopPhone);
  late final addrC = TextEditingController(text: store.shopAddress);
  late final footC = TextEditingController(text: store.receiptFooter);
  late final taxC = TextEditingController(text: qtyStr(store.taxRate));

  static const accents = <String, Color>{
    'Green': Color(0xFF0E7A5F),
    'Blue': Color(0xFF2563EB),
    'Purple': Color(0xFF7C3AED),
    'Orange': Color(0xFFEA580C),
    'Red': Color(0xFFDC2626),
    'Teal': Color(0xFF0891B2),
    'Pink': Color(0xFFDB2777),
  };

  @override
  void dispose() {
    for (final c in [shopC, phoneC, addrC, footC, taxC]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget section(String title, IconData icon, List<Widget> children) => Padding(
    padding: EdgeInsets.only(bottom: 16),
    child: box(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: brandLight),
              SizedBox(width: 10),
              Text(
                title,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          Divider(height: 24),
          ...children,
        ],
      ),
    ),
  );

  void saveShop() {
    store.update(() {
      store.shopName = shopC.text.trim().isEmpty
          ? 'My Mobile Shop'
          : shopC.text.trim();
      store.shopPhone = phoneC.text.trim();
      store.shopAddress = addrC.text.trim();
      store.receiptFooter = footC.text.trim();
    });
    toast(context, 'Shop ki maloomat save ho gayin.', ok: true);
  }
  Widget accountSection() {
  return section('My Account', Icons.account_circle_outlined, [
    FutureBuilder<Map<String, String>>(
      future: accountInfo,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Text('Account details load nahi ho sakin: ${snapshot.error}');
        }

        final info = snapshot.data ?? {};

        Widget accountRow(String label, String value) {
          return Padding(
            padding: EdgeInsets.symmetric(vertical: 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 105,
                  child: Text(label, style: TextStyle(color: muted)),
                ),
                Expanded(
                  child: Text(
                    value.isEmpty ? 'Not provided' : value,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          );
        }

        return Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 27,
                  backgroundColor: brandLight,
                  child: Icon(Icons.person, color: Colors.white, size: 30),
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        info['name']?.isNotEmpty == true
                            ? info['name']!
                            : 'My Account',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        info['role'] ?? store.role,
                        style: TextStyle(color: muted),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.verified_user_outlined, color: brandLight),
              ],
            ),
            Divider(height: 28),
            accountRow('Full Name', info['name'] ?? ''),
            accountRow('Email', info['email'] ?? ''),
            accountRow('Mobile', info['phone'] ?? ''),
            accountRow('Account Type', info['role'] ?? store.role),
          ],
        );
      },
    ),
  ]);
}

  void confirmClear() {
    showDialog(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Saara data delete karein?'),
        content: Text(
          'Items, parties, sales, khata, roznamcha, repairs aur staff sab hat jayega. Settings rahengi. Ye wapas nahi hoga.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              store.clearAll();
              Navigator.pop(d);
              toast(context, 'Saara data delete ho gaya.', ok: true);
            },
            child: Text('Delete All'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header(
                  'Settings',
                  t(
                    'Theme, shop profile, billing and data.',
                    'Theme, dukaan ki maloomat, billing aur data.',
                  ),
                ),
                accountSection(),
                section('Appearance / Theme', Icons.palette_outlined, [
                  Text('Theme mode', style: TextStyle(color: muted)),
                  SizedBox(height: 8),
                  SegmentedButton<ThemeMode>(
                    segments: [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System'),
                        icon: Icon(Icons.brightness_auto),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Light'),
                        icon: Icon(Icons.light_mode_outlined),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text('Dark'),
                        icon: Icon(Icons.dark_mode_outlined),
                      ),
                    ],
                    selected: {store.themeMode},
                    onSelectionChanged: (v) =>
                        store.update(() => store.themeMode = v.first),
                  ),
                  SizedBox(height: 18),
                  Text('Accent colour', style: TextStyle(color: muted)),
                  SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final e in accents.entries)
                        Tooltip(
                          message: e.key,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(30),
                            onTap: () =>
                                store.update(() => store.accent = e.value),
                            child: CircleAvatar(
                              radius: 18,
                              backgroundColor: e.value,
                              child:
                                  store.accent.toARGB32() == e.value.toARGB32()
                                  ? Icon(
                                      Icons.check,
                                      color: Colors.white,
                                      size: 18,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: 18),
                  Text(
                    'Text size (${(store.textScale * 100).round()}%)',
                    style: TextStyle(color: muted),
                  ),
                  Slider(
                    min: 0.85,
                    max: 1.3,
                    divisions: 9,
                    value: store.textScale,
                    onChanged: (v) => store.update(() => store.textScale = v),
                  ),
                  SizedBox(height: 8),
                  Text('Language / Zabaan', style: TextStyle(color: muted)),
                  SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(value: true, label: Text('Roman Urdu')),
                      ButtonSegment(value: false, label: Text('English')),
                    ],
                    selected: {store.roman},
                    onSelectionChanged: (v) => store.setRoman(v.first),
                  ),
                ]),
                section('Shop Profile', Icons.storefront_outlined, [
                  tf(
                    shopC,
                    'Dukaan ka naam',
                    icon: Icons.store_mall_directory_outlined,
                  ),
                  tf(phoneC, 'Phone', phone: true, icon: Icons.phone_outlined),
                  tf(addrC, 'Address', icon: Icons.location_on_outlined),
                  tf(footC, 'Receipt ke neeche message', icon: Icons.notes),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: saveShop,
                      icon: Icon(Icons.save_outlined),
                      label: Text('Save'),
                    ),
                  ),
                ]),
                section('Billing', Icons.receipt_long_outlined, [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Sales tax / GST'),
                    subtitle: Text(
                      'Default off. On karne par bill mein tax add hoga.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    value: store.taxOn,
                    onChanged: (v) => store.update(() => store.taxOn = v),
                  ),
                  if (store.taxOn)
                    tf(
                      taxC,
                      'Tax rate (%)',
                      num: true,
                      onChanged: (v) {
                        final r = toQty(v);
                        store.update(
                          () => store.taxRate = r < 0 ? 0 : (r > 100 ? 100 : r),
                        );
                      },
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Stock 0 hone par bhi bechne dein'),
                    subtitle: Text(
                      'Off rakhein to kam stock par sale block hogi.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    value: store.allowNegative,
                    onChanged: (v) =>
                        store.update(() => store.allowNegative = v),
                  ),
                  SizedBox(height: 8),
                  dd(
                    'Currency symbol',
                    store.currency,
                    ['Rs', 'PKR'],
                    (v) => store.update(() => store.currency = v),
                  ),
                  dd(
                    'Receipt paper (print)',
                    store.paper,
                    ['80mm', '58mm', 'A4'],
                    (v) => store.update(() => store.paper = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Sale ke baad receipt khud print karein'),
                    subtitle: Text(
                      'On ho to har sale ke baad print dialog khul jayega.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    value: store.autoPrint,
                    onChanged: (v) => store.update(() => store.autoPrint = v),
                  ),
                ]),
                section('Data & Backup', Icons.storage_outlined, [
                  Card(
                    margin: EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.cloud_sync_outlined, color: brand),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Cloud Sync',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              Chip(
                                avatar: Icon(
                                  store.cloudStatus == 'Synced' ||
                                          store.cloudStatus == 'PC data uploaded' ||
                                          store.cloudStatus == 'Cloud connected'
                                      ? Icons.cloud_done
                                      : Icons.cloud_off,
                                  size: 16,
                                ),
                                label: Text(store.cloudStatus),
                              ),
                            ],
                          ),
                          SizedBox(height: 6),
                          Text(
                            store.cloudShopId == null
                                ? 'Cloud account link abhi complete nahi. Login aur shop linking verify karein.'
                                : 'Is account ki shop ke saath sync enabled hai. Internet available ho to changes automatically sync honge.',
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                          SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              onPressed: store.cloudShopId == null
                                  ? null
                                  : () async {
                                      await store.flush();
                                      if (!context.mounted) return;
                                      toast(
                                        context,
                                        'Cloud sync status: ${store.cloudStatus}',
                                        ok: store.cloudStatus == 'Synced',
                                      );
                                    },
                              icon: Icon(Icons.sync),
                              label: Text('Sync Now'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: store.exportJson()),
                          );
                          toast(
                            context,
                            'Backup (JSON) copy ho gaya - kisi safe jagah paste karke rakh lein.',
                            ok: true,
                          );
                        },
                        icon: Icon(Icons.copy_all_outlined),
                        label: Text('Backup copy karein (JSON)'),
                      ),
                      if (store.products.isEmpty)
                        OutlinedButton.icon(
                          onPressed: () {
                            store.loadDemo();
                            toast(context, 'Demo data load ho gaya.', ok: true);
                          },
                          icon: Icon(Icons.science_outlined),
                          label: Text('Demo data load karein'),
                        ),
                      if (store.role == 'Owner')
                        OutlinedButton.icon(
                          onPressed: confirmClear,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                          ),
                          icon: Icon(Icons.delete_forever_outlined),
                          label: Text('Saara data delete'),
                        ),
                    ],
                  ),
                  SizedBox(height: 10),
                  Text(
                    'Mashwara: apne business data ka JSON backup regular save karte rahein.',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ]),
                section('About', Icons.info_outline, [
                  detailRow('App', appName),
                  detailRow('Tagline', appTagline),
                  detailRow('Version', '1.0.0'),
                  detailRow('Role', store.role),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
// ---------- CUSTOMERS ----------
List<Sale> salesOf(Party p) =>
    store.sales.where((x) => x.partyId == p.id).toList();

DateTime? lastSaleOf(Party p) {
  final l = salesOf(p);
  return l.isEmpty ? null : l.first.date;
}

Map<String, int> saleOutstandingByInvoice(Party p) {
  final partySales = store.sales
      .where((s) => s.partyId == p.id && s.udhaar > 0)
      .toList();

  final outstanding = <String, int>{};
  final invoiceOrder = <String>[];

  for (final row in p.rows) {
    if (row.amount > 0 && row.note.endsWith(' udhaar')) {
      final invoice = row.note.substring(
        0,
        row.note.length - ' udhaar'.length,
      );

      final matchingSales = partySales.where(
        (s) => s.invoice == invoice,
      );

      if (matchingSales.isNotEmpty &&
          !outstanding.containsKey(invoice)) {
        outstanding[invoice] = matchingSales.first.udhaar;
        invoiceOrder.add(invoice);
      }
    }

    if (row.amount < 0 && row.note == 'Payment received') {
      var payment = -row.amount;

      for (final invoice in invoiceOrder) {
        if (payment <= 0) break;

        final due = outstanding[invoice] ?? 0;
        if (due <= 0) continue;

        final applied = payment < due ? payment : due;
        outstanding[invoice] = due - applied;
        payment -= applied;
      }
    }
  }

  return outstanding;
}

/// Active = bought in last 30 days, Inactive = older, New = no purchase yet.

/// Active = bought in last 30 days, Inactive = older, New = no purchase yet.
String custStatus(Party p) {
  if (!p.customer) return 'Not a customer';
  final last = lastSaleOf(p);
  if (last == null) return 'New';
  return DateTime.now().difference(last).inDays <= 30 ? 'Active' : 'Inactive';
}

Color statusColor(String s) {
  switch (s) {
    case 'Active':
      return Colors.greenAccent.shade700;
    case 'Inactive':
      return Colors.orange;
    case 'New':
      return Colors.lightBlue;
    default:
      return muted;
  }
}

Widget statusPill(String s) {
  final c = statusColor(s);
  return Container(
    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: c.withAlpha(40),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: c.withAlpha(120)),
    ),
    child: Text(s, style: TextStyle(color: c, fontSize: 11)),
  );
}

void customerDialog(BuildContext context, {Party? edit}) {
  final n = TextEditingController(text: edit?.name ?? '');
  final ph = TextEditingController(text: edit?.phone ?? '');
  final ad = TextEditingController(text: edit?.address ?? '');
  final nt = TextEditingController(text: edit?.note ?? '');
  final op = TextEditingController();
  var isCust = edit?.customer ?? true;
  var isSupp = edit?.supplier ?? false;
  var dir = 'Lena (unhon ne dene hain)';
  formDialog(
    context,
    edit == null
        ? t('New Customer', 'Naya Customer')
        : t('Edit Customer', 'Customer Edit'),
    (set) => Column(
      children: [
        tf(n, 'Naam *', icon: Icons.person_outline),
        tf(ph, 'Phone', phone: true, icon: Icons.phone_outlined),
        tf(ad, 'Address', icon: Icons.location_on_outlined),
        tf(nt, 'Note (optional)', icon: Icons.notes),
        if (edit != null) ...[
  SizedBox(height: 12),
  AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final balance = edit.balance;
      final balanceLabel = balance > 0
          ? 'Lena hai'
          : balance < 0
              ? 'Dena hai'
              : 'Clear';

      return Container(
        width: double.infinity,
        padding: EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Current Balance',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 6),
            Text(
              '$balanceLabel: ${money(balance.abs())}',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: balance > 0
                    ? Colors.orange
                    : balance < 0
                        ? Colors.red
                        : Colors.green,
              ),
            ),
            SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () {
                paymentDialog(context, edit);
              },
              icon: Icon(Icons.payments_outlined),
              label: Text('Manage Payment'),
            ),
          ],
        ),
      );
    },
  ),
],
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text('Customer hai'),
          value: isCust,
          onChanged: (v) => set(() => isCust = v),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text('Supplier bhi hai'),
          value: isSupp,
          onChanged: (v) => set(() => isSupp = v),
        ),
        if (edit == null) ...[
          dd('Opening balance type', dir, [
            'Lena (unhon ne dene hain)',
            'Dena (humne dene hain)',
          ], (v) => set(() => dir = v)),
          tf(op, 'Opening balance (Rs)', num: true),
        ],
      ],
    ),
    'Save',
    () {
      final name = n.text.trim(), phone = ph.text.trim();
      if (name.isEmpty) {
        toast(context, 'Naam zaroori hai.');
        return false;
      }
      if (!isCust && !isSupp) {
        toast(context, 'Customer ya Supplier select karein.');
        return false;
      }
      if (phone.isNotEmpty &&
          store.parties.any((x) => x != edit && x.phone == phone)) {
        toast(context, 'Ye phone number pehle se kisi party ka hai.');
        return false;
      }
      if (edit == null) {
        var o = toPaisa(op.text);
        if (dir.startsWith('Dena')) o = -o;
        final p = store.addParty(name, phone, isCust, isSupp, o);
        p.address = ad.text.trim();
        p.note = nt.text.trim();
      } else {
        edit.name = name;
        edit.phone = phone;
        edit.address = ad.text.trim();
        edit.note = nt.text.trim();
        edit.customer = isCust;
        edit.supplier = isSupp;
      }
      store.refresh();
      toast(context, 'Customer save ho gaya.', ok: true);
      return true;
    },
  );
}

class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});
  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  final search = TextEditingController();
  String filter = 'All';
  static const filters = [
    'All',
    'Active',
    'Inactive',
    'New',
    'Udhaar',
    'Customer nahi',
  ];

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  /// Pick any customer (searchable) and open the edit dialog.
  void pickCustomerToEdit() {
    final customers = store.parties.where((x) => x.customer).toList();
    if (customers.isEmpty) {
      toast(context, 'Pehle koi customer add karein.');
      return;
    }
    final q = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (ctx, set) {
          final key = q.text.trim().toLowerCase();
          final shown = customers.where((x) {
            return key.isEmpty ||
                x.name.toLowerCase().contains(key) ||
                x.phone.contains(key) ||
                x.address.toLowerCase().contains(key);
          }).toList();
          return AlertDialog(
            title: Text('Select Customer to Edit'),
            content: SizedBox(
              width: 440,
              height: 440,
              child: Column(
                children: [
                  tf(
                    q,
                    'Naam, phone ya address search karein',
                    icon: Icons.search,
                    onChanged: (_) => set(() {}),
                  ),
                  Expanded(
                    child: shown.isEmpty
                        ? Center(
                            child: Text(
                              'Koi customer nahi mila.',
                              style: TextStyle(color: muted),
                            ),
                          )
                        : ListView.builder(
                            itemCount: shown.length,
                            itemBuilder: (context, index) {
                              final x = shown[index];
                              return ListTile(
                                title: Text(x.name),
                                subtitle: Text(
                                  x.phone.isEmpty ? 'Phone nahi' : x.phone,
                                ),
                                trailing: Icon(Icons.edit_outlined),
                                onTap: () {
                                  Navigator.pop(d);
                                  customerDialog(context, edit: x);
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d),
                child: Text('Cancel'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final customers = store.parties.where((x) => x.customer).toList();
        final q = search.text.trim().toLowerCase();
        final list = store.parties.where((x) {
          final m =
              q.isEmpty ||
              x.name.toLowerCase().contains(q) ||
              x.phone.contains(q) ||
              x.address.toLowerCase().contains(q);
          final st = custStatus(x);
          final f = switch (filter) {
            'Active' => st == 'Active',
            'Inactive' => st == 'Inactive',
            'New' => st == 'New',
            'Udhaar' => x.customer && x.balance > 0,
            'Customer nahi' => !x.customer,
            _ => x.customer,
          };
          return m && f;
        }).toList();

        return SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header(
                t('Customers', 'Customers'),
                t(
                  'Who your customers are - and who is not.',
                  'Kaun se customers hain aur kaun se nahi.',
                ),
                actions: [
                  FilledButton.icon(
                    onPressed: () => customerDialog(context),
                    icon: Icon(Icons.person_add_alt_1),
                    label: Text(t('Add Customer', 'Customer Add')),
                  ),
                  OutlinedButton.icon(
                    onPressed: pickCustomerToEdit,
                    icon: Icon(Icons.edit_outlined),
                    label: Text(t('Edit Customer', 'Customer Edit')),
                  ),
                ],
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  statCard(
                    'Total Customers',
                    '${customers.length}',
                    Icons.people_outline,
                  ),
                  statCard(
                    'Active (30 din)',
                    '${customers.where((x) => custStatus(x) == 'Active').length}',
                    Icons.check_circle_outline,
                    color: Colors.greenAccent,
                  ),
                  statCard(
                    'Inactive',
                    '${customers.where((x) => custStatus(x) == 'Inactive').length}',
                    Icons.pause_circle_outline,
                    color: Colors.orangeAccent,
                  ),
                  statCard(
                    'Udhaar wale',
                    '${customers.where((x) => x.balance > 0).length}',
                    Icons.south_west,
                    color: Colors.redAccent,
                  ),
                ],
              ),
              SizedBox(height: 16),
              tf(
                search,
                'Naam, phone ya address search karein',
                icon: Icons.search,
                onChanged: (_) => setState(() {}),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in filters)
                    ChoiceChip(
                      label: Text(f),
                      selected: filter == f,
                      onSelected: (_) => setState(() => filter = f),
                    ),
                ],
              ),
              SizedBox(height: 12),
              if (list.isEmpty)
                box(
                  child: Center(
                    child: Text(
                      t('No customers found.', 'Koi customer nahi mila.'),
                      style: TextStyle(color: muted),
                    ),
                  ),
                )
              else
                for (final x in list)
                  Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: box(
                      pad: EdgeInsets.zero,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: brand,
                          foregroundColor: Colors.white,
                          child: Text(
                            x.name.isEmpty ? '?' : x.name[0].toUpperCase(),
                          ),
                        ),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                x.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            SizedBox(width: 8),
                            statusPill(custStatus(x)),
                          ],
                        ),
                        subtitle: Text(
                          '${x.phone.isEmpty ? 'Phone nahi' : x.phone}  ${salesOf(x).length} bills ${money(salesOf(x).fold<int>(0, (a, b) => a + b.total))}'
                          '${lastSaleOf(x) == null ? '' : '\nAakhri kharidari: ${fmtDate(lastSaleOf(x)!)}'}',
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                        isThreeLine: lastSaleOf(x) != null,
                        trailing: x.balance == 0
                            ? null
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    money(x.balance.abs()),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: x.balance > 0
                                          ? Colors.greenAccent.shade700
                                          : Colors.orange,
                                    ),
                                  ),
                                  Text(
                                    x.balance > 0 ? 'Lena' : 'Dena',
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CustomerDetailPage(party: x),
                                       ),
            ),
          ),
        ),
      ),
    ],
  ),
);
      },
    );
  }
}
class CustomerDetailPage extends StatelessWidget {
  final Party party;
  const CustomerDetailPage({super.key, required this.party});

  void confirmDelete(BuildContext context) {
    if (party.balance != 0) {
      toast(context, 'Pehle khata clear karein - balance baqi hai.');
      return;
    }
    showDialog(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Customer delete karein?'),
        content: Text(
          '"${party.name}" list se hata diya jayega. Purane bills mehfooz rahenge.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              Navigator.pop(d);
              Navigator.pop(context);
              store.deleteParty(party);
            },
            child: Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final sales = salesOf(party);
        final total = sales.fold<int>(0, (a, b) => a + b.total);
        final last = lastSaleOf(party);
        final repairs = party.phone.isEmpty
            ? <RepairJob>[]
            : store.repairs.where((r) => r.phone == party.phone).toList();
        final st = custStatus(party);
        final reminder =
            'Assalam o Alaikum ${party.name}, aap ka ${money(party.balance)} baqi hai. Meharbani farma kar ada kar dein. Shukriya.';

        return Scaffold(
          appBar: AppBar(
            title: Text(party.name),
            backgroundColor: panel,
            actions: [
              IconButton(
                tooltip: 'Edit',
                onPressed: () => customerDialog(context, edit: party),
                icon: Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Delete',
                onPressed: () => confirmDelete(context),
                icon: Icon(Icons.delete_outline, color: Colors.redAccent),
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                box(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: brand,
                            foregroundColor: Colors.white,
                            child: Text(
                              party.name.isEmpty
                                  ? '?'
                                  : party.name[0].toUpperCase(),
                              style: TextStyle(fontSize: 22),
                            ),
                          ),
                          SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  party.name,
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  children: [
                                    statusPill(st),
                                    if (party.supplier) statusPill('Supplier'),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Divider(height: 28),
                      detailRow(
                        'Phone',
                        party.phone.isEmpty ? '-' : party.phone,
                      ),
                      detailRow(
                        'Address',
                        party.address.isEmpty ? '-' : party.address,
                      ),
                      detailRow('Note', party.note.isEmpty ? '-' : party.note),
                      detailRow(
                        'Khata',
                        party.balance > 0
                            ? 'Lena: ${money(party.balance)}'
                            : party.balance < 0
                            ? 'Dena: ${money(-party.balance)}'
                            : 'Hisaab saaf hai',
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 14),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    statCard('Bills', '${sales.length}', Icons.receipt_long),
                    statCard(
                      'Total Kharidari',
                      money(total),
                      Icons.payments_outlined,
                    ),
                    statCard(
                      'Aakhri Kharidari',
                      last == null ? '-' : fmtDate(last).split(' ').first,
                      Icons.event_outlined,
                      color: Colors.amber,
                    ),
                  ],
                ),
                SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: () => paymentDialog(context, party),
                      icon: Icon(Icons.payments_outlined),
                      label: Text('Payment'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PartyLedgerPage(party: party),
                        ),
                      ),
                      icon: Icon(Icons.menu_book_outlined),
                      label: Text('Poora Khata'),
                    ),
                    if (party.balance > 0)
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: reminder));
                          toast(
                            context,
                            'Reminder copy ho gaya - WhatsApp mein paste karein.',
                            ok: true,
                          );
                        },
                        icon: Icon(Icons.chat_outlined),
                        label: Text('Reminder'),
                      ),
                  ],
                ),
                SizedBox(height: 22),
                Text(
                  t('Purchase history', 'Kharidari ki tareekh'),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                if (sales.isEmpty)
                  box(
                    child: Center(
                      child: Text(
                        'Abhi koi kharidari nahi.',
                        style: TextStyle(color: muted),
                      ),
                    ),
                  )
                else
                  for (final x in sales)
                    Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: box(
                        pad: EdgeInsets.zero,
                        child: ListTile(
                          onTap: () => showReceipt(context, x),
                          title: Row(
                            children: [
                              Text(
                                x.invoice,
                                style: TextStyle(color: brandLight),
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  fmtDate(x.date),
                                  style: TextStyle(fontSize: 12, color: muted),
                                ),
                              ),
                              Text(
                                money(x.total),
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                x.lines.map((l) => itemLabel(l.p)).join(', '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: muted, fontSize: 12),
                              ),
                              if (saleImeiLine(x).isNotEmpty)
                                Text(
                                  saleImeiLine(x),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: muted, fontSize: 12),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                if (repairs.isNotEmpty) ...[
                  SizedBox(height: 22),
                  Text(
                    t('Repairs', 'Repairs'),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  for (final r in repairs)
                    Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: box(
                        pad: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Row(
                          children: [
                            Text(r.id, style: TextStyle(color: brandLight)),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${r.brand} ${r.model} - ${r.issue}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              r.status,
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
