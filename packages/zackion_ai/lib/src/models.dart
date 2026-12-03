import 'text.dart';

/// Who wrote a chat message.
enum ZackionRole {
  /// The app user (the visitor).
  user,

  /// The AI, or a team member during a live hand-off ([ZackionMessage.human]).
  assistant,
}

/// One message in the conversation.
class ZackionMessage {
  /// Creates a message.
  const ZackionMessage(
      {required this.role,
      required this.content,
      this.human = false,
      this.error = false});

  /// Who wrote it.
  final ZackionRole role;

  /// Raw text (may contain `[[BOOKING]]` / `[[HANDOFF]]` from the AI).
  final String content;

  /// Written by a team member (live hand-off), not the AI.
  final bool human;

  /// A local error notice ("Sorry, I encountered an error…").
  final bool error;

  /// Whether this is the visitor's message.
  bool get isUser => role == ZackionRole.user;

  /// The AI asked to show the booking form under this message.
  bool get opensBooking => !isUser && content.contains(bookingToken);

  /// The AI asked to bring in a person.
  bool get asksHandoff => !isUser && content.contains(handoffToken);

  /// Text to display (control tokens removed).
  String get displayText => isUser ? content : stripTokens(content);

  /// Returns a copy with new [content].
  ZackionMessage withContent(String content, {bool? error}) => ZackionMessage(
      role: role, content: content, human: human, error: error ?? this.error);

  /// For local persistence.
  Map<String, dynamic> toJson() =>
      {'role': role.name, 'content': content, if (human) 'human': true};

  /// From local persistence.
  factory ZackionMessage.fromJson(Map<String, dynamic> j) => ZackionMessage(
        role: j['role'] == 'user' ? ZackionRole.user : ZackionRole.assistant,
        content: '${j['content'] ?? ''}',
        human: j['human'] == true,
      );
}

/// Live hand-off state of the conversation.
enum ZackionHandoffStatus {
  /// The AI is answering.
  none,

  /// Waiting for a team member to reply.
  requested,

  /// A team member is in the chat.
  active;

  /// Parses the API value (`none` / `requested` / `active`).
  static ZackionHandoffStatus parse(Object? v) => switch (v) {
        'requested' => requested,
        'active' => active,
        _ => none,
      };
}

/// A progress update while the AI writes its reply.
class ZackionReplyUpdate {
  /// Creates an update.
  const ZackionReplyUpdate(
      {this.text, this.conversationId, this.handoff, this.done = false});

  /// The reply so far (whole text, not a delta). Null if unchanged.
  final String? text;

  /// The server's conversation id, once known.
  final String? conversationId;

  /// Set when a team member is handling the chat: the message was passed on and
  /// no AI reply follows.
  final ZackionHandoffStatus? handoff;

  /// Last update for this message.
  final bool done;
}

/// Result of asking for a person.
class ZackionHandoffResult {
  /// Creates a result.
  const ZackionHandoffResult(
      {required this.status, this.conversationId, this.notice});

  /// New hand-off status.
  final ZackionHandoffStatus status;

  /// Conversation id (created if the chat had none yet).
  final String? conversationId;

  /// Message to show the visitor, if any.
  final String? notice;
}

/// New hand-off status and team replies since the last poll.
class ZackionHandoffUpdate {
  /// Creates an update.
  const ZackionHandoffUpdate(
      {required this.status, this.messages = const [], this.notice});

  /// Current status (`none` = the team handed the chat back to the AI).
  final ZackionHandoffStatus status;

  /// Team replies, oldest first. `at` is ISO 8601.
  final List<({String id, String content, String at})> messages;

  /// Message to show the visitor, if any.
  final String? notice;
}

/// A bookable service.
class ZackionBookingService {
  /// Creates a service.
  const ZackionBookingService(
      {required this.id,
      required this.name,
      required this.durationMin,
      this.description,
      this.priceLabel});

  /// Service id.
  final String id;

  /// Name shown to the visitor.
  final String name;

  /// Length in minutes.
  final int durationMin;

  /// Optional description.
  final String? description;

  /// Optional price text, e.g. "₱500".
  final String? priceLabel;

  /// Parses the API value.
  factory ZackionBookingService.fromJson(Map<String, dynamic> j) =>
      ZackionBookingService(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        durationMin: (j['durationMin'] as num?)?.toInt() ?? 0,
        description: j['description'] as String?,
        priceLabel: j['priceLabel'] as String?,
      );
}

/// Services and open dates for the booking form.
class ZackionBookingOptions {
  /// Creates options.
  const ZackionBookingOptions(
      {required this.timezone, required this.services, required this.dates});

  /// The business's timezone (IANA name). Times are shown in it.
  final String timezone;

  /// Bookable services.
  final List<ZackionBookingService> services;

  /// Dates with opening hours, `YYYY-MM-DD`.
  final List<String> dates;
}

/// An open start time.
class ZackionBookingSlot {
  /// Creates a slot.
  const ZackionBookingSlot({required this.start, required this.label});

  /// Start time, ISO 8601 (UTC) — send it back unchanged when booking.
  final String start;

  /// Time in the business's timezone, e.g. "10:30 AM".
  final String label;
}

/// A confirmed booking.
class ZackionBooking {
  /// Creates a booking.
  const ZackionBooking(
      {required this.id,
      required this.serviceName,
      required this.when,
      required this.email});

  /// Booking id.
  final String id;

  /// Service booked.
  final String serviceName;

  /// Human-readable date and time in the business's timezone.
  final String when;

  /// Where the confirmation email went.
  final String email;
}

/// Details the visitor enters to book.
class ZackionVisitorDetails {
  /// Creates details.
  const ZackionVisitorDetails(
      {required this.name, required this.email, this.phone, this.notes});

  /// Full name.
  final String name;

  /// Email (the confirmation and cancel link go here).
  final String email;

  /// Optional phone.
  final String? phone;

  /// Optional notes for the business.
  final String? notes;
}
