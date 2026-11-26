/// Predefined coverage zones. A SarthiRequest.coverageZone matches a provider
/// when the zone is in that provider's coverageZones list. This is a flat
/// enum of named localities, not free text and not a lat/long radius, so no
/// distance calculation is involved.
///
/// This file has no Flutter imports because the pure-Dart matching engine, the
/// client UI and the Cloud Function port all share the list.
///
/// The starting set covers Delhi NCR broadly. To add a zone, append it to the
/// enum; every consumer reads through [CoverageZone.values].
library;

enum CoverageZone {
  duNorthCampus,
  duSouthCampus,
  connaughtPlace,
  karolBagh,
  dwarka,
  rohini,
  pitampura,
  saket,
  laxmiNagar,
  mayurVihar,
  noidaSector62,
  noidaSector18,
  greaterNoida,
  gurugramCyberCity,
  gurugramSector29,
  faridabad,
  ghaziabad,
  vasantKunj,
  janakpuri,
  rajouriGarden,
}

extension CoverageZoneDisplay on CoverageZone {
  String get wireValue => name;

  String get displayLabel => switch (this) {
        CoverageZone.duNorthCampus => "DU North Campus",
        CoverageZone.duSouthCampus => "DU South Campus",
        CoverageZone.connaughtPlace => "Connaught Place",
        CoverageZone.karolBagh => "Karol Bagh",
        CoverageZone.dwarka => "Dwarka",
        CoverageZone.rohini => "Rohini",
        CoverageZone.pitampura => "Pitampura",
        CoverageZone.saket => "Saket",
        CoverageZone.laxmiNagar => "Laxmi Nagar",
        CoverageZone.mayurVihar => "Mayur Vihar",
        CoverageZone.noidaSector62 => "Noida Sector 62",
        CoverageZone.noidaSector18 => "Noida Sector 18",
        CoverageZone.greaterNoida => "Greater Noida",
        CoverageZone.gurugramCyberCity => "Gurugram, Cyber City",
        CoverageZone.gurugramSector29 => "Gurugram, Sector 29",
        CoverageZone.faridabad => "Faridabad",
        CoverageZone.ghaziabad => "Ghaziabad",
        CoverageZone.vasantKunj => "Vasant Kunj",
        CoverageZone.janakpuri => "Janakpuri",
        CoverageZone.rajouriGarden => "Rajouri Garden",
      };

  static CoverageZone fromWire(String value) => CoverageZone.values.firstWhere(
        (z) => z.name == value,
        orElse: () =>
            throw ArgumentError("Unknown CoverageZone wire value: $value"),
      );

  /// Keywords the rule-based transcript extractor looks for, matched as
  /// case-insensitive substrings.
  List<String> get keywords => switch (this) {
        CoverageZone.duNorthCampus => const ["du north", "north campus"],
        CoverageZone.duSouthCampus => const ["du south", "south campus"],
        CoverageZone.connaughtPlace => const ["connaught place", "cp"],
        CoverageZone.karolBagh => const ["karol bagh"],
        CoverageZone.dwarka => const ["dwarka"],
        CoverageZone.rohini => const ["rohini"],
        CoverageZone.pitampura => const ["pitampura"],
        CoverageZone.saket => const ["saket"],
        CoverageZone.laxmiNagar => const ["laxmi nagar"],
        CoverageZone.mayurVihar => const ["mayur vihar"],
        CoverageZone.noidaSector62 => const ["noida sector 62", "sector 62"],
        CoverageZone.noidaSector18 => const ["noida sector 18", "sector 18"],
        CoverageZone.greaterNoida => const ["greater noida"],
        CoverageZone.gurugramCyberCity => const [
            "cyber city",
            "gurugram cyber city",
            "gurgaon cyber city",
          ],
        CoverageZone.gurugramSector29 => const [
            "sector 29",
            "gurugram sector 29",
            "gurgaon sector 29",
          ],
        CoverageZone.faridabad => const ["faridabad"],
        CoverageZone.ghaziabad => const ["ghaziabad"],
        CoverageZone.vasantKunj => const ["vasant kunj"],
        CoverageZone.janakpuri => const ["janakpuri"],
        CoverageZone.rajouriGarden => const ["rajouri garden"],
      };
}
