import 'package:flutter/material.dart';
import 'package:grpc/grpc.dart';

import '../../core/i18n.dart';
import '../../data/core.dart';
import '../../data/rpc/gen/postern.pb.dart' as pb;
import '../common/hm.dart';

/// How long connecting waits for a VM's desktop: a boot, plus the time to
/// type a disk passphrase in QEMU's window.
const vmDesktopWait = Duration(minutes: 5);

/// Makes sure the VM behind [h] (if it has one on this device) runs and its
/// desktop answers; starts it when it is off. False: it did not come up
/// (the reason is shown).
Future<bool> ensureVmReady(BuildContext context, Host h) async {
  final v = core.vm(h.id);
  if (v == null) return true;
  try {
    if (v.state == Vm_State.STOPPED) {
      await core.api.powerVm(pb.PowerRequest(hostId: h.id, action: pb.PowerRequest_Action.START));
      Toasts.show(
        tr('Starting ${h.name}…', 'Запуск ${h.name}…'),
        detail: v.config.diskPassphraseSet
            ? tr('Postern types the disk passphrase when GRUB asks.', 'Postern введёт пароль диска, когда GRUB спросит.')
            : v.config.window
            ? tr('Type the disk passphrase in QEMU\'s window if it asks.', 'Если спросит пароль диска — введите его в окне QEMU.')
            : tr('The desktop opens when the VM has booted.', 'Рабочий стол откроется, когда ВМ загрузится.'),
      );
    }
    await core.api.waitVm(
      pb.HostRef(id: h.id),
      options: CallOptions(timeout: vmDesktopWait),
    );
    return true;
  } catch (e) {
    final hint = e is GrpcError && e.code == StatusCode.deadlineExceeded && !v.config.window && !v.config.diskPassphraseSet
        ? tr(
            ' If its disk is encrypted, turn on "Show QEMU\'s window" to type the passphrase at boot.',
            ' Если диск зашифрован, включите «Показывать окно QEMU», чтобы ввести пароль при загрузке.',
          )
        : '';
    final why = core.vm(h.id)?.error ?? '';
    Toasts.error(tr('${h.name}: the VM\'s desktop is not available', '${h.name}: рабочий стол ВМ недоступен'), why.isNotEmpty ? why : '${errorText(e)}$hint');
    return false;
  }
}

/// Starts, stops or restarts the VM behind [h].
Future<void> powerVm(BuildContext context, Host h, pb.PowerRequest_Action action) async {
  if (action == pb.PowerRequest_Action.FORCE_STOP) {
    final ok = await confirm(
      context,
      title: tr('Force stop ${h.name}?', 'Принудительно остановить ${h.name}?'),
      message: tr(
        'QEMU ends at once, like pulling the plug: unsaved work in the VM is lost.',
        'QEMU завершится сразу, как при отключении питания: несохранённое в ВМ пропадёт.',
      ),
      action: tr('Force stop', 'Остановить'),
      destructive: true,
    );
    if (!ok) return;
  }
  try {
    final v = await core.api.powerVm(pb.PowerRequest(hostId: h.id, action: action));
    await core.refresh();
    if (v.error.isNotEmpty) Toasts.error(tr('${h.name}: the VM did not start', '${h.name}: ВМ не запустилась'), v.error);
  } catch (e) {
    Toasts.error(tr('${h.name}: the VM did not answer', '${h.name}: ВМ не ответила'), errorText(e));
  }
}

/// The state of a VM as a badge.
Widget vmBadge(Vm v) {
  if (v.error.isNotEmpty && v.state == Vm_State.STOPPED) return HmBadge(tr('VM failed', 'ВМ: ошибка'), tone: HmTone.error);
  return switch (v.state) {
    Vm_State.RUNNING => HmBadge(tr('VM on', 'ВМ вкл.'), tone: HmTone.ok),
    Vm_State.STOPPING => HmBadge(tr('VM stopping', 'ВМ выключается'), tone: HmTone.warning),
    Vm_State.PAUSED => HmBadge(tr('VM paused', 'ВМ на паузе'), tone: HmTone.warning),
    _ => HmBadge(tr('VM off', 'ВМ выкл.')),
  };
}

/// The power actions of a VM for the host list.
List<Widget> vmActions(BuildContext context, Host h, Vm v) {
  HmActionButton act(IconData icon, String label, HmAction kind, pb.PowerRequest_Action a) =>
      HmActionButton(icon: icon, label: label, kind: kind, onPressed: () => powerVm(context, h, a));
  return switch (v.state) {
    Vm_State.STOPPED => [act(Icons.play_arrow, tr('Start VM', 'Запустить ВМ'), HmAction.success, pb.PowerRequest_Action.START)],
    Vm_State.STOPPING => [
      act(Icons.dangerous_outlined, tr('Force stop VM', 'Остановить ВМ принудительно'), HmAction.delete, pb.PowerRequest_Action.FORCE_STOP),
    ],
    _ => [
      act(Icons.power_settings_new, tr('Shut down VM', 'Выключить ВМ'), HmAction.warning, pb.PowerRequest_Action.STOP),
      act(Icons.restart_alt, tr('Restart VM', 'Перезапустить ВМ'), HmAction.neutral, pb.PowerRequest_Action.RESTART),
    ],
  };
}
