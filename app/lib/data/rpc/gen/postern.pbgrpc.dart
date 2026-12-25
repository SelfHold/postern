// This is a generated file - do not edit.
//
// Generated from postern.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:grpc/service_api.dart' as $grpc;
import 'package:protobuf/protobuf.dart' as $pb;

import 'postern.pb.dart' as $0;

export 'postern.pb.dart';

@$pb.GrpcServiceName('selfhold.postern.v1.Core')
class CoreClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  CoreClient(super.channel, {super.options, super.interceptors});

  /// State: versions and Shard status.
  $grpc.ResponseFuture<$0.State> getState(
    $0.Empty request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getState, request, options: options);
  }

  /// Events streams changes (hosts, sync state).
  $grpc.ResponseStream<$0.Event> events(
    $0.Empty request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(_$events, $async.Stream.fromIterable([request]),
        options: options);
  }

  /// --- hosts (synced through Shard when sync is on) -------------------
  $grpc.ResponseFuture<$0.HostList> listHosts(
    $0.Empty request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listHosts, request, options: options);
  }

  /// SaveHost creates (id = "") or replaces a host.
  $grpc.ResponseFuture<$0.Host> saveHost(
    $0.Host request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$saveHost, request, options: options);
  }

  $grpc.ResponseFuture<$0.Empty> deleteHost(
    $0.HostRef request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$deleteHost, request, options: options);
  }

  /// ImportRdpFile reads an .rdp file into a host to edit and save (it is
  /// not saved here).
  $grpc.ResponseFuture<$0.RdpImport> importRdpFile(
    $0.RdpFile request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$importRdpFile, request, options: options);
  }

  /// ProbeHostKey connects and returns the server's key (RDP: its TLS
  /// certificate), compared with the keys the host has on record.
  $grpc.ResponseFuture<$0.HostKey> probeHostKey(
    $0.HostRef request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$probeHostKey, request, options: options);
  }

  /// TrustHostKey records the key (authorized_keys format; RDP: "x509
  /// SHA256:...") on the host.
  $grpc.ResponseFuture<$0.Host> trustHostKey(
    $0.TrustRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$trustHostKey, request, options: options);
  }

  /// --- terminal -------------------------------------------------------
  /// Shell: the first message is `open`; then data and resizes. The core
  /// answers `opened`, then data, and `closed` at the end.
  $grpc.ResponseStream<$0.ShellOut> shell(
    $async.Stream<$0.ShellIn> request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(_$shell, request, options: options);
  }

  /// --- remote desktop (RDP hosts) -------------------------------------
  /// Desktop: the first message is `open`; then pointer and key input. The
  /// core answers `opened` with the desktop size, then frames, `resized`
  /// when the server changes the size, and `closed` at the end.
  $grpc.ResponseStream<$0.DesktopOut> desktop(
    $async.Stream<$0.DesktopIn> request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(_$desktop, request, options: options);
  }

  /// --- virtual machines (RDP hosts with a QEMU VM on this device) ------
  /// A VM's settings are this device's own, never synced. QEMU forwards
  /// 127.0.0.1 at the host's port to the guest's RDP port, so Desktop
  /// connects to it like to any RDP host.
  $grpc.ResponseFuture<$0.VmList> listVms(
    $0.Empty request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listVms, request, options: options);
  }

  /// SaveVm sets the VM of an RDP host whose address is 127.0.0.1.
  $grpc.ResponseFuture<$0.Vm> saveVm(
    $0.Vm request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$saveVm, request, options: options);
  }

  /// RemoveVm forgets the VM (not its disk); it must be stopped.
  $grpc.ResponseFuture<$0.Empty> removeVm(
    $0.HostRef request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$removeVm, request, options: options);
  }

  $grpc.ResponseFuture<$0.Vm> powerVm(
    $0.PowerRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$powerVm, request, options: options);
  }

  /// WaitVm returns once the guest's RDP server answers; it fails when the
  /// VM stops. The call's deadline bounds the wait.
  $grpc.ResponseFuture<$0.Vm> waitVm(
    $0.HostRef request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$waitVm, request, options: options);
  }

  /// --- files (side "" = this device, otherwise a host id) -------------
  $grpc.ResponseFuture<$0.DirListing> listDir(
    $0.DirRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listDir, request, options: options);
  }

  $grpc.ResponseFuture<$0.Empty> makeDir(
    $0.PathRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$makeDir, request, options: options);
  }

  $grpc.ResponseFuture<$0.Empty> remove(
    $0.PathsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$remove, request, options: options);
  }

  $grpc.ResponseFuture<$0.Empty> rename(
    $0.RenameRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$rename, request, options: options);
  }

  /// Transfer copies (or moves) files and folders between two sides and
  /// reports progress; cancelling the call stops it.
  $grpc.ResponseStream<$0.TransferProgress> transfer(
    $0.TransferRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$transfer, $async.Stream.fromIterable([request]),
        options: options);
  }

  /// --- Shard ------------------------------------------------------
  /// EnableSync asks Shard for pairing (if needed) and returns the code
  /// to show; the result comes as a SYNC event.
  $grpc.ResponseFuture<$0.SyncState> enableSync(
    $0.Empty request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$enableSync, request, options: options);
  }

  $grpc.ResponseFuture<$0.SyncState> disableSync(
    $0.Empty request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$disableSync, request, options: options);
  }

  /// SyncNow pushes local changes and pulls remote ones.
  $grpc.ResponseFuture<$0.SyncState> syncNow(
    $0.Empty request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$syncNow, request, options: options);
  }

  /// RequestAccess asks Shard (while paired) for the shared server list
  /// and the SSH keys of its safe; the code to show comes back.
  $grpc.ResponseFuture<$0.SyncState> requestAccess(
    $0.Empty request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$requestAccess, request, options: options);
  }

  /// SafeKeys lists the SSH keys of Shard's password safe (public part
  /// only); needs sync on and the "ssh_keys" permission in Shard.
  $grpc.ResponseFuture<$0.SafeKeyList> safeKeys(
    $0.Empty request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$safeKeys, request, options: options);
  }

  // method descriptors

  static final _$getState = $grpc.ClientMethod<$0.Empty, $0.State>(
      '/selfhold.postern.v1.Core/GetState',
      ($0.Empty value) => value.writeToBuffer(),
      $0.State.fromBuffer);
  static final _$events = $grpc.ClientMethod<$0.Empty, $0.Event>(
      '/selfhold.postern.v1.Core/Events',
      ($0.Empty value) => value.writeToBuffer(),
      $0.Event.fromBuffer);
  static final _$listHosts = $grpc.ClientMethod<$0.Empty, $0.HostList>(
      '/selfhold.postern.v1.Core/ListHosts',
      ($0.Empty value) => value.writeToBuffer(),
      $0.HostList.fromBuffer);
  static final _$saveHost = $grpc.ClientMethod<$0.Host, $0.Host>(
      '/selfhold.postern.v1.Core/SaveHost',
      ($0.Host value) => value.writeToBuffer(),
      $0.Host.fromBuffer);
  static final _$deleteHost = $grpc.ClientMethod<$0.HostRef, $0.Empty>(
      '/selfhold.postern.v1.Core/DeleteHost',
      ($0.HostRef value) => value.writeToBuffer(),
      $0.Empty.fromBuffer);
  static final _$importRdpFile = $grpc.ClientMethod<$0.RdpFile, $0.RdpImport>(
      '/selfhold.postern.v1.Core/ImportRdpFile',
      ($0.RdpFile value) => value.writeToBuffer(),
      $0.RdpImport.fromBuffer);
  static final _$probeHostKey = $grpc.ClientMethod<$0.HostRef, $0.HostKey>(
      '/selfhold.postern.v1.Core/ProbeHostKey',
      ($0.HostRef value) => value.writeToBuffer(),
      $0.HostKey.fromBuffer);
  static final _$trustHostKey = $grpc.ClientMethod<$0.TrustRequest, $0.Host>(
      '/selfhold.postern.v1.Core/TrustHostKey',
      ($0.TrustRequest value) => value.writeToBuffer(),
      $0.Host.fromBuffer);
  static final _$shell = $grpc.ClientMethod<$0.ShellIn, $0.ShellOut>(
      '/selfhold.postern.v1.Core/Shell',
      ($0.ShellIn value) => value.writeToBuffer(),
      $0.ShellOut.fromBuffer);
  static final _$desktop = $grpc.ClientMethod<$0.DesktopIn, $0.DesktopOut>(
      '/selfhold.postern.v1.Core/Desktop',
      ($0.DesktopIn value) => value.writeToBuffer(),
      $0.DesktopOut.fromBuffer);
  static final _$listVms = $grpc.ClientMethod<$0.Empty, $0.VmList>(
      '/selfhold.postern.v1.Core/ListVms',
      ($0.Empty value) => value.writeToBuffer(),
      $0.VmList.fromBuffer);
  static final _$saveVm = $grpc.ClientMethod<$0.Vm, $0.Vm>(
      '/selfhold.postern.v1.Core/SaveVm',
      ($0.Vm value) => value.writeToBuffer(),
      $0.Vm.fromBuffer);
  static final _$removeVm = $grpc.ClientMethod<$0.HostRef, $0.Empty>(
      '/selfhold.postern.v1.Core/RemoveVm',
      ($0.HostRef value) => value.writeToBuffer(),
      $0.Empty.fromBuffer);
  static final _$powerVm = $grpc.ClientMethod<$0.PowerRequest, $0.Vm>(
      '/selfhold.postern.v1.Core/PowerVm',
      ($0.PowerRequest value) => value.writeToBuffer(),
      $0.Vm.fromBuffer);
  static final _$waitVm = $grpc.ClientMethod<$0.HostRef, $0.Vm>(
      '/selfhold.postern.v1.Core/WaitVm',
      ($0.HostRef value) => value.writeToBuffer(),
      $0.Vm.fromBuffer);
  static final _$listDir = $grpc.ClientMethod<$0.DirRequest, $0.DirListing>(
      '/selfhold.postern.v1.Core/ListDir',
      ($0.DirRequest value) => value.writeToBuffer(),
      $0.DirListing.fromBuffer);
  static final _$makeDir = $grpc.ClientMethod<$0.PathRequest, $0.Empty>(
      '/selfhold.postern.v1.Core/MakeDir',
      ($0.PathRequest value) => value.writeToBuffer(),
      $0.Empty.fromBuffer);
  static final _$remove = $grpc.ClientMethod<$0.PathsRequest, $0.Empty>(
      '/selfhold.postern.v1.Core/Remove',
      ($0.PathsRequest value) => value.writeToBuffer(),
      $0.Empty.fromBuffer);
  static final _$rename = $grpc.ClientMethod<$0.RenameRequest, $0.Empty>(
      '/selfhold.postern.v1.Core/Rename',
      ($0.RenameRequest value) => value.writeToBuffer(),
      $0.Empty.fromBuffer);
  static final _$transfer =
      $grpc.ClientMethod<$0.TransferRequest, $0.TransferProgress>(
          '/selfhold.postern.v1.Core/Transfer',
          ($0.TransferRequest value) => value.writeToBuffer(),
          $0.TransferProgress.fromBuffer);
  static final _$enableSync = $grpc.ClientMethod<$0.Empty, $0.SyncState>(
      '/selfhold.postern.v1.Core/EnableSync',
      ($0.Empty value) => value.writeToBuffer(),
      $0.SyncState.fromBuffer);
  static final _$disableSync = $grpc.ClientMethod<$0.Empty, $0.SyncState>(
      '/selfhold.postern.v1.Core/DisableSync',
      ($0.Empty value) => value.writeToBuffer(),
      $0.SyncState.fromBuffer);
  static final _$syncNow = $grpc.ClientMethod<$0.Empty, $0.SyncState>(
      '/selfhold.postern.v1.Core/SyncNow',
      ($0.Empty value) => value.writeToBuffer(),
      $0.SyncState.fromBuffer);
  static final _$requestAccess = $grpc.ClientMethod<$0.Empty, $0.SyncState>(
      '/selfhold.postern.v1.Core/RequestAccess',
      ($0.Empty value) => value.writeToBuffer(),
      $0.SyncState.fromBuffer);
  static final _$safeKeys = $grpc.ClientMethod<$0.Empty, $0.SafeKeyList>(
      '/selfhold.postern.v1.Core/SafeKeys',
      ($0.Empty value) => value.writeToBuffer(),
      $0.SafeKeyList.fromBuffer);
}

@$pb.GrpcServiceName('selfhold.postern.v1.Core')
abstract class CoreServiceBase extends $grpc.Service {
  $core.String get $name => 'selfhold.postern.v1.Core';

  CoreServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.Empty, $0.State>(
        'GetState',
        getState_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Empty.fromBuffer(value),
        ($0.State value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Empty, $0.Event>(
        'Events',
        events_Pre,
        false,
        true,
        ($core.List<$core.int> value) => $0.Empty.fromBuffer(value),
        ($0.Event value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Empty, $0.HostList>(
        'ListHosts',
        listHosts_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Empty.fromBuffer(value),
        ($0.HostList value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Host, $0.Host>(
        'SaveHost',
        saveHost_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Host.fromBuffer(value),
        ($0.Host value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.HostRef, $0.Empty>(
        'DeleteHost',
        deleteHost_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.HostRef.fromBuffer(value),
        ($0.Empty value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.RdpFile, $0.RdpImport>(
        'ImportRdpFile',
        importRdpFile_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.RdpFile.fromBuffer(value),
        ($0.RdpImport value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.HostRef, $0.HostKey>(
        'ProbeHostKey',
        probeHostKey_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.HostRef.fromBuffer(value),
        ($0.HostKey value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.TrustRequest, $0.Host>(
        'TrustHostKey',
        trustHostKey_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.TrustRequest.fromBuffer(value),
        ($0.Host value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ShellIn, $0.ShellOut>(
        'Shell',
        shell,
        true,
        true,
        ($core.List<$core.int> value) => $0.ShellIn.fromBuffer(value),
        ($0.ShellOut value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.DesktopIn, $0.DesktopOut>(
        'Desktop',
        desktop,
        true,
        true,
        ($core.List<$core.int> value) => $0.DesktopIn.fromBuffer(value),
        ($0.DesktopOut value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Empty, $0.VmList>(
        'ListVms',
        listVms_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Empty.fromBuffer(value),
        ($0.VmList value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Vm, $0.Vm>(
        'SaveVm',
        saveVm_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Vm.fromBuffer(value),
        ($0.Vm value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.HostRef, $0.Empty>(
        'RemoveVm',
        removeVm_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.HostRef.fromBuffer(value),
        ($0.Empty value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.PowerRequest, $0.Vm>(
        'PowerVm',
        powerVm_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.PowerRequest.fromBuffer(value),
        ($0.Vm value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.HostRef, $0.Vm>(
        'WaitVm',
        waitVm_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.HostRef.fromBuffer(value),
        ($0.Vm value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.DirRequest, $0.DirListing>(
        'ListDir',
        listDir_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.DirRequest.fromBuffer(value),
        ($0.DirListing value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.PathRequest, $0.Empty>(
        'MakeDir',
        makeDir_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.PathRequest.fromBuffer(value),
        ($0.Empty value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.PathsRequest, $0.Empty>(
        'Remove',
        remove_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.PathsRequest.fromBuffer(value),
        ($0.Empty value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.RenameRequest, $0.Empty>(
        'Rename',
        rename_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.RenameRequest.fromBuffer(value),
        ($0.Empty value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.TransferRequest, $0.TransferProgress>(
        'Transfer',
        transfer_Pre,
        false,
        true,
        ($core.List<$core.int> value) => $0.TransferRequest.fromBuffer(value),
        ($0.TransferProgress value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Empty, $0.SyncState>(
        'EnableSync',
        enableSync_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Empty.fromBuffer(value),
        ($0.SyncState value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Empty, $0.SyncState>(
        'DisableSync',
        disableSync_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Empty.fromBuffer(value),
        ($0.SyncState value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Empty, $0.SyncState>(
        'SyncNow',
        syncNow_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Empty.fromBuffer(value),
        ($0.SyncState value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Empty, $0.SyncState>(
        'RequestAccess',
        requestAccess_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Empty.fromBuffer(value),
        ($0.SyncState value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Empty, $0.SafeKeyList>(
        'SafeKeys',
        safeKeys_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Empty.fromBuffer(value),
        ($0.SafeKeyList value) => value.writeToBuffer()));
  }

  $async.Future<$0.State> getState_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Empty> $request) async {
    return getState($call, await $request);
  }

  $async.Future<$0.State> getState($grpc.ServiceCall call, $0.Empty request);

  $async.Stream<$0.Event> events_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Empty> $request) async* {
    yield* events($call, await $request);
  }

  $async.Stream<$0.Event> events($grpc.ServiceCall call, $0.Empty request);

  $async.Future<$0.HostList> listHosts_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Empty> $request) async {
    return listHosts($call, await $request);
  }

  $async.Future<$0.HostList> listHosts(
      $grpc.ServiceCall call, $0.Empty request);

  $async.Future<$0.Host> saveHost_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Host> $request) async {
    return saveHost($call, await $request);
  }

  $async.Future<$0.Host> saveHost($grpc.ServiceCall call, $0.Host request);

  $async.Future<$0.Empty> deleteHost_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.HostRef> $request) async {
    return deleteHost($call, await $request);
  }

  $async.Future<$0.Empty> deleteHost(
      $grpc.ServiceCall call, $0.HostRef request);

  $async.Future<$0.RdpImport> importRdpFile_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.RdpFile> $request) async {
    return importRdpFile($call, await $request);
  }

  $async.Future<$0.RdpImport> importRdpFile(
      $grpc.ServiceCall call, $0.RdpFile request);

  $async.Future<$0.HostKey> probeHostKey_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.HostRef> $request) async {
    return probeHostKey($call, await $request);
  }

  $async.Future<$0.HostKey> probeHostKey(
      $grpc.ServiceCall call, $0.HostRef request);

  $async.Future<$0.Host> trustHostKey_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.TrustRequest> $request) async {
    return trustHostKey($call, await $request);
  }

  $async.Future<$0.Host> trustHostKey(
      $grpc.ServiceCall call, $0.TrustRequest request);

  $async.Stream<$0.ShellOut> shell(
      $grpc.ServiceCall call, $async.Stream<$0.ShellIn> request);

  $async.Stream<$0.DesktopOut> desktop(
      $grpc.ServiceCall call, $async.Stream<$0.DesktopIn> request);

  $async.Future<$0.VmList> listVms_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Empty> $request) async {
    return listVms($call, await $request);
  }

  $async.Future<$0.VmList> listVms($grpc.ServiceCall call, $0.Empty request);

  $async.Future<$0.Vm> saveVm_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Vm> $request) async {
    return saveVm($call, await $request);
  }

  $async.Future<$0.Vm> saveVm($grpc.ServiceCall call, $0.Vm request);

  $async.Future<$0.Empty> removeVm_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.HostRef> $request) async {
    return removeVm($call, await $request);
  }

  $async.Future<$0.Empty> removeVm($grpc.ServiceCall call, $0.HostRef request);

  $async.Future<$0.Vm> powerVm_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.PowerRequest> $request) async {
    return powerVm($call, await $request);
  }

  $async.Future<$0.Vm> powerVm($grpc.ServiceCall call, $0.PowerRequest request);

  $async.Future<$0.Vm> waitVm_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.HostRef> $request) async {
    return waitVm($call, await $request);
  }

  $async.Future<$0.Vm> waitVm($grpc.ServiceCall call, $0.HostRef request);

  $async.Future<$0.DirListing> listDir_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.DirRequest> $request) async {
    return listDir($call, await $request);
  }

  $async.Future<$0.DirListing> listDir(
      $grpc.ServiceCall call, $0.DirRequest request);

  $async.Future<$0.Empty> makeDir_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.PathRequest> $request) async {
    return makeDir($call, await $request);
  }

  $async.Future<$0.Empty> makeDir(
      $grpc.ServiceCall call, $0.PathRequest request);

  $async.Future<$0.Empty> remove_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.PathsRequest> $request) async {
    return remove($call, await $request);
  }

  $async.Future<$0.Empty> remove(
      $grpc.ServiceCall call, $0.PathsRequest request);

  $async.Future<$0.Empty> rename_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.RenameRequest> $request) async {
    return rename($call, await $request);
  }

  $async.Future<$0.Empty> rename(
      $grpc.ServiceCall call, $0.RenameRequest request);

  $async.Stream<$0.TransferProgress> transfer_Pre($grpc.ServiceCall $call,
      $async.Future<$0.TransferRequest> $request) async* {
    yield* transfer($call, await $request);
  }

  $async.Stream<$0.TransferProgress> transfer(
      $grpc.ServiceCall call, $0.TransferRequest request);

  $async.Future<$0.SyncState> enableSync_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Empty> $request) async {
    return enableSync($call, await $request);
  }

  $async.Future<$0.SyncState> enableSync(
      $grpc.ServiceCall call, $0.Empty request);

  $async.Future<$0.SyncState> disableSync_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Empty> $request) async {
    return disableSync($call, await $request);
  }

  $async.Future<$0.SyncState> disableSync(
      $grpc.ServiceCall call, $0.Empty request);

  $async.Future<$0.SyncState> syncNow_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Empty> $request) async {
    return syncNow($call, await $request);
  }

  $async.Future<$0.SyncState> syncNow($grpc.ServiceCall call, $0.Empty request);

  $async.Future<$0.SyncState> requestAccess_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Empty> $request) async {
    return requestAccess($call, await $request);
  }

  $async.Future<$0.SyncState> requestAccess(
      $grpc.ServiceCall call, $0.Empty request);

  $async.Future<$0.SafeKeyList> safeKeys_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Empty> $request) async {
    return safeKeys($call, await $request);
  }

  $async.Future<$0.SafeKeyList> safeKeys(
      $grpc.ServiceCall call, $0.Empty request);
}
