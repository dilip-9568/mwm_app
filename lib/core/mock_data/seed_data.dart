// Static demo master data for CIT Mobile Warehouse.
//
// Everything here is fictional sample content. Company, supplier and
// customer names are invented and do not represent real SAP data.

import '../../shared/models/documents.dart';
import '../../shared/models/item.dart';
import '../../shared/models/label_printing.dart';
import '../../shared/models/location.dart';
import '../../shared/models/user.dart';
import '../scanner/barcode_parser.dart';

/// GS1 company prefix used for all demo GTINs / SSCCs.
const demoCompanyPrefix = '4012345';

String demoGtin(int itemRef) {
  final body = '$demoCompanyPrefix${itemRef.toString().padLeft(5, '0')}';
  return '$body${BarcodeParser.checkDigit(body)}';
}

String demoSscc(int serialRef) {
  final body = '3$demoCompanyPrefix${serialRef.toString().padLeft(9, '0')}';
  return '$body${BarcodeParser.checkDigit(body)}';
}

class SeedItem {
  const SeedItem(this.code, this.description, this.group, this.uom, this.baseQty,
      {this.management = ItemManagement.none, this.reorder = 0, this.shelfLife, this.price = 0, this.decimal = false});
  final String code;
  final String description;
  final String group;
  final String uom;
  final int baseQty;
  final ItemManagement management;
  final double reorder;
  final int? shelfLife;
  final double price;
  final bool decimal;
}

const _b = ItemManagement.batch;
const _s = ItemManagement.serial;

const seedItems = <SeedItem>[
  SeedItem('FAS-1001', 'Hex bolt M8×40 DIN 933 8.8 zinc', 'Fasteners', 'pcs', 1800, reorder: 1500, price: 0.09),
  SeedItem('FAS-1002', 'Hex nut M8 DIN 934 zinc', 'Fasteners', 'pcs', 2400, reorder: 2000, price: 0.03),
  SeedItem('FAS-1003', 'Washer A8.4 DIN 125 stainless', 'Fasteners', 'pcs', 3000, reorder: 2500, price: 0.02),
  SeedItem('FAS-1010', 'Socket cap screw M6×20 ISO 4762', 'Fasteners', 'pcs', 900, reorder: 1200, price: 0.07),
  SeedItem('BRG-2001', 'Deep groove ball bearing 6204-2RS', 'Bearings', 'pcs', 90, management: _b, reorder: 60, price: 4.80),
  SeedItem('BRG-2002', 'Tapered roller bearing 32008 X', 'Bearings', 'pcs', 30, management: _b, reorder: 24, price: 18.50),
  SeedItem('BRG-2010', 'Pillow block unit UCP 205', 'Bearings', 'pcs', 14, reorder: 12, price: 22.90),
  SeedItem('HYD-3001', 'Hydraulic hose 2SN DN10, 1 m', 'Hydraulics', 'pcs', 50, management: _b, reorder: 40, price: 14.20),
  SeedItem('HYD-3002', 'Hydraulic oil HLP 46, 20 l', 'Hydraulics', 'can', 14, management: _b, reorder: 10, shelfLife: 720, price: 74.00),
  SeedItem('HYD-3010', 'Gear pump 11 cm³ group 2', 'Hydraulics', 'pcs', 3, management: _s, reorder: 4, price: 289.00),
  SeedItem('PNE-3101', 'Pneumatic cylinder ISO 15552 Ø50×200', 'Pneumatics', 'pcs', 3, management: _s, reorder: 4, price: 168.00),
  SeedItem('PNE-3102', 'Push-in fitting 8 mm straight', 'Pneumatics', 'pcs', 420, reorder: 300, price: 1.15),
  SeedItem('ELE-4001', 'Terminal block 2.5 mm² grey', 'Electrical', 'pcs', 1400, reorder: 1000, price: 0.48),
  SeedItem('ELE-4002', 'Circuit breaker C16 1P', 'Electrical', 'pcs', 70, reorder: 50, price: 6.30),
  SeedItem('ELE-4005', 'Frequency inverter 2.2 kW 400 V', 'Electrical', 'pcs', 2, management: _s, reorder: 3, price: 412.00),
  SeedItem('ELE-4010', 'Control cable 7G1.5, 100 m drum', 'Electrical', 'drum', 5, management: _b, reorder: 4, price: 129.00),
  SeedItem('SEN-4101', 'Inductive proximity sensor M18 PNP', 'Sensors', 'pcs', 3, management: _s, reorder: 10, price: 39.90),
  SeedItem('SEN-4102', 'Photoelectric sensor 10–30 V DC', 'Sensors', 'pcs', 22, reorder: 15, price: 58.00),
  SeedItem('DRV-5001', 'Geared motor 0.75 kW i=20', 'Drives', 'pcs', 2, management: _s, reorder: 2, price: 534.00),
  SeedItem('DRV-5002', 'V-belt SPZ 1250', 'Drives', 'pcs', 44, reorder: 30, price: 7.40),
  SeedItem('PKG-6001', 'Euro pallet EPAL 1200×800', 'Packaging', 'pcs', 60, reorder: 40, price: 13.50),
  SeedItem('PKG-6002', 'Stretch film 23 µm, 500 mm', 'Packaging', 'roll', 26, management: _b, reorder: 20, price: 16.80),
  SeedItem('PKG-6003', 'Shipping carton 600×400×400', 'Packaging', 'pcs', 340, reorder: 200, price: 1.95),
  SeedItem('SAF-7001', 'Safety gloves cut level C, size 9', 'Safety', 'pair', 140, management: _b, reorder: 100, price: 5.60),
  SeedItem('SAF-7002', 'Safety glasses clear EN 166', 'Safety', 'pcs', 38, reorder: 50, price: 4.10),
  SeedItem('LUB-8001', 'Multipurpose grease EP2, 400 g', 'Lubricants', 'cart', 64, management: _b, reorder: 48, shelfLife: 540, price: 6.90),
  SeedItem('LUB-8002', 'Chain spray, 400 ml', 'Lubricants', 'can', 30, management: _b, reorder: 24, shelfLife: 900, price: 9.80),
  SeedItem('TOL-9001', 'Torque wrench 40–200 Nm', 'Tools', 'pcs', 2, management: _s, reorder: 2, price: 189.00),
  SeedItem('TOL-9002', 'Drill bit set HSS 1–10 mm', 'Tools', 'set', 8, reorder: 5, price: 42.00),
  SeedItem('TOL-9003', 'Digital caliper 150 mm', 'Tools', 'pcs', 3, management: _s, reorder: 3, price: 64.00),
];

/// Ink items in the style of the legacy terminal's scan rows: the SAP code
/// is the label's AI 240 identifier plus its AI 91 container, e.g.
/// `41UGB5000M-0132` + `L` → `41UGB5000M-0132-L`. Seeded after every other
/// item so existing GTINs and stock stay unchanged.
const seedContainerItems = <SeedItem>[
  SeedItem('41UGB5000M-0132-L', 'NEWV PACK EB MGA YELLOW (2.5)', 'Inks', 'kg', 0, management: _b, reorder: 20, price: 9.80, decimal: true, shelfLife: 730),
  SeedItem('41UGB5000M-0132-S', 'NEWV PACK EB MGA YELLOW (1.0)', 'Inks', 'kg', 0, management: _b, reorder: 10, price: 11.20, decimal: true, shelfLife: 730),
  SeedItem('41UGB5100M-0133-L', 'NEWV PACK EB MGA MAGENTA (2.5)', 'Inks', 'kg', 0, management: _b, reorder: 20, price: 10.40, decimal: true, shelfLife: 730),
  SeedItem('41UGB5200M-0134-L', 'NEWV PACK EB MGA CYAN (2.5)', 'Inks', 'kg', 0, management: _b, reorder: 20, price: 10.10, decimal: true, shelfLife: 730),
  SeedItem('41UGB5300M-0135-L', 'NEWV PACK EB MGA BLACK (2.5)', 'Inks', 'kg', 0, management: _b, reorder: 20, price: 8.90, decimal: true, shelfLife: 730),
  // SAP label add-on example: item code without container suffix.
  SeedItem('49UEL5010-0132', 'NewV set LED Dense Black (2.5)', 'Inks', 'kg', 0, management: _b, reorder: 10, price: 10.55, decimal: true, shelfLife: 730),
];

/// Legacy-style ink bins in warehouse 01 (`MGS9099` …).
const seedInkBins = ['MGS9099', 'MGS9100', 'MGS9101', 'MGS9102', 'MGS9103', 'MGS9104'];

/// Ink stock: (item, bin, kg, batch, days since receipt).
const seedInkStock = <(String, String, double, String, int)>[
  ('41UGB5000M-0132-L', 'MGS9099', 25, '150923-01', 40),
  ('41UGB5000M-0132-L', 'MGS9099', 15, '230124-02', 12),
  ('41UGB5000M-0132-S', 'MGS9100', 12, '230124-03', 12),
  ('41UGB5100M-0133-L', 'MGS9101', 30, '110923-04', 45),
  ('41UGB5100M-0133-L', 'MGS9102', 10, '020224-01', 6),
  ('41UGB5200M-0134-L', 'MGS9102', 20, '180923-02', 38),
  ('41UGB5300M-0135-L', 'MGS9103', 35, '250923-05', 31),
  ('49UEL5010-0132', 'MGS9104', 12.5, '281024-01', 15),
  ('49UEL5010-0132', 'MGS9104', 7.5, '030225-02', 4),
];

/// Identifiers whose container is not part of the item code (legacy
/// `Info_GetIdentifiersNoContainer`): `(240)PKG-6002(91)R` → `PKG-6002`.
const seedNoContainerPrefixes = <String>['PKG-'];

/// Generated fastener range so the stock list has a realistic volume.
List<SeedItem> generatedFasteners() {
  const sizes = ['M5', 'M6', 'M8', 'M10', 'M12', 'M16'];
  const lengths = [16, 20, 25, 30, 40, 50, 60, 80];
  final out = <SeedItem>[];
  for (final size in sizes) {
    final sizeCode = size.substring(1).padLeft(2, '0');
    for (final length in lengths) {
      out.add(SeedItem(
        'FAS-B$sizeCode${length.toString().padLeft(3, '0')}',
        'Hex bolt $size×$length DIN 933 8.8 zinc',
        'Fasteners',
        'pcs',
        600 + (length * 7) % 900,
        reorder: 400,
        price: 0.05 + length / 1000,
      ));
    }
    out.add(SeedItem('FAS-N$sizeCode', 'Hex nut $size DIN 934 zinc', 'Fasteners', 'pcs', 1500, reorder: 1000, price: 0.02));
    out.add(SeedItem('FAS-W$sizeCode', 'Washer ${size.substring(1)} DIN 125 zinc', 'Fasteners', 'pcs', 2200, reorder: 1500, price: 0.01));
  }
  return out;
}

const seedWarehouses = <Warehouse>[
  Warehouse(code: '01', name: 'Main Warehouse', city: 'Hamburg', country: 'DE', defaultBin: '01-RECV'),
  Warehouse(code: '02', name: 'Distribution Center', city: 'Budapest', country: 'HU', defaultBin: '02-RECV'),
  // No default bin: scanning "03" on a scan page shows the legacy error.
  Warehouse(code: '03', name: 'Quality Inspection', city: 'Hamburg', country: 'DE'),
  Warehouse(code: '04', name: 'Production Supply', city: 'Győr', country: 'HU', defaultBin: '04-RECV'),
];

/// Bin layout per warehouse: zones × racks × levels.
const seedBinLayout = <String, ({List<String> zones, int racks, int levels})>{
  '01': (zones: ['A', 'B', 'C'], racks: 4, levels: 3),
  '02': (zones: ['A', 'B'], racks: 4, levels: 3),
  '03': (zones: ['Q'], racks: 3, levels: 2),
  '04': (zones: ['P'], racks: 4, levels: 2),
};

const seedVendors = <BusinessPartner>[
  BusinessPartner(cardCode: 'V10010', name: 'Nordwerk Fasteners GmbH', city: 'Bremen'),
  BusinessPartner(cardCode: 'V10020', name: 'Kugellager Schmidt AG', city: 'Schweinfurt'),
  BusinessPartner(cardCode: 'V10030', name: 'Hydrotec Systems GmbH', city: 'Lohr am Main'),
  BusinessPartner(cardCode: 'V10040', name: 'Pneumatik Rhein KG', city: 'Koblenz'),
  BusinessPartner(cardCode: 'V10050', name: 'Elektra Components Kft.', city: 'Székesfehérvár'),
  BusinessPartner(cardCode: 'V10060', name: 'Pannon Packaging Kft.', city: 'Budapest'),
];

const seedCustomers = <BusinessPartner>[
  BusinessPartner(cardCode: 'C20010', name: 'Alpenland Maschinenbau GmbH', city: 'München'),
  BusinessPartner(cardCode: 'C20020', name: 'Danube Automotive Kft.', city: 'Győr'),
  BusinessPartner(cardCode: 'C20030', name: 'Hansa Fördertechnik GmbH', city: 'Bremen'),
  BusinessPartner(cardCode: 'C20040', name: 'Tisza Food Processing Zrt.', city: 'Szeged'),
  BusinessPartner(cardCode: 'C20050', name: 'Rheintal Anlagenbau AG', city: 'Köln'),
];

const seedCompanies = <Company>[
  Company(dbName: 'SBO_CIT_DEMO_DE', name: 'CIT Demo GmbH', country: 'DE'),
  Company(dbName: 'SBO_CIT_DEMO_HU', name: 'CIT Hungária Kft.', country: 'HU'),
  Company(dbName: 'SBO_CIT_TRAINING', name: 'CIT Training Company', country: 'DE'),
];

/// Demo users. Passwords are sample values for the offline demo only.
const seedUsers = <({String username, String password, UserProfile profile})>[
  (
    username: 'demo',
    password: 'demo',
    profile: UserProfile(
      userCode: 'demo',
      displayName: 'Lukas Weber',
      role: 'Warehouse Lead',
      defaultWarehouse: '01',
      shiftName: 'Early shift',
      shiftStart: 6 * 60,
      shiftEnd: 14 * 60,
    ),
  ),
  (
    username: 'anagy',
    password: 'demo',
    profile: UserProfile(
      userCode: 'anagy',
      displayName: 'Anna Nagy',
      role: 'Picker',
      defaultWarehouse: '02',
      shiftName: 'Late shift',
      shiftStart: 14 * 60,
      shiftEnd: 22 * 60,
    ),
  ),
];

/// Network label printers (fictional addresses).
const seedPrinters = <LabelPrinter>[
  LabelPrinter(id: 'PRN-01-GI', name: 'Goods-in labels', model: 'Zebra ZT411', warehouseCode: '01', address: '10.20.1.51:9100', labelSize: '100 × 50 mm'),
  LabelPrinter(id: 'PRN-01-MX', name: 'Ink mixing room', model: 'Zebra ZD421', warehouseCode: '01', address: '10.20.1.58:9100', labelSize: '100 × 50 mm'),
  LabelPrinter(id: 'PRN-02-DP', name: 'Dispatch', model: 'Zebra ZT231', warehouseCode: '02', address: '10.30.4.12:9100', labelSize: '100 × 150 mm'),
  LabelPrinter(id: 'PRN-03-QA', name: 'Quality lab', model: 'Zebra ZD421', warehouseCode: '03', address: '10.20.2.20:9100', labelSize: '100 × 50 mm', online: false),
];

const sapServers = <String>['SAPB1-HANA-PROD', 'SAPB1-HANA-QA', 'SAPB1-SQL-TEST'];
