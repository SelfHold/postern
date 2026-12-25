import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../core/theme/layout.dart';
import '../../core/theme/typography.dart';
import '../../data/core.dart';
import '../../data/rpc/gen/postern.pb.dart' as pb;
import '../../data/sessions.dart';
import '../common/hm.dart';
import '../files/files_screen.dart';
import '../shell/app_shell.dart';
import 'host_editor.dart';
import 'trust.dart';
import 'vm.dart';

/// Opens a terminal to [h], or its desktop for an RDP host (after the
/// host key or certificate check). A host with a VM on this device gets
/// it started first.
Future<void> openSession(BuildContext context, Host h) async {
  if (!await ensureVmReady(context, h)) return;
  if (!context.mounted || !await ensureTrusted(context, h)) return;
  sessions.open(core.host(h.id) ?? h);
  if (context.mounted) AppShell.go(context, Section.terminal);
}

/// Reads an .rdp file into a new host and opens it in the editor.
Future<void> importRdp(BuildContext context) async {
  final XFile? f;
  try {
    f = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(label: 'RDP', extensions: ['rdp']),
        XTypeGroup(label: tr('All files', 'Все файлы')),
      ],
    );
  } catch (e) {
    Toasts.error(tr('Could not open the file', 'Не удалось открыть файл'), '$e');
    return;
  }
  if (f == null) return;
  try {
    if (await f.length() > 1 << 20) throw tr('The file is too large for an .rdp file', 'Файл слишком велик для .rdp');
    final r = await core.api.importRdpFile(pb.RdpFile(name: f.name, data: await f.readAsBytes()));
    if (context.mounted) await editHost(context, r.host, r.unsupported);
  } catch (e) {
    Toasts.error(tr('Could not import ${f.name}', 'Не удалось импортировать ${f.name}'), e is String ? e : errorText(e));
  }
}

/// Shows [h] in the right panel of the file manager: an SSH host's files,
/// an RDP host's exchange folder (its drive "Postern" in the session).
Future<void> openFiles(BuildContext context, Host h) async {
  if (!isRdp(h) && !await ensureTrusted(context, h)) return;
  files.showHost(h.id);
  if (context.mounted) AppShell.go(context, Section.files);
}

class HostsScreen extends StatefulWidget {
  const HostsScreen({super.key});

  @override
  State<HostsScreen> createState() => _HostsScreenState();
}

class _HostsScreenState extends State<HostsScreen> {
  final _q = TextEditingController();

  Future<void> _delete(Host h) async {
    final shared = core.sync.sharedServers;
    final ok = await confirm(
      context,
      title: tr('Delete ${h.name}?', 'Удалить ${h.name}?'),
      message: shared
          ? tr(
              'The server is removed from Shard\'s shared list: your other devices and Cellar lose it too.',
              'Сервер удалится из общего списка Shard: он пропадёт и на других устройствах, и в Cellar.',
            )
          : tr('The host is removed on every synced device.', 'Хост удалится на всех синхронизированных устройствах.'),
      action: tr('Delete', 'Удалить'),
      destructive: true,
    );
    if (!ok) return;
    try {
      await core.api.deleteHost(pb.HostRef(id: h.id));
      await core.refresh();
    } catch (e) {
      Toasts.error(tr('Could not delete', 'Не удалось удалить'), errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hm = Hm.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([core, _q]),
      builder: (context, _) {
        final q = _q.text.trim().toLowerCase();
        final items = core.hosts.where((h) => q.isEmpty || '${h.name} ${h.group} ${h.address} ${h.user} ${h.notes}'.toLowerCase().contains(q)).toList();
        return HmPage(
          onRefresh: core.refresh,
          children: [
            if (!hm.mobile) HmPageTitle(tr('Hosts', 'Хосты')),
            if (core.sync.phase == SyncState_Phase.OFF && core.sync.available)
              HmBanner(
                tr(
                  'Shard is on this device: switch sync on to have these hosts on every device.',
                  'На устройстве есть Shard: включите синхронизацию, чтобы хосты были на всех устройствах.',
                ),
                action: HmButton(tr('Set up', 'Настроить'), small: true, onPressed: () => AppShell.go(context, Section.sync)),
              ),
            HmTable<Host>(
              items: items,
              search: HmSearchField(controller: _q, placeholder: tr('Search hosts', 'Поиск хостов')),
              controls: [
                HmButton(tr('Import .rdp', 'Импорт .rdp'), icon: Icons.file_open_outlined, onPressed: () => importRdp(context)),
                HmButton(tr('Add host', 'Добавить хост'), icon: Icons.add, variant: HmVariant.primary, onPressed: () => editHost(context)),
              ],
              onRefresh: core.refresh,
              emptyText: core.hosts.isEmpty ? tr('No hosts yet', 'Хостов пока нет') : null,
              emptyIcon: Icons.dns_outlined,
              emptyAction: core.hosts.isEmpty ? HmButton(tr('Add host', 'Добавить хост'), icon: Icons.add, onPressed: () => editHost(context)) : null,
              onTap: (h) => openSession(context, h),
              columns: [
                HmColumn(
                  label: tr('Name', 'Название'),
                  flex: 2,
                  sortKey: (h) => h.name.toLowerCase(),
                  cell: (h) => Row(
                    children: [
                      isRdp(h) ? const HmBadge('RDP', tone: HmTone.info) : const HmBadge('SSH', tone: HmTone.ok),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(h.name, style: HmText.bodyStrong, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
                HmColumn(
                  label: tr('Group', 'Группа'),
                  sortKey: (h) => h.group.toLowerCase(),
                  cardIf: (h) => h.group.isNotEmpty,
                  cell: (h) => h.group.isEmpty ? const SizedBox() : Align(alignment: Alignment.centerLeft, child: HmBadge(h.group)),
                ),
                HmColumn(
                  label: tr('Address', 'Адрес'),
                  flex: 3,
                  sortKey: (h) => h.address,
                  cell: (h) => Text(hostLine(h), style: hostLineStyle, overflow: TextOverflow.ellipsis),
                ),
                HmColumn(
                  label: tr('Login', 'Вход'),
                  sortKey: (h) => h.auth.value,
                  cell: (h) => Text(authLabel(h), style: HmText.small),
                ),
                HmColumn(
                  label: tr('Server key', 'Ключ сервера'),
                  flex: 2,
                  mobile: false,
                  cell: (h) => Align(
                    alignment: Alignment.centerLeft,
                    child: h.hostKeys.isEmpty
                        ? HmBadge(tr('not checked', 'не проверен'), tone: HmTone.warning)
                        : HmBadge(isRdp(h) ? tr('certificate trusted', 'сертификат доверен') : tr('trusted', 'доверен'), tone: HmTone.ok),
                  ),
                ),
                // The VM's state, right before the power buttons; only when some host has a VM.
                if (core.hosts.any((h) => core.vm(h.id) != null))
                  HmColumn(
                    label: tr('VM', 'ВМ'),
                    width: 150,
                    cardIf: (h) => core.vm(h.id) != null,
                    cell: (h) => Align(
                      alignment: Alignment.centerRight,
                      child: switch (core.vm(h.id)) {
                        final v? => vmBadge(v),
                        null => const SizedBox(),
                      },
                    ),
                  ),
              ],
              actions: (h) => [
                if (isRdp(h))
                  HmActionButton(
                    icon: Icons.desktop_windows_outlined,
                    label: tr('Desktop', 'Рабочий стол'),
                    kind: HmAction.success,
                    onPressed: () => openSession(context, h),
                  )
                else
                  HmActionButton(icon: Icons.terminal, label: tr('Terminal', 'Терминал'), kind: HmAction.success, onPressed: () => openSession(context, h)),
                if (core.vm(h.id) case final v?) ...vmActions(context, h, v),
                HmActionButton(
                  icon: Icons.folder_copy_outlined,
                  // An RDP host's exchange folder is the drive "Postern" in its sessions.
                  label: isRdp(h) ? tr('Exchange folder', 'Папка обмена') : tr('Files', 'Файлы'),
                  kind: HmAction.neutral,
                  onPressed: () => openFiles(context, h),
                ),
                HmActionButton(icon: Icons.edit_outlined, label: tr('Edit', 'Изменить'), onPressed: () => editHost(context, h)),
                HmActionButton(icon: Icons.delete_outline, label: tr('Delete', 'Удалить'), kind: HmAction.delete, onPressed: () => _delete(h)),
              ],
            ),
          ],
        );
      },
    );
  }
}
