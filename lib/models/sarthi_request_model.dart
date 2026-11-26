import "../core/coverage_zones.dart";
import "enums.dart";

/// Firestore doc: /requests/{id}
///
/// A request is published as `open`, Sarthis express interest, and whoever
/// raised it picks. Nothing is offered automatically and nothing times out
/// on a Sarthi. The only clock is the request's own date, after which an
/// unfilled request becomes `unmet`.
class SarthiRequest {
  final String id;

  /// Who raised the request. For an institution request this is the
  /// institution admin's uid and [institutionId] says which institution.
  final String requesterId;
  final RequestOrigin origin;

  /// The institution this request belongs to, if any: set on every
  /// institution-raised request and on an individual request whose requester
  /// is affiliated. Denormalized at submit time so dashboards can scope by it
  /// without walking user documents.
  final String? institutionId;

  /// Display name of the institution, set only on institution-raised requests
  /// so the Sarthi board can show it.
  final String? institutionName;

  final SupportType supportType;
  final DateTime datetime;
  final CoverageZone coverageZone;
  final RequestStatus status;

  /// How many Sarthis are needed. Always 1 for an individual request.
  final int slotsNeeded;

  /// Sarthis the requester has picked. The request becomes `confirmed` once
  /// this reaches [slotsNeeded].
  final List<String> selectedProviderIds;

  /// Sarthis who have said they are willing and have not yet been picked or
  /// passed over. Written only by the expressInterest, withdrawInterest and
  /// selectSarthi Cloud Functions.
  final List<String> interestedProviderIds;

  /// Institution requests only: whether the general Sarthi pool can see the
  /// request or only Sarthis affiliated with [institutionId].
  final PoolScope poolScope;

  /// Optional context from an institution ("NSS volunteers for the
  /// semester exams, Block C"). Shown on the board.
  final String? note;

  /// Sarthis who were picked and then withdrew, so they are never shown this
  /// request again.
  final List<String> excludedProviderIds;

  /// Flag-for-review state, set by the reportThread Cloud Function. The
  /// institution admin's review fields follow.
  final ReportStatus reportStatus;
  final String? reportedByUserId;
  final DateTime? reportedAt;
  final String? reportReason;
  final ReportOutcome? reportOutcome;
  final String? reportReviewedByUserId;
  final DateTime? reportReviewedAt;

  /// Not written by any code path yet because [RequestStatus.completed] is
  /// reserved. It is here so the 48 hour read-only lock on the thread has a
  /// timestamp to measure from once completion is implemented.
  final DateTime? completedAt;

  const SarthiRequest({
    required this.id,
    required this.requesterId,
    required this.supportType,
    required this.datetime,
    required this.coverageZone,
    required this.status,
    this.origin = RequestOrigin.individual,
    this.institutionId,
    this.institutionName,
    this.slotsNeeded = 1,
    this.selectedProviderIds = const [],
    this.interestedProviderIds = const [],
    this.poolScope = PoolScope.open,
    this.note,
    this.excludedProviderIds = const [],
    this.reportStatus = ReportStatus.none,
    this.reportedByUserId,
    this.reportedAt,
    this.reportReason,
    this.reportOutcome,
    this.reportReviewedByUserId,
    this.reportReviewedAt,
    this.completedAt,
  });

  bool get isInstitutionRaised => origin == RequestOrigin.institution;

  /// True when more than one Sarthi is needed. The thread is then a group
  /// thread and the UI shows sender names.
  bool get isGroup => slotsNeeded > 1;

  int get slotsFilled => selectedProviderIds.length;

  int get slotsRemaining {
    final remaining = slotsNeeded - selectedProviderIds.length;
    return remaining < 0 ? 0 : remaining;
  }

  int get interestCount => interestedProviderIds.length;

  /// The first picked Sarthi. For an individual request (one slot) this is
  /// simply the Sarthi.
  String? get primaryProviderId =>
      selectedProviderIds.isEmpty ? null : selectedProviderIds.first;

  /// Requester or any picked Sarthi.
  bool isParticipant(String uid) =>
      uid == requesterId || selectedProviderIds.contains(uid);

  /// A thread is open for reading and writing until completion and locked
  /// read-only 48 hours afterwards. Until completion it is always writable.
  bool isThreadLocked({DateTime? now}) {
    if (completedAt == null) return false;
    final effectiveNow = now ?? DateTime.now();
    return effectiveNow.difference(completedAt!) > const Duration(hours: 48);
  }

  /// Fields owned by Cloud Functions (reports, selection, interest) are
  /// deliberately not copyWith parameters, apart from status, so client code
  /// cannot build a modified copy of them. They are forwarded from `this` so
  /// copying for an unrelated change does not reset them.
  SarthiRequest copyWith({RequestStatus? status}) => SarthiRequest(
        id: id,
        requesterId: requesterId,
        origin: origin,
        institutionId: institutionId,
        institutionName: institutionName,
        supportType: supportType,
        datetime: datetime,
        coverageZone: coverageZone,
        status: status ?? this.status,
        slotsNeeded: slotsNeeded,
        selectedProviderIds: selectedProviderIds,
        interestedProviderIds: interestedProviderIds,
        poolScope: poolScope,
        note: note,
        excludedProviderIds: excludedProviderIds,
        reportStatus: reportStatus,
        reportedByUserId: reportedByUserId,
        reportedAt: reportedAt,
        reportReason: reportReason,
        reportOutcome: reportOutcome,
        reportReviewedByUserId: reportReviewedByUserId,
        reportReviewedAt: reportReviewedAt,
        completedAt: completedAt,
      );

  Map<String, dynamic> toMap() => {
        "requesterId": requesterId,
        "origin": origin.wireValue,
        "institutionId": institutionId,
        "institutionName": institutionName,
        "supportType": supportType.wireValue,
        "datetime": datetime.toIso8601String(),
        "coverageZone": coverageZone.wireValue,
        "status": status.wireValue,
        "slotsNeeded": slotsNeeded,
        "selectedProviderIds": selectedProviderIds,
        "interestedProviderIds": interestedProviderIds,
        "poolScope": poolScope.wireValue,
        "note": note,
        "excludedProviderIds": excludedProviderIds,
        "reportStatus": reportStatus.wireValue,
        "reportedByUserId": reportedByUserId,
        "reportedAt": reportedAt?.toIso8601String(),
        "reportReason": reportReason,
        "reportOutcome": reportOutcome?.wireValue,
        "reportReviewedByUserId": reportReviewedByUserId,
        "reportReviewedAt": reportReviewedAt?.toIso8601String(),
        "completedAt": completedAt?.toIso8601String(),
      };

  factory SarthiRequest.fromMap(String id, Map<String, dynamic> map) {
    // Requests written before the browse-and-suggest model carry a single
    // matchedProviderId. Treat it as a one-slot selection so the thread and
    // "your Sarthi" screens keep working.
    final legacyMatched = map["matchedProviderId"] as String?;
    var selected = List<String>.from(
      (map["selectedProviderIds"] as List?) ?? const [],
    );
    if (selected.isEmpty && legacyMatched != null) {
      selected = [legacyMatched];
    }

    return SarthiRequest(
      id: id,
      requesterId: map["requesterId"] as String,
      origin: RequestOriginFirestore.fromWire(map["origin"] as String?),
      institutionId: map["institutionId"] as String?,
      institutionName: map["institutionName"] as String?,
      supportType: SupportTypeFirestore.fromWire(map["supportType"] as String),
      datetime: DateTime.parse(map["datetime"] as String),
      coverageZone: CoverageZoneDisplay.fromWire(map["coverageZone"] as String),
      status: RequestStatusFirestore.fromWire(map["status"] as String),
      slotsNeeded: (map["slotsNeeded"] as num?)?.toInt() ?? 1,
      selectedProviderIds: selected,
      interestedProviderIds: List<String>.from(
        (map["interestedProviderIds"] as List?) ?? const [],
      ),
      poolScope: PoolScopeFirestore.fromWire(map["poolScope"] as String?),
      note: map["note"] as String?,
      excludedProviderIds: List<String>.from(
        (map["excludedProviderIds"] as List?) ?? const [],
      ),
      reportStatus: map["reportStatus"] == null
          ? ReportStatus.none
          : ReportStatusFirestore.fromWire(map["reportStatus"] as String),
      reportedByUserId: map["reportedByUserId"] as String?,
      reportedAt: map["reportedAt"] == null
          ? null
          : DateTime.parse(map["reportedAt"] as String),
      reportReason: map["reportReason"] as String?,
      reportOutcome: map["reportOutcome"] == null
          ? null
          : ReportOutcomeFirestore.fromWire(map["reportOutcome"] as String),
      reportReviewedByUserId: map["reportReviewedByUserId"] as String?,
      reportReviewedAt: map["reportReviewedAt"] == null
          ? null
          : DateTime.parse(map["reportReviewedAt"] as String),
      completedAt: map["completedAt"] == null
          ? null
          : DateTime.parse(map["completedAt"] as String),
    );
  }
}
