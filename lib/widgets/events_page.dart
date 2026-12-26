import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:innovator/innovator/data/models/event_models.dart';
import 'package:innovator/innovator/providers/innovator_providers.dart';
import 'package:innovator/theme/brand_colors.dart';
import 'package:innovator/widgets/cached_feed_image.dart';

const _ink = BrandColors.ink;

const _filters = <(String, String)>[
  ('upcoming', 'Upcoming'),
  ('going', 'Going'),
  ('mine', 'Hosting'),
  ('past', 'Past'),
];

String _formatEventDate(DateTime? dt) {
  if (dt == null) return 'Date TBA';
  final local = dt.toLocal();
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final ampm = local.hour < 12 ? 'AM' : 'PM';
  final min = local.minute.toString().padLeft(2, '0');
  return '${months[local.month - 1]} ${local.day}, ${local.year} · $h:$min $ampm';
}

class EventsPage extends ConsumerStatefulWidget {
  const EventsPage({super.key});

  @override
  ConsumerState<EventsPage> createState() => _EventsPageState();
}

class _EventsPageState extends ConsumerState<EventsPage> {
  String _filter = 'upcoming';

  Future<void> _refresh() async {
    ref.invalidate(eventsProvider(_filter));
    await ref.read(eventsProvider(_filter).future);
  }

  Future<void> _openCreate() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CreateEventSheet(),
    );
    if (created == true && mounted) {
      ref.invalidate(eventsProvider(_filter));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(eventsProvider(_filter));
    return Scaffold(
      backgroundColor: BrandColors.canvas,
      appBar: AppBar(
        backgroundColor: BrandColors.canvas,
        elevation: 0,
        foregroundColor: _ink,
        title: const Text(
          'Events',
          style: TextStyle(fontWeight: FontWeight.w800, color: _ink),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreate,
        backgroundColor: BrandColors.secondarySurface,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Create', style: TextStyle(color: Colors.white)),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 46,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final (key, label) = _filters[i];
                final active = key == _filter;
                return Center(
                  child: ChoiceChip(
                    label: Text(label),
                    selected: active,
                    onSelected: (_) => setState(() => _filter = key),
                    selectedColor: BrandColors.secondarySurface,
                    labelStyle: TextStyle(
                      color: active ? Colors.white : _ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    backgroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: BrandColors.muted.withValues(alpha: .25),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: async.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => ListView(
                  children: [
                    const SizedBox(height: 120),
                    Center(child: Text('Could not load events.\n$e',
                        textAlign: TextAlign.center)),
                  ],
                ),
                data: (events) {
                  if (events.isEmpty) {
                    return ListView(
                      children: const [
                        SizedBox(height: 140),
                        Icon(Icons.event_busy_outlined,
                            size: 48, color: BrandColors.muted),
                        SizedBox(height: 12),
                        Center(child: Text('No events here yet')),
                      ],
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: events.length,
                    itemBuilder: (_, i) => _EventCard(
                      event: events[i],
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => EventDetailPage(id: events[i].id),
                          ),
                        );
                        if (mounted) ref.invalidate(eventsProvider(_filter));
                      },
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.event, required this.onTap});

  final EventDto event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cover = event.coverImage;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (cover != null && cover.isNotEmpty)
                SizedBox(
                  height: 140,
                  width: double.infinity,
                  child: CachedFeedImage(url: cover, fit: BoxFit.cover),
                ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          event.isOnline
                              ? Icons.videocam_outlined
                              : Icons.event_outlined,
                          size: 15,
                          color: BrandColors.accent,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _formatEventDate(event.date),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: BrandColors.accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    if (event.location.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.place_outlined,
                              size: 14, color: BrandColors.muted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              event.isOnline ? 'Online' : event.location,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: BrandColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      '${event.participantsCount} going · ${event.interestedCount} interested',
                      style: const TextStyle(
                        fontSize: 12,
                        color: BrandColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full event detail with RSVP controls and attendee count.
class EventDetailPage extends ConsumerStatefulWidget {
  const EventDetailPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<EventDetailPage> createState() => _EventDetailPageState();
}

class _EventDetailPageState extends ConsumerState<EventDetailPage> {
  bool _busy = false;

  Future<void> _setRsvp(String? status) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final api = ref.read(eventsApiProvider);
      if (status == null) {
        await api.cancelRsvp(widget.id);
      } else {
        await api.rsvp(widget.id, status: status);
      }
      ref.invalidate(eventDetailProvider(widget.id));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update RSVP')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(EventDto event) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CreateEventSheet(existing: event),
    );
    if (saved == true && mounted) {
      ref.invalidate(eventDetailProvider(widget.id));
    }
  }

  void _showAttendees() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AttendeesSheet(eventId: widget.id),
    );
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete event?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await ref.read(eventsApiProvider).deleteEvent(widget.id);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete event')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(eventDetailProvider(widget.id));
    return Scaffold(
      backgroundColor: BrandColors.canvas,
      appBar: AppBar(
        backgroundColor: BrandColors.canvas,
        foregroundColor: _ink,
        elevation: 0,
        actions: [
          async.maybeWhen(
            data: (e) => (e?.isHost ?? false)
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      onPressed: () => _edit(e!),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      onPressed: _delete,
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ])
                : const SizedBox.shrink(),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load event.\n$e')),
        data: (event) {
          if (event == null) {
            return const Center(child: Text('Event not found'));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              if (event.coverImage != null && event.coverImage!.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: CachedFeedImage(
                        url: event.coverImage!, fit: BoxFit.cover),
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                event.title,
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w800, color: _ink),
              ),
              const SizedBox(height: 10),
              _InfoRow(
                icon: Icons.schedule,
                text: _formatEventDate(event.date),
              ),
              if (event.isOnline)
                const _InfoRow(icon: Icons.videocam_outlined, text: 'Online event')
              else if (event.location.isNotEmpty)
                _InfoRow(icon: Icons.place_outlined, text: event.location),
              if (event.isOnline &&
                  (event.onlineUrl?.trim().isNotEmpty ?? false))
                _OnlineLink(url: event.onlineUrl!.trim()),
              _InfoRow(
                icon: Icons.people_outline,
                text: '${event.participantsCount} going · '
                    '${event.interestedCount} interested',
                onTap: event.participantsCount + event.interestedCount > 0
                    ? _showAttendees
                    : null,
              ),
              if (event.createdByUsername != null)
                _InfoRow(
                  icon: Icons.person_outline,
                  text: 'Hosted by ${event.createdByUsername}',
                ),
              if (event.description.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  event.description,
                  style: const TextStyle(
                      fontSize: 14.5, height: 1.5, color: _ink),
                ),
              ],
              const SizedBox(height: 24),
              _RsvpBar(event: event, busy: _busy, onSelect: _setRsvp),
            ],
          );
        },
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text, this.onTap});
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 17, color: BrandColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 13.5, color: _ink)),
          ),
          if (onTap != null)
            const Icon(Icons.chevron_right,
                size: 18, color: BrandColors.muted),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

/// Online join link: selectable + a copy button (no url_launcher dep).
class _OnlineLink extends StatelessWidget {
  const _OnlineLink({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          const Icon(Icons.link, size: 17, color: BrandColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: SelectableText(
              url,
              maxLines: 2,
              style: const TextStyle(
                  fontSize: 13.5,
                  color: BrandColors.secondarySurface,
                  decoration: TextDecoration.underline),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.copy, size: 17),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: url));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Link copied')),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RsvpBar extends StatelessWidget {
  const _RsvpBar(
      {required this.event, required this.busy, required this.onSelect});

  final EventDto event;
  final bool busy;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    Widget btn(String label, String status, IconData icon) {
      final active = event.myRsvp == status;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: ElevatedButton.icon(
            onPressed: busy ? null : () => onSelect(active ? null : status),
            icon: Icon(icon, size: 18),
            label: Text(active ? '$label ✓' : label),
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  active ? BrandColors.secondarySurface : Colors.white,
              foregroundColor: active ? Colors.white : _ink,
              elevation: 0,
              side: BorderSide(color: BrandColors.muted.withValues(alpha: .3)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        btn('Going', 'going', Icons.check_circle_outline),
        btn('Interested', 'interested', Icons.star_border),
      ],
    );
  }
}

/// Bottom sheet to create a new event.
class _CreateEventSheet extends ConsumerStatefulWidget {
  const _CreateEventSheet({this.existing});

  /// When non-null, the sheet edits this event instead of creating one.
  final EventDto? existing;

  @override
  ConsumerState<_CreateEventSheet> createState() => _CreateEventSheetState();
}

class _CreateEventSheetState extends ConsumerState<_CreateEventSheet> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _location = TextEditingController();
  final _onlineUrl = TextEditingController();
  DateTime? _date;
  bool _isOnline = false;
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _title.text = e.title;
      _desc.text = e.description;
      _location.text = e.location;
      _onlineUrl.text = e.onlineUrl ?? '';
      _isOnline = e.isOnline;
      _date = e.date?.toLocal();
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _location.dispose();
    _onlineUrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 2)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 18, minute: 0),
    );
    if (!mounted) return;
    setState(() {
      _date = DateTime(d.year, d.month, d.day, t?.hour ?? 18, t?.minute ?? 0);
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_title.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Title is required')));
      return;
    }
    setState(() => _busy = true);
    try {
      final api = ref.read(eventsApiProvider);
      if (_isEdit) {
        await api.updateEvent(widget.existing!.id, {
          'title': _title.text.trim(),
          'description': _desc.text.trim(),
          'location': _isOnline ? '' : _location.text.trim(),
          if (_date != null) 'date': _date!.toUtc().toIso8601String(),
          'is_online': _isOnline,
          'online_url': _isOnline ? _onlineUrl.text.trim() : null,
        });
      } else {
        await api.createEvent(
          title: _title.text.trim(),
          description: _desc.text.trim(),
          location: _isOnline ? '' : _location.text.trim(),
          dateIso: _date?.toUtc().toIso8601String(),
          isOnline: _isOnline,
          onlineUrl: _isOnline ? _onlineUrl.text.trim() : null,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(_isEdit
                ? 'Could not update event'
                : 'Could not create event')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: BrandColors.muted.withValues(alpha: .35),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(_isEdit ? 'Edit event' : 'Create event',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700, color: _ink)),
              const SizedBox(height: 14),
              _field(_title, 'Title'),
              const SizedBox(height: 10),
              _field(_desc, 'Description', maxLines: 3),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Online event'),
                value: _isOnline,
                activeThumbColor: BrandColors.secondarySurface,
                onChanged: (v) => setState(() => _isOnline = v),
              ),
              if (_isOnline)
                _field(_onlineUrl, 'Meeting link (https://…)')
              else
                _field(_location, 'Location'),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today, size: 17),
                label: Text(_date == null
                    ? 'Pick date & time'
                    : _formatEventDate(_date)),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: BrandColors.secondarySurface,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.2, color: Colors.white))
                      : Text(_isEdit ? 'Save changes' : 'Create event'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String hint, {int maxLines = 1}) {
    return TextField(
      controller: c,
      maxLines: maxLines,
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: BrandColors.canvas,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }
}

/// Bottom sheet listing an event's attendees (going + interested).
class _AttendeesSheet extends ConsumerWidget {
  const _AttendeesSheet({required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(eventParticipantsProvider(eventId));
    final bottom = MediaQuery.of(context).viewPadding.bottom;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * .7,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(bottom: bottom + 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: BrandColors.muted.withValues(alpha: .35),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Attendees',
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700, color: _ink)),
            ),
          ),
          Flexible(
            child: async.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, __) => const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Could not load attendees'),
              ),
              data: (people) {
                if (people.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No attendees yet'),
                  );
                }
                return ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: people.length,
                  itemBuilder: (_, i) {
                    final p = people[i];
                    final name = (p.username?.trim().isNotEmpty ?? false)
                        ? p.username!
                        : 'Innovator';
                    final avatar = p.avatar?.trim();
                    return ListTile(
                      leading: Container(
                        width: 42,
                        height: 42,
                        clipBehavior: Clip.antiAlias,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFE9EBF0),
                        ),
                        child: (avatar != null && avatar.isNotEmpty)
                            ? CachedFeedImage(
                                url: avatar,
                                fit: BoxFit.cover,
                                width: 42,
                                height: 42,
                                errorWidget: _AttendeeInitial(name: name),
                              )
                            : _AttendeeInitial(name: name),
                      ),
                      title: Text(name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, color: _ink)),
                      trailing: Text(
                        p.status == 'going' ? 'Going' : 'Interested',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: p.status == 'going'
                              ? BrandColors.secondarySurface
                              : BrandColors.muted,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AttendeeInitial extends StatelessWidget {
  const _AttendeeInitial({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) => Center(
        child: Text(
          name.isEmpty ? '?' : name[0].toUpperCase(),
          style: const TextStyle(
              fontSize: 17, fontWeight: FontWeight.w700, color: _ink),
        ),
      );
}
