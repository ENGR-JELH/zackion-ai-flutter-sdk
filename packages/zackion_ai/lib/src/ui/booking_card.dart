import 'package:flutter/material.dart';

import '../client.dart';
import '../controller.dart';
import '../models.dart';
import 'theme.dart';

/// The in-chat booking form: service → day → time → details → booked.
/// Shown under the AI reply that asked for it (`[[BOOKING]]`).
class ZackionBookingCard extends StatefulWidget {
  /// Creates the card.
  const ZackionBookingCard(
      {super.key, required this.controller, required this.colors});

  /// The chat this booking belongs to.
  final ZackionChatController controller;

  /// Chat colors.
  final ZackionChatColors colors;

  @override
  State<ZackionBookingCard> createState() => _ZackionBookingCardState();
}

enum _Step { loading, service, date, time, details, done, unavailable }

class _ZackionBookingCardState extends State<ZackionBookingCard> {
  _Step _step = _Step.loading;
  ZackionBookingOptions? _options;
  ZackionBookingService? _service;
  String? _date;
  List<ZackionBookingSlot>? _slots;
  ZackionBookingSlot? _slot;
  ZackionBooking? _booking;
  String? _error;
  bool _busy = false;

  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _notes = TextEditingController();

  ZackionChatController get _c => widget.controller;

  /// Scrolls the chat so the bottom of the card (the step just shown) is visible.
  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Future<void>.delayed(const Duration(milliseconds: 220), () {
        if (!mounted) return;
        Scrollable.ensureVisible(context,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      });
    });
  }

  @override
  void setState(VoidCallback fn) {
    final before = _step;
    final slotsBefore = _slots;
    super.setState(fn);
    if (_step != before || (slotsBefore == null && _slots != null)) _reveal();
  }

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  @override
  void dispose() {
    for (final t in [_name, _email, _phone, _notes]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _loadOptions() async {
    setState(() {
      _step = _Step.loading;
      _error = null;
    });
    try {
      final o = await _c.client.bookingOptions(_c.config!);
      if (!mounted) return;
      setState(() {
        _options = o;
        if (o.services.isEmpty || o.dates.isEmpty) {
          _step = _Step.unavailable;
          _error = 'There are no open times right now.';
        } else if (o.services.length == 1) {
          _service = o.services.first;
          _step = _Step.date;
        } else {
          _step = _Step.service;
        }
      });
    } on ZackionException catch (e) {
      if (!mounted) return;
      setState(() {
        _step = _Step.unavailable;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _step = _Step.unavailable;
        _error = 'Could not load booking. Please try again.';
      });
    }
  }

  Future<void> _pickDate(String date) async {
    setState(() {
      _date = date;
      _slots = null;
      _slot = null;
      _error = null;
      _step = _Step.time;
    });
    try {
      final s = await _c.client
          .bookingSlots(_c.config!, serviceId: _service!.id, date: date);
      if (mounted && _date == date) setState(() => _slots = s);
    } on ZackionException catch (e) {
      if (!mounted) return;
      setState(() {
        _slots = const [];
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _slots = const [];
        _error = 'Could not load times. Please try again.';
      });
    }
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false) || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final b = await _c.client.createBooking(
        _c.config!,
        serviceId: _service!.id,
        slot: _slot!,
        visitor: ZackionVisitorDetails(
            name: _name.text.trim(),
            email: _email.text.trim(),
            phone: _phone.text.trim(),
            notes: _notes.text.trim()),
        conversationId: _c.conversationId,
      );
      if (!mounted) return;
      setState(() {
        _booking = b;
        _step = _Step.done;
      });
      _c.addLocalMessage(
          '✅ Booked: ${b.serviceName}, ${b.when}. A confirmation was sent to ${b.email}.');
    } on ZackionException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      // The time was just taken: show fresh times.
      if (e.statusCode == 409 && _date != null) await _pickDate(_date!);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not book. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.colors;
    final t = Theme.of(context).textTheme;
    final title =
        t.titleSmall?.copyWith(color: k.text, fontWeight: FontWeight.w700);
    final muted = t.bodySmall?.copyWith(color: k.mutedText);

    Widget body;
    switch (_step) {
      case _Step.loading:
        body = const Padding(
            padding: EdgeInsets.all(16),
            child: Center(
                child: SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2))));
      case _Step.unavailable:
        body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_error ?? 'Online booking is not available right now.',
              style: t.bodyMedium?.copyWith(color: k.text)),
          TextButton(onPressed: _loadOptions, child: const Text('Try again')),
        ]);
      case _Step.service:
        body =
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Choose a service', style: title),
          const SizedBox(height: 8),
          for (final s in _options!.services)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _Tile(
                colors: k,
                title: s.name,
                subtitle: [
                  _duration(s.durationMin),
                  if (s.priceLabel != null && s.priceLabel!.isNotEmpty)
                    s.priceLabel!
                ].join(' · '),
                detail: s.description,
                onTap: () => setState(() {
                  _service = s;
                  _step = _Step.date;
                }),
              ),
            ),
        ]);
      case _Step.date:
      case _Step.time:
        body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Back(
            label: _service!.name,
            colors: k,
            onBack: (_options?.services.length ?? 0) > 1
                ? () => setState(() {
                      _step = _Step.service;
                      _date = null;
                    })
                : null,
          ),
          const SizedBox(height: 8),
          Text('Pick a day', style: title),
          const SizedBox(height: 6),
          SizedBox(
            height: 56,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _options!.dates.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final d = _options!.dates[i];
                final parts = _dateParts(d);
                return _Choice(
                  colors: k,
                  selected: d == _date,
                  onTap: () => _pickDate(d),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(parts.$1, style: const TextStyle(fontSize: 11)),
                    Text(parts.$2,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                  ]),
                );
              },
            ),
          ),
          if (_step == _Step.time) ...[
            const SizedBox(height: 12),
            Text('Pick a time', style: title),
            Text('Times are in ${_options!.timezone}', style: muted),
            const SizedBox(height: 6),
            if (_slots == null)
              const Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2)))
            else if (_slots!.isEmpty)
              Text(
                  _error ??
                      'No open times on this day. Please pick another day.',
                  style: t.bodyMedium?.copyWith(color: k.text))
            else
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final s in _slots!)
                  _Choice(
                    colors: k,
                    selected: false,
                    onTap: () => setState(() {
                      _slot = s;
                      _step = _Step.details;
                      _error = null;
                    }),
                    child: Text(s.label,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
              ]),
          ],
        ]);
      case _Step.details:
        body = Form(
          key: _form,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Back(
                label:
                    '${_service!.name} · ${_dateLabel(_date!)} · ${_slot!.label}',
                colors: k,
                onBack: () => setState(() => _step = _Step.time)),
            const SizedBox(height: 10),
            _field(_name, 'Your name', k,
                autofill: AutofillHints.name,
                validator: (v) => (v ?? '').trim().isEmpty
                    ? 'Please enter your name.'
                    : null),
            _field(_email, 'Email', k,
                keyboard: TextInputType.emailAddress,
                autofill: AutofillHints.email,
                validator: (v) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                        .hasMatch((v ?? '').trim())
                    ? null
                    : 'Please enter a valid email address.'),
            _field(_phone, 'Phone (optional)', k,
                keyboard: TextInputType.phone,
                autofill: AutofillHints.telephoneNumber),
            _field(_notes, 'Notes (optional)', k, maxLines: 3, maxLength: 500),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!,
                      style:
                          t.bodySmall?.copyWith(color: Colors.red.shade400))),
            FilledButton(
              key: const ValueKey('zackion_booking_confirm'),
              style: FilledButton.styleFrom(
                  backgroundColor: k.accent,
                  foregroundColor: contrastOn(k.accent)),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: contrastOn(k.accent)))
                  : const Text('Confirm booking'),
            ),
          ]),
        );
      case _Step.done:
        body = Row(children: [
          const Icon(Icons.check_circle, color: Color(0xFF16A34A)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
                'You\'re booked for ${_booking!.when}. Check ${_booking!.email} for the confirmation and cancel link.',
                style: t.bodyMedium?.copyWith(color: k.text)),
          ),
        ]);
    }

    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: k.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: k.border)),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Icon(Icons.event_available, size: 18, color: k.accent),
              const SizedBox(width: 6),
              Text('Book an appointment',
                  style: t.labelLarge
                      ?.copyWith(color: k.text, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 10),
            AnimatedSize(
                duration: const Duration(milliseconds: 200),
                alignment: Alignment.topCenter,
                child: body),
          ]),
    );
  }

  Widget _field(TextEditingController c, String label, ZackionChatColors k,
      {TextInputType? keyboard,
      String? autofill,
      String? Function(String?)? validator,
      int maxLines = 1,
      int? maxLength}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        controller: c,
        keyboardType: keyboard,
        autofillHints: autofill == null ? null : [autofill],
        validator: validator,
        maxLines: maxLines,
        maxLength: maxLength,
        style: TextStyle(color: k.text, fontSize: 14),
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          counterText: '',
          labelStyle: TextStyle(color: k.mutedText),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: k.border)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: k.border)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: k.accent, width: 1.5)),
        ),
      ),
    );
  }
}

String _duration(int min) => min < 60
    ? '$min min'
    : (min % 60 == 0 ? '${min ~/ 60} h' : '${min ~/ 60} h ${min % 60} min');

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec'
];

/// "2026-12-08" → ("Tue", "Dec 8").
(String, String) _dateParts(String ymd) {
  final p = ymd.split('-').map(int.tryParse).toList();
  if (p.length != 3 || p.contains(null)) return ('', ymd);
  final d = DateTime.utc(p[0]!, p[1]!, p[2]!);
  return (_weekdays[d.weekday - 1], '${_months[d.month - 1]} ${d.day}');
}

String _dateLabel(String ymd) {
  final p = _dateParts(ymd);
  return '${p.$1}, ${p.$2}';
}

class _Tile extends StatelessWidget {
  const _Tile(
      {required this.colors,
      required this.title,
      required this.subtitle,
      this.detail,
      required this.onTap});
  final ZackionChatColors colors;
  final String title;
  final String subtitle;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colors.aiBubble,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: TextStyle(
                    color: colors.text,
                    fontWeight: FontWeight.w700,
                    fontSize: 14)),
            if (subtitle.isNotEmpty)
              Text(subtitle,
                  style: TextStyle(color: colors.mutedText, fontSize: 12)),
            if (detail != null && detail!.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(detail!,
                      style: TextStyle(color: colors.text, fontSize: 12.5))),
          ]),
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice(
      {required this.colors,
      required this.selected,
      required this.onTap,
      required this.child});
  final ZackionChatColors colors;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? contrastOn(colors.accent) : colors.text;
    return Material(
      color: selected ? colors.accent : colors.aiBubble,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: DefaultTextStyle.merge(
              style: TextStyle(color: fg),
              child: Center(widthFactor: 1, child: child)),
        ),
      ),
    );
  }
}

class _Back extends StatelessWidget {
  const _Back({required this.label, required this.colors, this.onBack});
  final String label;
  final ZackionChatColors colors;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      if (onBack != null)
        InkResponse(
            onTap: onBack,
            radius: 18,
            child: Icon(Icons.arrow_back, size: 18, color: colors.mutedText)),
      if (onBack != null) const SizedBox(width: 6),
      Expanded(
          child: Text(label,
              style: TextStyle(
                  color: colors.mutedText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600))),
    ]);
  }
}
