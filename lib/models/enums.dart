/// Enums shared by the data model, the matching engine and the UI.
///
/// This file has no Flutter imports so the pure-Dart matching engine can
/// depend on it.
library;

enum UserRole { requester, sarthi, institutionAdmin, superAdmin }

extension UserRoleFirestore on UserRole {
  String get wireValue => switch (this) {
        UserRole.requester => "requester",
        UserRole.sarthi => "sarthi",
        UserRole.institutionAdmin => "institution_admin",
        UserRole.superAdmin => "super_admin",
      };

  static UserRole fromWire(String value) => switch (value) {
        "requester" => UserRole.requester,
        "sarthi" => UserRole.sarthi,
        "institution_admin" => UserRole.institutionAdmin,
        "super_admin" => UserRole.superAdmin,
        _ => throw ArgumentError("Unknown UserRole wire value: $value"),
      };
}

/// Account-level verification. Separate from [SarthiProvider.verificationTier],
/// which controls whether a Sarthi can be matched, not whether they can log in.
enum VerificationStatus { active, pendingVerification, rejected }

extension VerificationStatusFirestore on VerificationStatus {
  String get wireValue => switch (this) {
        VerificationStatus.active => "active",
        VerificationStatus.pendingVerification => "pending_verification",
        VerificationStatus.rejected => "rejected",
      };

  static VerificationStatus fromWire(String value) => switch (value) {
        "active" => VerificationStatus.active,
        "pending_verification" => VerificationStatus.pendingVerification,
        "rejected" => VerificationStatus.rejected,
        _ => throw ArgumentError(
            "Unknown VerificationStatus wire value: $value",
          ),
      };
}

/// How a Sarthi has been vouched for. The tier feeds ranking and labels and,
/// when the verification gate is active, decides whether a newer unverified
/// Sarthi can see the board.
enum VerificationTier { unverified, verifiedByInstitution, verifiedByAshray }

extension VerificationTierFirestore on VerificationTier {
  String get wireValue => switch (this) {
        VerificationTier.unverified => "unverified",
        VerificationTier.verifiedByInstitution => "verified_by_institution",
        VerificationTier.verifiedByAshray => "verified_by_ashray",
      };

  static VerificationTier fromWire(String value) => switch (value) {
        "unverified" => VerificationTier.unverified,
        "verified_by_institution" => VerificationTier.verifiedByInstitution,
        "verified_by_ashray" => VerificationTier.verifiedByAshray,
        _ => throw ArgumentError(
            "Unknown VerificationTier wire value: $value",
          ),
      };
}

/// The skill tiers a Sarthi can be verified in. Each support type belongs to
/// one tier (see [SupportTypeFirestore.requiredTier]) and verification is
/// granted per tier, so a Sarthi can be vouched for as a notetaker without
/// being vouched for as a sign-language interpreter.
enum SkillTier { transcription, interpretation, facilitation }

extension SkillTierFirestore on SkillTier {
  String get wireValue => switch (this) {
        SkillTier.transcription => "transcription",
        SkillTier.interpretation => "interpretation",
        SkillTier.facilitation => "facilitation",
      };

  String get displayLabel => switch (this) {
        SkillTier.transcription => "Transcription",
        SkillTier.interpretation => "Interpretation",
        SkillTier.facilitation => "Facilitation",
      };

  /// Short description shown under the tier heading at signup and on the
  /// profile screen.
  String get description => switch (this) {
        SkillTier.transcription =>
          "Writing for someone else: exam scribes and notetakers.",
        SkillTier.interpretation =>
          "Sign language and other live interpretation.",
        SkillTier.facilitation =>
          "Reading assistants, companions, and exam support for "
              "intellectual, learning, or autism-related needs.",
      };

  static SkillTier fromWire(String value) => switch (value) {
        "transcription" => SkillTier.transcription,
        "interpretation" => SkillTier.interpretation,
        "facilitation" => SkillTier.facilitation,
        _ => throw ArgumentError("Unknown SkillTier wire value: $value"),
      };
}

enum SupportType {
  scribe,
  readingAssistant,
  interpreter,
  notetaker,
  companion,
  equipment,
}

extension SupportTypeFirestore on SupportType {
  String get wireValue => switch (this) {
        SupportType.scribe => "scribe",
        SupportType.readingAssistant => "reading_assistant",
        SupportType.interpreter => "interpreter",
        SupportType.notetaker => "notetaker",
        SupportType.companion => "companion",
        SupportType.equipment => "equipment",
      };

  /// Plain-language label shown to requesters, e.g. "A scribe".
  String get displayLabel => switch (this) {
        SupportType.scribe => "A scribe",
        SupportType.readingAssistant => "A reading assistant",
        SupportType.interpreter => "An interpreter",
        SupportType.notetaker => "A notetaker",
        SupportType.companion => "A companion",
        SupportType.equipment => "Assistive equipment",
      };

  /// Label shown to a Sarthi describing what they offer, e.g. "Scribe".
  String get shortLabel => switch (this) {
        SupportType.scribe => "Scribe",
        SupportType.readingAssistant => "Reading assistant",
        SupportType.interpreter => "Interpreter",
        SupportType.notetaker => "Notetaker",
        SupportType.companion => "Companion",
        SupportType.equipment => "Equipment",
      };

  /// The skill tier a Sarthi must offer to provide this support. Null when no
  /// tier applies: lending equipment is logistics, not a skill that needs
  /// separate verification.
  SkillTier? get requiredTier => switch (this) {
        SupportType.scribe => SkillTier.transcription,
        SupportType.notetaker => SkillTier.transcription,
        SupportType.interpreter => SkillTier.interpretation,
        SupportType.readingAssistant => SkillTier.facilitation,
        SupportType.companion => SkillTier.facilitation,
        SupportType.equipment => null,
      };

  static SupportType fromWire(String value) => switch (value) {
        "scribe" => SupportType.scribe,
        "reading_assistant" => SupportType.readingAssistant,
        "interpreter" => SupportType.interpreter,
        "notetaker" => SupportType.notetaker,
        "companion" => SupportType.companion,
        "equipment" => SupportType.equipment,
        _ => throw ArgumentError("Unknown SupportType wire value: $value"),
      };

  /// Keywords the rule-based field extractor looks for in a transcript. They
  /// live here so the extractor and the enum cannot drift apart.
  List<String> get keywords => switch (this) {
        SupportType.scribe => const ["scribe", "writer"],
        SupportType.readingAssistant => const [
            "reading assistant",
            "reader",
            "read out",
            "read aloud",
          ],
        SupportType.interpreter => const [
            "interpreter",
            "sign language",
            "isl",
            "signing",
          ],
        SupportType.notetaker => const ["notetaker", "note taker", "notes"],
        SupportType.companion => const [
            "companion",
            "escort",
            "accompany",
            "come with me",
          ],
        SupportType.equipment => const [
            "equipment",
            "assistive device",
            "device",
          ],
      };
}

/// Who raised a request. An individual request comes from a requester for
/// themselves. An institution request comes from an institution admin on
/// behalf of the institution and may need several volunteers.
enum RequestOrigin { individual, institution }

extension RequestOriginFirestore on RequestOrigin {
  String get wireValue => switch (this) {
        RequestOrigin.individual => "individual",
        RequestOrigin.institution => "institution",
      };

  static RequestOrigin fromWire(String? value) => switch (value) {
        "institution" => RequestOrigin.institution,
        _ => RequestOrigin.individual, // also covers missing values on older documents
      };
}

/// Who may see and respond to a request on the Sarthi board. Only relevant
/// to institution requests: [institutionOnly] limits the entry to Sarthis
/// affiliated with that institution, while [open] also offers it to the
/// general pool. Individual requests are always open.
enum PoolScope { open, institutionOnly }

extension PoolScopeFirestore on PoolScope {
  String get wireValue => switch (this) {
        PoolScope.open => "open",
        PoolScope.institutionOnly => "institution_only",
      };

  static PoolScope fromWire(String? value) => switch (value) {
        "institution_only" => PoolScope.institutionOnly,
        _ => PoolScope.open,
      };
}

/// How well an open request suits a particular Sarthi. Used to sort the
/// board and to rank interested Sarthis. It is a suggestion, not a gate,
/// except for [unlikely], which means the request needs something the
/// Sarthi does not offer.
enum FitLevel { strong, possible, unlikely }

extension FitLevelFirestore on FitLevel {
  String get wireValue => switch (this) {
        FitLevel.strong => "strong",
        FitLevel.possible => "possible",
        FitLevel.unlikely => "unlikely",
      };

  static FitLevel fromWire(String value) => switch (value) {
        "strong" => FitLevel.strong,
        "possible" => FitLevel.possible,
        "unlikely" => FitLevel.unlikely,
        _ => throw ArgumentError("Unknown FitLevel wire value: $value"),
      };
}

/// Whether the request time falls inside a Sarthi's availability. [unset]
/// means no availability has been entered yet. It is treated as unknown
/// rather than unavailable, otherwise a new Sarthi would match nothing.
enum AvailabilityFit { covered, outside, unset }

extension AvailabilityFitFirestore on AvailabilityFit {
  String get wireValue => switch (this) {
        AvailabilityFit.covered => "covered",
        AvailabilityFit.outside => "outside",
        AvailabilityFit.unset => "unset",
      };

  static AvailabilityFit fromWire(String value) => switch (value) {
        "covered" => AvailabilityFit.covered,
        "outside" => AvailabilityFit.outside,
        "unset" => AvailabilityFit.unset,
        _ => throw ArgumentError("Unknown AvailabilityFit wire value: $value"),
      };
}

/// Lifecycle of a [SarthiRequest].
///
///  * open: published to the Sarthi board. Sarthis can express interest and
///    the requester (or institution) picks. A multi-volunteer institution
///    request stays open until every slot is filled.
///  * confirmed: every slot has a picked Sarthi.
///  * completed: reserved, nothing writes this state yet.
///  * unmet: the request time passed while it was still open.
///  * cancelled: withdrawn by whoever raised it.
///
/// [fromWire] maps the older pending_match, pending_confirmation and
/// reassigning values to [open] so existing documents still load.
enum RequestStatus { open, confirmed, completed, unmet, cancelled }

extension RequestStatusFirestore on RequestStatus {
  String get wireValue => switch (this) {
        RequestStatus.open => "open",
        RequestStatus.confirmed => "confirmed",
        RequestStatus.completed => "completed",
        RequestStatus.unmet => "unmet",
        RequestStatus.cancelled => "cancelled",
      };

  static RequestStatus fromWire(String value) => switch (value) {
        "open" => RequestStatus.open,
        "pending_match" => RequestStatus.open,
        "pending_confirmation" => RequestStatus.open,
        "reassigning" => RequestStatus.open,
        "confirmed" => RequestStatus.confirmed,
        "completed" => RequestStatus.completed,
        "unmet" => RequestStatus.unmet,
        "cancelled" => RequestStatus.cancelled,
        _ => throw ArgumentError("Unknown RequestStatus wire value: $value"),
      };
}

enum ReportStatus { none, reported, reviewed }

extension ReportStatusFirestore on ReportStatus {
  String get wireValue => switch (this) {
        ReportStatus.none => "none",
        ReportStatus.reported => "reported",
        ReportStatus.reviewed => "reviewed",
      };

  static ReportStatus fromWire(String value) => switch (value) {
        "none" => ReportStatus.none,
        "reported" => ReportStatus.reported,
        "reviewed" => ReportStatus.reviewed,
        _ => throw ArgumentError("Unknown ReportStatus wire value: $value"),
      };
}

/// Where the escalation record for a confirmed match is routed: the
/// institution admin when the requester is affiliated, otherwise a super
/// admin.
enum EscalationTarget { institutionAdmin, superAdmin }

extension EscalationTargetFirestore on EscalationTarget {
  String get wireValue => switch (this) {
        EscalationTarget.institutionAdmin => "institution_admin",
        EscalationTarget.superAdmin => "super_admin",
      };

  static EscalationTarget fromWire(String value) => switch (value) {
        "institution_admin" => EscalationTarget.institutionAdmin,
        "super_admin" => EscalationTarget.superAdmin,
        _ => throw ArgumentError("Unknown EscalationTarget wire value: $value"),
      };
}

/// Outcome of an institution admin reviewing a reported thread. Kept as an
/// enum because the review is a plain approve or dismiss action.
enum ReportOutcome { approved, dismissed }

extension ReportOutcomeFirestore on ReportOutcome {
  String get wireValue => switch (this) {
        ReportOutcome.approved => "approved",
        ReportOutcome.dismissed => "dismissed",
      };

  static ReportOutcome fromWire(String value) => switch (value) {
        "approved" => ReportOutcome.approved,
        "dismissed" => ReportOutcome.dismissed,
        _ => throw ArgumentError("Unknown ReportOutcome wire value: $value"),
      };
}
