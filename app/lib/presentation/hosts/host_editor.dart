import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/i18n.dart';
import '../../core/theme/colors.dart';
import '../../core/theme/layout.dart';
import '../../core/theme/typography.dart';
import '../../data/core.dart';
import '../../data/rpc/gen/postern.pb.dart' as pb;
import '../common/hm.dart';

/// Add or edit a host (a host without an id is new, e.g. read from an
/// .rdp file). [notice] lists what an imported file asked for that is not
/// supported. Returns the saved host.
Future<Host?> editHost(BuildContext context, [Host? host, List<String> notice = const []]) => showHmModal<Host>(
  context,
  title: host == null || host.id.isEmpty ? tr('New host', 'Новый хост') : tr('Edit ${host.name}', 'Изменить ${host.name}'),
  size: HmModalSize.lg,
  body: (ctx) => _HostForm(host: host, notice: notice),
);

/// Whether [h] is a remote desktop.
bool isRdp(Host h) => h.protocol == pb.Host_Protocol.RDP;

class _HostForm extends StatefulWidget {
  const _HostForm({this.host, this.notice = const []});

  final Host? host;
  final List<String> notice;

  @override
  State<_HostForm> createState() => _HostFormState();
}

class _HostFormState extends State<_HostForm> {
  late final Host _h = widget.host?.deepCopy() ?? (Host()..auth = Host_Auth.PASSWORD);
  late final _name = TextEditingController(text: _h.name);
  late final _group = TextEditingController(text: _h.group);
  late final _address = TextEditingController(text: _h.address);
  late final _port = TextEditingController(text: _h.port == 0 ? '' : '${_h.port}');
  late final _user = TextEditingController(text: _h.user);
  late final _password = TextEditingController(text: _h.password);
  late final _key = TextEditingController(text: _h.privateKey);
  late final _passphrase = TextEditingController(text: _h.passphrase);
  late final _startDir = TextEditingController(text: _h.startDir);
  late final _notes = TextEditingController(text: _h.notes);
  late Host_Auth _auth = _h.auth == Host_Auth.AUTH_UNSPECIFIED ? Host_Auth.PASSWORD : _h.auth;
  late pb.Host_Protocol _protocol = _h.protocol;
  late bool _viaGateway = _h.hasGateway() && _h.gateway.address.isNotEmpty;
  late final _gateway = TextEditingController(text: _h.gateway.address);
  late bool _bypassLocal = _h.gateway.bypassLocal;
  late bool _gatewayOwnLogin = _h.gateway.user.isNotEmpty;
  late final _gatewayUser = TextEditingController(text: _h.gateway.user);
  late final _gatewayPassword = TextEditingController(text: _h.gateway.password);

  bool get _rdp => _protocol == pb.Host_Protocol.RDP;
  late String _keyId = _h.keyId;
  List<SafeKey>? _safeKeys;
  String? _safeKeysWhy;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadKeys();
  }

  Future<void> _loadKeys() async {
    try {
      final r = await core.api.safeKeys(pb.Empty());
      if (!mounted) return;
      setState(() {
        _safeKeys = r.keys;
        _safeKeysWhy = r.unavailable.isEmpty ? null : r.unavailable;
      });
    } catch (e) {
      if (mounted) setState(() => _safeKeysWhy = errorText(e));
    }
  }

  Future<void> _save() async {
    final port = _port.text.trim().isEmpty ? 0 : int.tryParse(_port.text.trim());
    if (port == null || port < 0 || port > 65535) {
      setState(() => _error = tr('Port must be 1–65535', 'Порт должен быть 1–65535'));
      return;
    }
    if (_rdp && _viaGateway && _gateway.text.trim().isEmpty) {
      setState(() => _error = tr('Enter the gateway address', 'Введите адрес шлюза'));
      return;
    }
    final h = _h
      ..protocol = _protocol
      ..name = _name.text.trim()
      ..group = _group.text.trim()
      ..address = _address.text.trim()
      ..port = port
      ..user = _user.text.trim()
      ..auth = _auth
      ..password = _password.text
      ..privateKey = _key.text
      ..passphrase = _passphrase.text
      ..keyId = _keyId
      ..startDir = _startDir.text.trim()
      ..notes = _notes.text;
    if (_rdp) {
      h.auth = Host_Auth.PASSWORD;
      if (_viaGateway) {
        h.gateway = pb.RdpGateway(
          address: _gateway.text.trim(),
          bypassLocal: _bypassLocal,
          user: _gatewayOwnLogin ? _gatewayUser.text.trim() : '',
          password: _gatewayOwnLogin ? _gatewayPassword.text : '',
        );
      } else {
        h.clearGateway();
      }
    } else {
      h.clearGateway();
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await core.api.saveHost(h);
      await core.refresh();
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hm = Hm.of(context);
    Widget row(List<Widget> cs) => hm.mobile
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final c in cs)
                Padding(
                  padding: EdgeInsets.only(bottom: hm.gapSm),
                  child: c,
                ),
            ],
          )
        : Padding(
            padding: EdgeInsets.only(bottom: hm.gapSm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, c) in cs.indexed) ...[if (i > 0) SizedBox(width: hm.gapSm), Expanded(child: c)],
              ],
            ),
          );
    final methods = <Host_Auth, String>{
      Host_Auth.PASSWORD: tr('Password', 'Пароль'),
      Host_Auth.SAFE_KEY: 'Shard',
      Host_Auth.KEY: tr('Own key', 'Свой ключ'),
      if (!Platform.isAndroid) Host_Auth.AGENT: tr('Agent', 'Агент'),
    };
    final shared = core.sync.sharedServers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.notice.isNotEmpty) ...[
          HmBanner(
            tr(
              'Imported. Not supported yet, left out: ${widget.notice.join(', ')}.',
              'Импортировано. Пока не поддерживается и пропущено: ${widget.notice.join(', ')}.',
            ),
            tone: HmTone.warning,
          ),
          SizedBox(height: hm.gapSm),
        ],
        HmFormField(
          label: tr('Protocol', 'Протокол'),
          child: HmSegmented<pb.Host_Protocol>(
            options: const {pb.Host_Protocol.SSH: 'SSH', pb.Host_Protocol.RDP: 'RDP'},
            value: _protocol,
            onChanged: (v) => setState(() => _protocol = v),
          ),
        ),
        SizedBox(height: hm.gapSm),
        row([
          HmTextField(label: tr('Name', 'Название'), controller: _name, required: true, autofocus: widget.host == null, placeholder: 'web-1'),
          HmTextField(label: tr('Group', 'Группа'), controller: _group, placeholder: 'prod', hint: tr('"a/b" nests folders', '«a/b» — вложенные папки')),
        ]),
        row([
          HmTextField(label: tr('Address', 'Адрес'), controller: _address, required: true, identifier: true, placeholder: 'example.com'),
          HmTextField(
            label: tr('Port', 'Порт'),
            controller: _port,
            placeholder: _rdp ? '3389' : '22',
            keyboard: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          HmTextField(label: tr('User', 'Пользователь'), controller: _user, required: true, identifier: true, placeholder: _rdp ? r'DOMAIN\user' : 'root'),
        ]),
        if (_rdp) ..._rdpFields(hm) else ..._sshFields(hm, methods, shared),
        if (_error != null) ...[HmBanner(_error!, tone: HmTone.error), SizedBox(height: hm.gapSm)],
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            HmButton(tr('Cancel', 'Отмена'), variant: HmVariant.neutral, onPressed: () => Navigator.pop(context)),
            const SizedBox(width: Hm.gapXxs),
            HmButton(tr('Save', 'Сохранить'), variant: HmVariant.primary, loading: _saving, onPressed: _save),
          ],
        ),
      ],
    );
  }

  List<Widget> _rdpFields(Hm hm) => [
    HmTextField(label: tr('Password', 'Пароль'), controller: _password, password: true, onSubmitted: (_) => _save()),
    SizedBox(height: hm.gapSm),
    HmToggleRow(
      label: tr('Through a Remote Desktop Gateway', 'Через шлюз удалённых рабочих столов (RD Gateway)'),
      value: _viaGateway,
      onChanged: (v) => setState(() => _viaGateway = v),
    ),
    if (_viaGateway) ...[
      SizedBox(height: hm.gapSm),
      HmTextField(
        label: tr('Gateway', 'Шлюз'),
        controller: _gateway,
        required: true,
        identifier: true,
        placeholder: 'rdp.example.com:443',
        hint: tr(
          'Its certificate must be signed by a public CA, or trusted here when asked.',
          'Его сертификат должен быть подписан публичным УЦ или подтверждён здесь по запросу.',
        ),
      ),
      SizedBox(height: hm.gapSm),
      HmToggleRow(
        label: tr('Connect directly to local addresses', 'К локальным адресам — напрямую'),
        value: _bypassLocal,
        onChanged: (v) => setState(() => _bypassLocal = v),
      ),
      HmToggleRow(
        label: tr('Separate login for the gateway', 'Отдельный вход для шлюза'),
        hint: tr('Off: the user and password above log in to the gateway too.', 'Выключено: пользователь и пароль выше подходят и для шлюза.'),
        value: _gatewayOwnLogin,
        onChanged: (v) => setState(() => _gatewayOwnLogin = v),
      ),
      if (_gatewayOwnLogin) ...[
        SizedBox(height: hm.gapSm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: HmTextField(label: tr('Gateway user', 'Пользователь шлюза'), controller: _gatewayUser, identifier: true, placeholder: r'DOMAIN\user'),
            ),
            SizedBox(width: hm.gapSm),
            Expanded(
              child: HmTextField(label: tr('Gateway password', 'Пароль шлюза'), controller: _gatewayPassword, password: true),
            ),
          ],
        ),
      ],
    ],
    SizedBox(height: hm.gapSm),
    HmTextField(label: tr('Notes', 'Заметки'), controller: _notes),
    SizedBox(height: hm.gapSm),
  ];

  List<Widget> _sshFields(Hm hm, Map<Host_Auth, String> methods, bool shared) => [
    HmFormField(
      label: tr('Log in with', 'Вход'),
      child: HmSegmented<Host_Auth>(options: methods, value: _auth, onChanged: (v) => setState(() => _auth = v)),
    ),
    SizedBox(height: hm.gapSm),
    ...switch (_auth) {
      Host_Auth.PASSWORD => [HmTextField(label: tr('Password', 'Пароль'), controller: _password, password: true, onSubmitted: (_) => _save())],
      Host_Auth.KEY => [
        HmTextField(
          label: tr('Private key', 'Приватный ключ'),
          controller: _key,
          lines: 6,
          identifier: true,
          placeholder: '-----BEGIN OPENSSH PRIVATE KEY-----',
          hint: shared
              ? tr(
                  'Kept on this device only. Put the key into the Shard safe to use it everywhere.',
                  'Хранится только на этом устройстве. Положите ключ в сейф Shard, чтобы он был везде.',
                )
              : null,
        ),
        SizedBox(height: hm.gapSm),
        HmTextField(label: tr('Passphrase', 'Пароль ключа'), controller: _passphrase, password: true),
      ],
      Host_Auth.SAFE_KEY => [_safeKeyPicker()],
      _ => [
        Text(tr('Keys of the running ssh-agent (SSH_AUTH_SOCK) are tried.', 'Пробуются ключи запущенного ssh-agent (SSH_AUTH_SOCK).'), style: HmText.small),
      ],
    },
    SizedBox(height: hm.gapSm),
    _row(hm, [
      HmTextField(label: tr('Start folder', 'Начальная папка'), controller: _startDir, identifier: true, placeholder: '~'),
      HmTextField(label: tr('Notes', 'Заметки'), controller: _notes),
    ]),
  ];

  Widget _row(Hm hm, List<Widget> cs) => hm.mobile
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final c in cs)
              Padding(
                padding: EdgeInsets.only(bottom: hm.gapSm),
                child: c,
              ),
          ],
        )
      : Padding(
          padding: EdgeInsets.only(bottom: hm.gapSm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, c) in cs.indexed) ...[if (i > 0) SizedBox(width: hm.gapSm), Expanded(child: c)],
            ],
          ),
        );

  Widget _safeKeyPicker() {
    final keys = _safeKeys;
    if (keys == null && _safeKeysWhy == null) return const HmLoading();
    if (_safeKeysWhy != null || keys!.isEmpty) {
      return HmBanner(
        _safeKeysWhy ??
            tr('The Shard safe has no SSH keys yet. Add one there (kind "SSH key").', 'В сейфе Shard пока нет SSH-ключей. Добавьте ключ там (тип «SSH-ключ»).'),
        tone: HmTone.warning,
      );
    }
    final known = keys.any((k) => k.id == _keyId);
    return HmSelect<String>(
      label: tr('Key from the Shard safe', 'Ключ из сейфа Shard'),
      required: true,
      options: {for (final k in keys) k.id: k.title.isEmpty ? k.fingerprint : k.title},
      value: known ? _keyId : null,
      placeholder: _keyId.isNotEmpty && !known ? tr('the key is gone — pick another', 'ключа больше нет — выберите другой') : null,
      describe: (id) {
        final k = keys.firstWhere((k) => k.id == id);
        return '${k.keyType}  ${k.fingerprint}';
      },
      hint: tr(
        'The private key is fetched from Shard for each connection and never stored here.',
        'Приватный ключ берётся из Shard при каждом подключении и здесь не хранится.',
      ),
      onChanged: (v) => setState(() => _keyId = v),
    );
  }
}

/// "user@host:port" of a host; an RDP host also names its gateway.
String hostLine(Host h) {
  final def = isRdp(h) ? 3389 : 22;
  final line = '${h.user}@${h.address}${h.port == 0 || h.port == def ? '' : ':${h.port}'}';
  return isRdp(h) && h.gateway.address.isNotEmpty ? '$line ${tr('via', 'через')} ${h.gateway.address}' : line;
}

String authLabel(Host h) => switch (h.auth) {
  _ when isRdp(h) => tr('password', 'пароль'),
  Host_Auth.KEY => tr('pasted key', 'свой ключ'),
  Host_Auth.AGENT => 'ssh-agent',
  Host_Auth.SAFE_KEY => tr('Shard key', 'ключ Shard'),
  _ => tr('password', 'пароль'),
};

/// Text style for a host's address in lists.
TextStyle get hostLineStyle => HmText.body.copyWith(color: HmColors.muted);
