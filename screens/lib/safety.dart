import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ui.dart';

class CirclePage extends StatelessWidget {
  const CirclePage({
    super.key,
    required this.sharingControls,
    required this.phones,
    required this.linked,
    required this.alerts,
    required this.edit,
    required this.remove,
    required this.invite,
    required this.refresh,
    required this.message,
  });
  final List<Map> phones, linked;
  final Widget sharingControls;
  final VoidCallback alerts, invite, refresh;
  final ValueChanged<Map?> edit;
  final ValueChanged<Map> remove;
  final String message;
  @override
  Widget build(BuildContext context) {
    final contacts = [...phones, ...linked];
    return PageFrame(
      tag: 'Contacts',
      onAlerts: alerts,
      footer: action('Add contact', Icons.add, () => edit(null)),
      children: [
        intro(
          'Emergency contacts',
          'Your safety circle',
          'Choose who gets your help message and location after a possible crash or fall.',
        ),
        HeroPanel(
          children: [
            label('Circle overview', ink),
            gap,
            Text(
              contacts.length.toString().padLeft(2, '0'),
              style: headline(60, ink),
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: title('Emergency contacts', ink),
            ),
          ],
        ),
        space,
        sharingControls,
        section('Saved contacts', right: linked.isEmpty ? 'SMS' : 'SMS / App'),
        if (contacts.isEmpty)
          group([
            tile(
              Icons.person_add_alt,
              'Add your first contact',
              'You need one contact to start a drive.',
              tap: () => edit(null),
            ),
          ])
        else
          group([
            for (final (i, p) in contacts.indexed)
              tile(
                Icons.person,
                p['name'] ?? 'Linked contact',
                [
                  if ((p['relationship'] ?? '').isNotEmpty) p['relationship'],
                  p['number'] ?? 'Linked account',
                ].join('  ·  '),
                index: (i + 1).toString().padLeft(2, '0'),
                end: PopupMenuButton<String>(
                  icon: const Icon(Icons.more_horiz),
                  onSelected: (v) => v == 'edit' ? edit(p) : remove(p),
                  itemBuilder: (_) => [
                    if (p['number'] != null)
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit contact'),
                      ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Remove contact'),
                    ),
                  ],
                ),
              ),
          ]),
        const SizedBox(height: 12),
        tile(
          Icons.lock_outline,
          'SMS contacts',
          'Phone contacts get your location only with a crash or fall alert.',
        ),
        secondary('Invite or link an account', Icons.link, invite),
        if (message.isNotEmpty) ...[
          detail(message),
          secondary('Refresh', Icons.refresh, refresh),
        ],
      ],
    );
  }
}

class AddContact extends StatefulWidget {
  const AddContact({
    super.key,
    this.person,
    required this.phones,
    required this.save,
    required this.close,
  });
  final Map? person;
  final List<Map> phones;
  final Future<void> Function(List<Map>) save;
  final VoidCallback close;
  @override
  State<AddContact> createState() => _AddContact();
}

class _AddContact extends State<AddContact> {
  late final name = TextEditingController(text: widget.person?['name']);
  static const prefixes = [
    '+91',
    '+1',
    '+44',
    '+61',
    '+971',
    '+65',
    '+49',
    '+33',
    '+81',
    '+86',
    '+64',
    '+27',
    '+977',
    '+92',
    '+880',
  ];
  late String prefix = widget.person == null
      ? '+91'
      : prefixes
                .where((v) => widget.person!['number'].startsWith(v))
                .firstOrNull ??
            '';
  late final phone = TextEditingController(
    text: widget.person?['number']?.substring(prefix.length),
  );
  late String relation = widget.person?['relationship'] ?? '';
  String error = '';
  bool saving = false;
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    final full = name.text.trim();
    final local = phone.text.replaceAll(RegExp(r'[\s()-]'), '');
    final number = local.startsWith('+') ? local : '$prefix$local';
    if (full.isEmpty || !RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(number)) {
      setState(
        () => error = 'Enter a name and a mobile number with country code, such as +91 98765 43210.',
      );
      return;
    }
    if (widget.phones.any((p) => p != widget.person && p['number'] == number)) {
      setState(() => error = 'This number is already in your circle.');
      return;
    }
    setState(() => saving = true);
    final list = [...widget.phones];
    final row = {'name': full, 'number': number, 'relationship': relation};
    if (widget.person == null) {
      list.add(row);
    } else {
      list[list.indexOf(widget.person!)] = row;
    }
    try {
      await widget.save(list);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = name.text.trim().isEmpty
        ? 'your contact'
        : name.text.trim().split(' ').first;
    return PageFrame(
      tag: 'Contact',
      onClose: widget.close,
      closeLabel: 'Cancel',
      footer: action('Save contact', Icons.check, saving ? null : save),
      children: [
        intro(
          'Safety circle   /   ${widget.person == null ? "New contact" : "Edit contact"}',
          widget.person == null ? 'Add a contact' : 'Edit contact',
          'Choose someone you trust to check on you in an emergency.',
        ),
        const SizedBox(height: 6),
        if (error.isNotEmpty) ...[detail(error, coral), gap],
        title('Full name'),
        const SizedBox(height: 9),
        TextField(
          controller: name,
          onChanged: (_) => setState(() {}),
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(hintText: 'Full name'),
        ),
        gap,
        title('Mobile number'),
        const SizedBox(height: 9),
        TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          onChanged: (value) {
            if (value.trimLeft().startsWith('+') && prefix.isNotEmpty) {
              setState(() => prefix = '');
            }
          },
          decoration: InputDecoration(
            hintText: prefix.isEmpty
                ? '+country code and number'
                : 'Mobile number',
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 14, right: 10),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: prefix,
                  icon: const Icon(
                    Icons.keyboard_arrow_down,
                    size: 18,
                    color: muted,
                  ),
                  items: [
                    for (final code in [...prefixes, ''])
                      DropdownMenuItem(
                        value: code,
                        child: Text(
                          code.isEmpty ? 'Other' : code,
                          style: type(15, color: violet),
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => prefix = v ?? ''),
                ),
              ),
            ),
          ),
        ),
        gap,
        Row(
          children: [
            title('Relationship'),
            const SizedBox(width: 8),
            detail('Optional'),
          ],
        ),
        const SizedBox(height: 9),
        DropdownButtonFormField<String>(
          initialValue: relation,
          items: [
            for (final r in [
              '',
              'Family',
              'Partner',
              'Friend',
              'Parent',
              'Sibling',
              'Caregiver',
              'Other',
            ])
              DropdownMenuItem(
                value: r,
                child: Text(r.isEmpty ? 'Select relationship' : r),
              ),
          ],
          onChanged: (r) => setState(() => relation = r ?? ''),
        ),
        space,
        box(
          color: const Color(0xffe0d8f4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  label('SMS preview', ink),
                  const Icon(Icons.chat_outlined, color: ink, size: 18),
                ],
              ),
              gap,
              Text('What $first will receive', style: headline(21, ink)),
              const SizedBox(height: 8),
              Text(
                '“Relay: I may have been in a crash. Please check on me.”',
                style: type(16, color: ink),
              ),
              const Divider(height: 28, color: Color(0x3324232c)),
              Text(
                'A map link is included when GPS is available.',
                style: type(13, color: ink, weight: 650),
              ),
            ],
          ),
        ),
        gap,
        detail(
          'Relay can text this contact after a crash or a fall check you start.',
        ),
      ],
    );
  }
}

class Invitation extends StatefulWidget {
  const Invitation({
    super.key,
    required this.api,
    required this.close,
    required this.refresh,
    required this.linked,
    required this.care,
    required this.showCare,
  });
  final Future<dynamic> Function(String, [Map?]) api;
  final VoidCallback close;
  final Future<void> Function() refresh;
  final List<Map> linked, care;
  final ValueChanged<Map> showCare;
  @override
  State<Invitation> createState() => _Invitation();
}

class _Invitation extends State<Invitation> {
  final code = TextEditingController();
  String invite = '', message = '';
  bool busy = false;
  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await task();
    } catch (e) {
      message = errorText(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageFrame(
    tag: 'Link',
    onClose: widget.close,
    children: [
      intro(
        'Safety circle',
        'Connect accounts',
        'Share an invitation with someone who uses Relay. They become a contact once they accept.',
      ),
      if (invite.isNotEmpty) ...[
        box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label('Expires in 10 minutes', violet),
              gap,
              SelectableText(invite, style: type(17, weight: 700)),
              gap,
              secondary(
                'Share invitation',
                Icons.share_outlined,
                () => run(() async {
                  await bridge.invokeMethod('shareInvite', invite);
                }),
              ),
              secondary(
                'Copy invitation code',
                Icons.copy,
                () => run(() async {
                  await Clipboard.setData(ClipboardData(text: invite));
                  message = 'Invitation code copied';
                }),
              ),
            ],
          ),
        ),
        gap,
        action(
          'Check for acceptance',
          Icons.refresh,
          () => run(() async {
            await widget.refresh();
            if (!mounted) return;
            await WidgetsBinding.instance.endOfFrame;
            if (mounted) {
              message = widget.linked.isEmpty
                  ? 'Waiting for acceptance.'
                  : '${widget.linked.length} linked contact(s) in your circle.';
            }
          }),
        ),
        gap,
      ],
      action(
        invite.isEmpty ? 'Create invitation' : 'Get a new code',
        Icons.link,
        busy
            ? null
            : () => run(() async {
                invite = (await widget.api('invites', {}))['code'];
              }),
        dark: invite.isNotEmpty,
      ),
      space,
      section('I received an invitation'),
      TextField(
        controller: code,
        decoration: const InputDecoration(hintText: 'Invitation code'),
      ),
      gap,
      action(
        'Accept invitation',
        Icons.check,
        busy
            ? null
            : () => run(() async {
                await widget.api('contacts/accept', {'code': code.text.trim()});
                if (!mounted) return;
                code.clear();
                message = 'Invitation accepted. Open Care connections to see shared locations.';
                await widget.refresh();
              }),
        dark: true,
      ),
      if (message.isNotEmpty) ...[gap, detail(message, violet)],
      if (widget.care.isNotEmpty) ...[
        space,
        section('Care connections'),
        group([
          for (final p in widget.care)
            tile(
              Icons.people_outline,
              p['name'],
              'View live location',
              tap: () => widget.showCare(p),
            ),
        ]),
      ],
    ],
  );
}

class SharingControls extends StatelessWidget {
  const SharingControls({
    super.key,
    required this.care,
    required this.linked,
    required this.recipient,
    required this.share,
    required this.showCare,
    required this.sharingStatus,
  });
  final List<Map> linked, care;
  final ValueChanged<Map> showCare;
  final ValueChanged<String?> share;
  final String? recipient;
  final String sharingStatus;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (care.isNotEmpty) ...[
        section('Care connections'),
        group([
          for (final p in care)
            tile(
              Icons.map_outlined,
              p['name'],
              'View live location',
              tap: () => showCare(p),
            ),
        ]),
        space,
      ],
      if (recipient != null && !linked.any((p) => p['device'] == recipient))
        secondary('Stop sharing', Icons.location_off, () => share(null)),
      if (linked.isNotEmpty) ...[
        section('Share my live location'),
        detail(
          'Choose one linked contact. Sharing continues with the screen locked. Stop here or from the notification. The last point expires within 30 seconds.',
        ),
        gap,
        group([
          for (final p in linked)
            tile(
              Icons.my_location,
              p['name'],
              recipient == p['device']
                  ? (sharingStatus.isEmpty
                        ? 'Finding location…'
                        : sharingStatus)
                  : 'Sharing off',
              end: Switch(
                value: recipient == p['device'],
                onChanged: recipient != null && recipient != p['device']
                    ? null
                    : (on) => share(on ? p['device'] : null),
              ),
            ),
        ]),
        space,
      ],
    ],
  );
}
