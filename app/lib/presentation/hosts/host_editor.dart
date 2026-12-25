import 'dart:io';

import 'package:file_selector/file_selector.dart';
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
  late bool _sound = !_h.soundOff;
  late bool _microphone = _h.microphone;

  // The VM behind an RDP host: this device's own setting, not synced.
  late final pb.Vm? _vm = _h.id.isEmpty ? null : core.vm(_h.id);
  late bool _vmOn = _vm != null;
  late final _vmDisk = TextEditingController(text: _vm?.config.disk ?? '');
  late final _vmMemory = TextEditingController(text: '${_vm?.config.memoryMib ?? 4096}');
  late final _vmCpus = TextEditingController(text: '${_vm?.config.cpus ?? 2}');
  late final _vmVars = TextEditingController(text: _vm?.config.uefiVars ?? '');
  late final _vmGuestPort = TextEditingController(text: '${_vm?.config.guestPort ?? 3389}');
  late final _vmExtra = TextEditingController(text: _vm?.config.extraArgs ?? '');
  late bool _vmWindow = _vm?.config.window ?? false;
  late bool _vmShare = _vm?.config.share ?? true;
  late bool _vmBios = _vm?.config.bios ?? false;
  // Write-only: empty keeps the passphrase the VM has.
  final _vmPass = TextEditingController();
  bool _vmForgetPass = false;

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
    final withVm = _rdp && _vmOn;
    final vmConfig = withVm ? _vmConfig() : null;
    if (withVm && vmConfig == null) return;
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
      h.soundOff = !_sound;
      h.microphone = _microphone;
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
      h.clearSoundOff();
      h.clearMicrophone();
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      // A VM switched off goes first: a running one refuses, and then
      // nothing is saved.
      if (!withVm && core.vm(h.id) != null) await core.api.removeVm(pb.HostRef(id: h.id));
      final saved = await core.api.saveHost(h);
      // Saving again after a VM error must not make a second host.
      _h.id = saved.id;
      if (vmConfig != null) await core.api.saveVm(pb.Vm(hostId: saved.id, config: vmConfig));
      await core.refresh();
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The VM settings from the form; null: a field is wrong (shown).
  pb.VmConfig? _vmConfig() {
    final memory = int.tryParse(_vmMemory.text.trim());
    final cpus = int.tryParse(_vmCpus.text.trim());
    final guestPort = int.tryParse(_vmGuestPort.text.trim());
    final why = switch (()) {
      _ when _vmDisk.text.trim().isEmpty => tr('Pick the VM\'s disk image', 'Выберите образ диска ВМ'),
      _ when memory == null || memory < 256 => tr('Memory must be at least 256 MiB', 'Память — не меньше 256 МиБ'),
      _ when cpus == null || cpus < 1 || cpus > 256 => tr('CPUs must be 1–256', 'Процессоров — от 1 до 256'),
      _ when guestPort == null || guestPort < 1 || guestPort > 65535 => tr('The guest port must be 1–65535', 'Порт в ВМ должен быть 1–65535'),
      _ when !_isLoopback(_address.text) => tr(
        'A VM is reached on this device: set the address to 127.0.0.1',
        'ВМ доступна на этом устройстве: укажите адрес 127.0.0.1',
      ),
      _ => null,
    };
    if (why != null) {
      setState(() => _error = why);
      return null;
    }
    return pb.VmConfig(
      disk: _vmDisk.text.trim(),
      memoryMib: memory,
      cpus: cpus,
      window: _vmWindow,
      share: _vmShare,
      bios: _vmBios,
      uefiVars: _vmBios ? '' : _vmVars.text.trim(),
      guestPort: guestPort,
      extraArgs: _vmExtra.text.trim(),
      diskPassphrase: _vmForgetPass ? '' : (_vmPass.text.isEmpty ? null : _vmPass.text),
    );
  }

  static bool _isLoopback(String a) => const {'127.0.0.1', 'localhost', '::1', '[::1]'}.contains(a.trim().toLowerCase());

  Future<void> _pickFile(TextEditingController into, List<XTypeGroup> types) async {
    try {
      final f = await openFile(
        acceptedTypeGroups: [
          ...types,
          XTypeGroup(label: tr('All files', 'Все файлы')),
        ],
      );
      if (f != null) setState(() => into.text = f.path);
    } catch (e) {
      Toasts.error(tr('Could not open the file', 'Не удалось открыть файл'), '$e');
    }
  }

  void _toggleVm(bool on) => setState(() {
    _vmOn = on;
    // QEMU forwards a port of this device to the guest.
    if (on && _address.text.trim().isEmpty) _address.text = '127.0.0.1';
    if (on && _port.text.trim().isEmpty) _port.text = '3390';
  });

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
    HmToggleRow(
      label: tr('Play sound here', 'Воспроизводить звук здесь'),
      hint: tr('Off: the remote desktop is silent.', 'Выключено: удалённый рабочий стол без звука.'),
      value: _sound,
      onChanged: (v) => setState(() => _sound = v),
    ),
    HmToggleRow(
      label: tr('Use this microphone', 'Использовать этот микрофон'),
      hint: tr(
        'Programs on the remote desktop can record from it while the session is open.',
        'Программы на удалённом рабочем столе могут записывать с него, пока открыт сеанс.',
      ),
      value: _microphone,
      onChanged: (v) => setState(() => _microphone = v),
    ),
    SizedBox(height: hm.gapSm),
    HmTextField(label: tr('Notes', 'Заметки'), controller: _notes),
    SizedBox(height: hm.gapSm),
    ..._vmFields(hm),
  ];

  /// A file path with a Choose button: label and hint around the row, so
  /// the button lines up with the input itself.
  Widget _pathField(
    Hm hm, {
    required String label,
    required TextEditingController controller,
    required List<XTypeGroup> types,
    String? placeholder,
    String? hint,
    bool required = false,
  }) => HmFormField(
    label: label,
    required: required,
    hint: hint,
    child: Row(
      children: [
        Expanded(
          child: HmTextField(label: label, showLabel: false, controller: controller, identifier: true, placeholder: placeholder),
        ),
        SizedBox(width: hm.gapSm),
        HmButton(tr('Choose', 'Выбрать'), icon: Icons.folder_open_outlined, variant: HmVariant.neutral, onPressed: () => _pickFile(controller, types)),
      ],
    ),
  );

  List<Widget> _vmPassFields(Hm hm) {
    final has = _vm?.config.diskPassphraseSet ?? false;
    final shard = core.sync.enabled;
    return [
      if (!_vmForgetPass)
        HmTextField(
          label: tr('Disk passphrase', 'Пароль диска'),
          controller: _vmPass,
          password: true,
          placeholder: has ? tr('set — leave empty to keep it', 'задан — оставьте пустым, чтобы не менять') : tr('none', 'нет'),
          hint: shard
              ? tr(
                  'Typed at GRUB\'s prompt over the VM\'s serial console, kept sealed with Shard\'s key. In the guest\'s /etc/default/grub: '
                      'GRUB_TERMINAL_INPUT="console serial" and GRUB_SERIAL_COMMAND="serial --unit=0 --speed=115200".',
                  'Вводится в запрос GRUB через последовательную консоль ВМ, хранится запечатанным ключом Shard. В /etc/default/grub гостя: '
                      'GRUB_TERMINAL_INPUT="console serial" и GRUB_SERIAL_COMMAND="serial --unit=0 --speed=115200".',
                )
              : tr(
                  'Needs Shard sync: the passphrase is kept sealed with Shard\'s key.',
                  'Нужна синхронизация с Shard: пароль хранится запечатанным ключом Shard.',
                ),
        ),
      if (has)
        HmToggleRow(label: tr('Forget the disk passphrase', 'Забыть пароль диска'), value: _vmForgetPass, onChanged: (v) => setState(() => _vmForgetPass = v)),
      SizedBox(height: hm.gapSm),
    ];
  }

  List<Widget> _vmFields(Hm hm) {
    final unavailable = core.vmsUnavailable;
    final canRun = unavailable.isEmpty;
    return [
      HmToggleRow(
        label: tr('Virtual machine on this device (QEMU)', 'Виртуальная машина на этом устройстве (QEMU)'),
        hint: canRun
            ? tr(
                'Postern starts and stops it; QEMU forwards the port above to the guest\'s RDP. Kept on this device only, not synced.',
                'Postern запускает и останавливает её; QEMU пробрасывает порт выше на RDP гостя. Хранится только на этом устройстве.',
              )
            : unavailable,
        value: _vmOn,
        onChanged: canRun || _vmOn ? _toggleVm : null,
      ),
      if (_vmOn) ...[
        SizedBox(height: hm.gapSm),
        _pathField(
          hm,
          label: tr('Disk image', 'Образ диска'),
          controller: _vmDisk,
          required: true,
          placeholder: '/home/me/vm/disk.qcow2',
          types: [
            XTypeGroup(label: tr('Disk images', 'Образы дисков'), extensions: const ['qcow2', 'img', 'raw']),
          ],
        ),
        SizedBox(height: hm.gapSm),
        _row(hm, [
          HmTextField(
            label: tr('Memory, MiB', 'Память, МиБ'),
            controller: _vmMemory,
            keyboard: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          HmTextField(
            label: tr('CPUs', 'Процессоры'),
            controller: _vmCpus,
            keyboard: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          HmTextField(
            label: tr('RDP port in the guest', 'Порт RDP в ВМ'),
            controller: _vmGuestPort,
            keyboard: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly],
          ),
        ]),
        HmToggleRow(
          label: tr('Show QEMU\'s window', 'Показывать окно QEMU'),
          hint: tr(
            'To type an encrypted disk\'s passphrase at boot. Closing the window turns the VM off.',
            'Чтобы ввести пароль зашифрованного диска при загрузке. Закрытие окна выключает ВМ.',
          ),
          value: _vmWindow,
          onChanged: (v) => setState(() => _vmWindow = v),
        ),
        HmToggleRow(
          label: tr('Share the exchange folder with the guest', 'Открыть папку обмена гостю'),
          hint: tr(
            'In the guest: mount -t 9p -o trans=virtio,version=9p2000.L postern /mnt/postern',
            'В госте: mount -t 9p -o trans=virtio,version=9p2000.L postern /mnt/postern',
          ),
          value: _vmShare,
          onChanged: (v) => setState(() => _vmShare = v),
        ),
        HmToggleRow(
          label: tr('Boot with BIOS instead of UEFI', 'Загрузка через BIOS, а не UEFI'),
          value: _vmBios,
          onChanged: (v) => setState(() => _vmBios = v),
        ),
        if (!_vmBios) ...[
          SizedBox(height: hm.gapSm),
          _pathField(
            hm,
            label: tr('UEFI variable store', 'Хранилище переменных UEFI'),
            controller: _vmVars,
            placeholder: tr('empty: Postern keeps its own', 'пусто: своё у Postern'),
            hint: tr(
              'A VM installed with another tool keeps its boot entry there (vars.fd).',
              'ВМ, установленная другим инструментом, хранит там свою запись загрузки (vars.fd).',
            ),
            types: const [
              XTypeGroup(label: 'UEFI', extensions: ['fd']),
            ],
          ),
        ],
        SizedBox(height: hm.gapSm),
        ..._vmPassFields(hm),
        HmTextField(
          label: tr('More QEMU arguments', 'Доп. аргументы QEMU'),
          controller: _vmExtra,
          identifier: true,
          placeholder: '-device usb-tablet',
          hint: tr('Split at spaces, no quoting.', 'Разделяются пробелами, без кавычек.'),
        ),
        if (_vm != null && _vm.state != Vm_State.STOPPED) ...[
          SizedBox(height: hm.gapSm),
          HmBanner(tr('Changes apply at the VM\'s next start.', 'Изменения применятся при следующем запуске ВМ.')),
        ],
        SizedBox(height: hm.gapSm),
      ],
    ];
  }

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
