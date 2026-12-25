// This is a generated file - do not edit.
//
// Generated from postern.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use emptyDescriptor instead')
const Empty$json = {
  '1': 'Empty',
};

/// Descriptor for `Empty`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List emptyDescriptor =
    $convert.base64Decode('CgVFbXB0eQ==');

@$core.Deprecated('Use stateDescriptor instead')
const State$json = {
  '1': 'State',
  '2': [
    {'1': 'core_version', '3': 1, '4': 1, '5': 9, '10': 'coreVersion'},
    {'1': 'core_build', '3': 2, '4': 1, '5': 9, '10': 'coreBuild'},
    {'1': 'platform', '3': 3, '4': 1, '5': 9, '10': 'platform'},
    {
      '1': 'sync',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.SyncState',
      '10': 'sync'
    },
  ],
};

/// Descriptor for `State`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stateDescriptor = $convert.base64Decode(
    'CgVTdGF0ZRIhCgxjb3JlX3ZlcnNpb24YASABKAlSC2NvcmVWZXJzaW9uEh0KCmNvcmVfYnVpbG'
    'QYAiABKAlSCWNvcmVCdWlsZBIaCghwbGF0Zm9ybRgDIAEoCVIIcGxhdGZvcm0SMgoEc3luYxgE'
    'IAEoCzIeLnNlbGZob2xkLnBvc3Rlcm4udjEuU3luY1N0YXRlUgRzeW5j');

@$core.Deprecated('Use syncStateDescriptor instead')
const SyncState$json = {
  '1': 'SyncState',
  '2': [
    {
      '1': 'phase',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.selfhold.postern.v1.SyncState.Phase',
      '10': 'phase'
    },
    {'1': 'enabled', '3': 2, '4': 1, '5': 8, '10': 'enabled'},
    {'1': 'available', '3': 3, '4': 1, '5': 8, '10': 'available'},
    {'1': 'pairing_code', '3': 4, '4': 1, '5': 9, '10': 'pairingCode'},
    {'1': 'error', '3': 5, '4': 1, '5': 9, '10': 'error'},
    {'1': 'pending', '3': 6, '4': 1, '5': 8, '10': 'pending'},
    {'1': 'last_sync_ms', '3': 7, '4': 1, '5': 3, '10': 'lastSyncMs'},
    {'1': 'device_name', '3': 8, '4': 1, '5': 9, '10': 'deviceName'},
    {'1': 'shared_servers', '3': 9, '4': 1, '5': 8, '10': 'sharedServers'},
    {'1': 'safe_keys', '3': 10, '4': 1, '5': 8, '10': 'safeKeys'},
  ],
  '4': [SyncState_Phase$json],
};

@$core.Deprecated('Use syncStateDescriptor instead')
const SyncState_Phase$json = {
  '1': 'Phase',
  '2': [
    {'1': 'PHASE_UNSPECIFIED', '2': 0},
    {'1': 'OFF', '2': 1},
    {'1': 'NOT_RUNNING', '2': 2},
    {'1': 'NO_VAULT', '2': 3},
    {'1': 'LOCKED', '2': 4},
    {'1': 'PAIRING', '2': 5},
    {'1': 'OFFLINE', '2': 6},
    {'1': 'SYNCED', '2': 7},
    {'1': 'ERROR', '2': 8},
  ],
};

/// Descriptor for `SyncState`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List syncStateDescriptor = $convert.base64Decode(
    'CglTeW5jU3RhdGUSOgoFcGhhc2UYASABKA4yJC5zZWxmaG9sZC5wb3N0ZXJuLnYxLlN5bmNTdG'
    'F0ZS5QaGFzZVIFcGhhc2USGAoHZW5hYmxlZBgCIAEoCFIHZW5hYmxlZBIcCglhdmFpbGFibGUY'
    'AyABKAhSCWF2YWlsYWJsZRIhCgxwYWlyaW5nX2NvZGUYBCABKAlSC3BhaXJpbmdDb2RlEhQKBW'
    'Vycm9yGAUgASgJUgVlcnJvchIYCgdwZW5kaW5nGAYgASgIUgdwZW5kaW5nEiAKDGxhc3Rfc3lu'
    'Y19tcxgHIAEoA1IKbGFzdFN5bmNNcxIfCgtkZXZpY2VfbmFtZRgIIAEoCVIKZGV2aWNlTmFtZR'
    'IlCg5zaGFyZWRfc2VydmVycxgJIAEoCFINc2hhcmVkU2VydmVycxIbCglzYWZlX2tleXMYCiAB'
    'KAhSCHNhZmVLZXlzIoMBCgVQaGFzZRIVChFQSEFTRV9VTlNQRUNJRklFRBAAEgcKA09GRhABEg'
    '8KC05PVF9SVU5OSU5HEAISDAoITk9fVkFVTFQQAxIKCgZMT0NLRUQQBBILCgdQQUlSSU5HEAUS'
    'CwoHT0ZGTElORRAGEgoKBlNZTkNFRBAHEgkKBUVSUk9SEAg=');

@$core.Deprecated('Use eventDescriptor instead')
const Event$json = {
  '1': 'Event',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.selfhold.postern.v1.Event.Kind',
      '10': 'kind'
    },
    {'1': 'message', '3': 2, '4': 1, '5': 9, '10': 'message'},
  ],
  '4': [Event_Kind$json],
};

@$core.Deprecated('Use eventDescriptor instead')
const Event_Kind$json = {
  '1': 'Kind',
  '2': [
    {'1': 'KIND_UNSPECIFIED', '2': 0},
    {'1': 'HOSTS', '2': 1},
    {'1': 'SYNC', '2': 2},
    {'1': 'VMS', '2': 3},
  ],
};

/// Descriptor for `Event`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List eventDescriptor = $convert.base64Decode(
    'CgVFdmVudBIzCgRraW5kGAEgASgOMh8uc2VsZmhvbGQucG9zdGVybi52MS5FdmVudC5LaW5kUg'
    'RraW5kEhgKB21lc3NhZ2UYAiABKAlSB21lc3NhZ2UiOgoES2luZBIUChBLSU5EX1VOU1BFQ0lG'
    'SUVEEAASCQoFSE9TVFMQARIICgRTWU5DEAISBwoDVk1TEAM=');

@$core.Deprecated('Use hostDescriptor instead')
const Host$json = {
  '1': 'Host',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'protocol',
      '3': 18,
      '4': 1,
      '5': 14,
      '6': '.selfhold.postern.v1.Host.Protocol',
      '10': 'protocol'
    },
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'group', '3': 3, '4': 1, '5': 9, '10': 'group'},
    {'1': 'address', '3': 4, '4': 1, '5': 9, '10': 'address'},
    {'1': 'port', '3': 5, '4': 1, '5': 13, '10': 'port'},
    {'1': 'user', '3': 6, '4': 1, '5': 9, '10': 'user'},
    {
      '1': 'auth',
      '3': 7,
      '4': 1,
      '5': 14,
      '6': '.selfhold.postern.v1.Host.Auth',
      '10': 'auth'
    },
    {'1': 'password', '3': 8, '4': 1, '5': 9, '10': 'password'},
    {'1': 'private_key', '3': 9, '4': 1, '5': 9, '10': 'privateKey'},
    {'1': 'passphrase', '3': 10, '4': 1, '5': 9, '10': 'passphrase'},
    {'1': 'host_keys', '3': 11, '4': 3, '5': 9, '10': 'hostKeys'},
    {'1': 'updated_ms', '3': 12, '4': 1, '5': 3, '10': 'updatedMs'},
    {'1': 'notes', '3': 13, '4': 1, '5': 9, '10': 'notes'},
    {'1': 'start_dir', '3': 14, '4': 1, '5': 9, '10': 'startDir'},
    {'1': 'key_id', '3': 15, '4': 1, '5': 9, '10': 'keyId'},
    {'1': 'tags', '3': 16, '4': 3, '5': 9, '10': 'tags'},
    {'1': 'jump_id', '3': 17, '4': 1, '5': 9, '10': 'jumpId'},
    {
      '1': 'gateway',
      '3': 19,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.RdpGateway',
      '10': 'gateway'
    },
    {'1': 'sound_off', '3': 20, '4': 1, '5': 8, '10': 'soundOff'},
    {'1': 'microphone', '3': 21, '4': 1, '5': 8, '10': 'microphone'},
  ],
  '4': [Host_Protocol$json, Host_Auth$json],
};

@$core.Deprecated('Use hostDescriptor instead')
const Host_Protocol$json = {
  '1': 'Protocol',
  '2': [
    {'1': 'SSH', '2': 0},
    {'1': 'RDP', '2': 1},
  ],
};

@$core.Deprecated('Use hostDescriptor instead')
const Host_Auth$json = {
  '1': 'Auth',
  '2': [
    {'1': 'AUTH_UNSPECIFIED', '2': 0},
    {'1': 'PASSWORD', '2': 1},
    {'1': 'KEY', '2': 2},
    {'1': 'AGENT', '2': 3},
    {'1': 'SAFE_KEY', '2': 4},
  ],
};

/// Descriptor for `Host`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List hostDescriptor = $convert.base64Decode(
    'CgRIb3N0Eg4KAmlkGAEgASgJUgJpZBI+Cghwcm90b2NvbBgSIAEoDjIiLnNlbGZob2xkLnBvc3'
    'Rlcm4udjEuSG9zdC5Qcm90b2NvbFIIcHJvdG9jb2wSEgoEbmFtZRgCIAEoCVIEbmFtZRIUCgVn'
    'cm91cBgDIAEoCVIFZ3JvdXASGAoHYWRkcmVzcxgEIAEoCVIHYWRkcmVzcxISCgRwb3J0GAUgAS'
    'gNUgRwb3J0EhIKBHVzZXIYBiABKAlSBHVzZXISMgoEYXV0aBgHIAEoDjIeLnNlbGZob2xkLnBv'
    'c3Rlcm4udjEuSG9zdC5BdXRoUgRhdXRoEhoKCHBhc3N3b3JkGAggASgJUghwYXNzd29yZBIfCg'
    'twcml2YXRlX2tleRgJIAEoCVIKcHJpdmF0ZUtleRIeCgpwYXNzcGhyYXNlGAogASgJUgpwYXNz'
    'cGhyYXNlEhsKCWhvc3Rfa2V5cxgLIAMoCVIIaG9zdEtleXMSHQoKdXBkYXRlZF9tcxgMIAEoA1'
    'IJdXBkYXRlZE1zEhQKBW5vdGVzGA0gASgJUgVub3RlcxIbCglzdGFydF9kaXIYDiABKAlSCHN0'
    'YXJ0RGlyEhUKBmtleV9pZBgPIAEoCVIFa2V5SWQSEgoEdGFncxgQIAMoCVIEdGFncxIXCgdqdW'
    '1wX2lkGBEgASgJUgZqdW1wSWQSOQoHZ2F0ZXdheRgTIAEoCzIfLnNlbGZob2xkLnBvc3Rlcm4u'
    'djEuUmRwR2F0ZXdheVIHZ2F0ZXdheRIbCglzb3VuZF9vZmYYFCABKAhSCHNvdW5kT2ZmEh4KCm'
    '1pY3JvcGhvbmUYFSABKAhSCm1pY3JvcGhvbmUiHAoIUHJvdG9jb2wSBwoDU1NIEAASBwoDUkRQ'
    'EAEiTAoEQXV0aBIUChBBVVRIX1VOU1BFQ0lGSUVEEAASDAoIUEFTU1dPUkQQARIHCgNLRVkQAh'
    'IJCgVBR0VOVBADEgwKCFNBRkVfS0VZEAQ=');

@$core.Deprecated('Use rdpGatewayDescriptor instead')
const RdpGateway$json = {
  '1': 'RdpGateway',
  '2': [
    {'1': 'address', '3': 1, '4': 1, '5': 9, '10': 'address'},
    {'1': 'bypass_local', '3': 2, '4': 1, '5': 8, '10': 'bypassLocal'},
    {'1': 'user', '3': 3, '4': 1, '5': 9, '10': 'user'},
    {'1': 'password', '3': 4, '4': 1, '5': 9, '10': 'password'},
  ],
};

/// Descriptor for `RdpGateway`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rdpGatewayDescriptor = $convert.base64Decode(
    'CgpSZHBHYXRld2F5EhgKB2FkZHJlc3MYASABKAlSB2FkZHJlc3MSIQoMYnlwYXNzX2xvY2FsGA'
    'IgASgIUgtieXBhc3NMb2NhbBISCgR1c2VyGAMgASgJUgR1c2VyEhoKCHBhc3N3b3JkGAQgASgJ'
    'UghwYXNzd29yZA==');

@$core.Deprecated('Use rdpFileDescriptor instead')
const RdpFile$json = {
  '1': 'RdpFile',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'data', '3': 2, '4': 1, '5': 12, '10': 'data'},
  ],
};

/// Descriptor for `RdpFile`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rdpFileDescriptor = $convert.base64Decode(
    'CgdSZHBGaWxlEhIKBG5hbWUYASABKAlSBG5hbWUSEgoEZGF0YRgCIAEoDFIEZGF0YQ==');

@$core.Deprecated('Use rdpImportDescriptor instead')
const RdpImport$json = {
  '1': 'RdpImport',
  '2': [
    {
      '1': 'host',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.Host',
      '10': 'host'
    },
    {'1': 'unsupported', '3': 2, '4': 3, '5': 9, '10': 'unsupported'},
  ],
};

/// Descriptor for `RdpImport`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rdpImportDescriptor = $convert.base64Decode(
    'CglSZHBJbXBvcnQSLQoEaG9zdBgBIAEoCzIZLnNlbGZob2xkLnBvc3Rlcm4udjEuSG9zdFIEaG'
    '9zdBIgCgt1bnN1cHBvcnRlZBgCIAMoCVILdW5zdXBwb3J0ZWQ=');

@$core.Deprecated('Use hostListDescriptor instead')
const HostList$json = {
  '1': 'HostList',
  '2': [
    {
      '1': 'hosts',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.selfhold.postern.v1.Host',
      '10': 'hosts'
    },
  ],
};

/// Descriptor for `HostList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List hostListDescriptor = $convert.base64Decode(
    'CghIb3N0TGlzdBIvCgVob3N0cxgBIAMoCzIZLnNlbGZob2xkLnBvc3Rlcm4udjEuSG9zdFIFaG'
    '9zdHM=');

@$core.Deprecated('Use hostRefDescriptor instead')
const HostRef$json = {
  '1': 'HostRef',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
  ],
};

/// Descriptor for `HostRef`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List hostRefDescriptor =
    $convert.base64Decode('CgdIb3N0UmVmEg4KAmlkGAEgASgJUgJpZA==');

@$core.Deprecated('Use hostKeyDescriptor instead')
const HostKey$json = {
  '1': 'HostKey',
  '2': [
    {
      '1': 'status',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.selfhold.postern.v1.HostKey.Status',
      '10': 'status'
    },
    {'1': 'key', '3': 2, '4': 1, '5': 9, '10': 'key'},
    {'1': 'fingerprint', '3': 3, '4': 1, '5': 9, '10': 'fingerprint'},
    {'1': 'type', '3': 4, '4': 1, '5': 9, '10': 'type'},
    {'1': 'subject', '3': 5, '4': 1, '5': 9, '10': 'subject'},
  ],
  '4': [HostKey_Status$json],
};

@$core.Deprecated('Use hostKeyDescriptor instead')
const HostKey_Status$json = {
  '1': 'Status',
  '2': [
    {'1': 'STATUS_UNSPECIFIED', '2': 0},
    {'1': 'KNOWN', '2': 1},
    {'1': 'UNKNOWN', '2': 2},
    {'1': 'CHANGED', '2': 3},
  ],
};

/// Descriptor for `HostKey`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List hostKeyDescriptor = $convert.base64Decode(
    'CgdIb3N0S2V5EjsKBnN0YXR1cxgBIAEoDjIjLnNlbGZob2xkLnBvc3Rlcm4udjEuSG9zdEtleS'
    '5TdGF0dXNSBnN0YXR1cxIQCgNrZXkYAiABKAlSA2tleRIgCgtmaW5nZXJwcmludBgDIAEoCVIL'
    'ZmluZ2VycHJpbnQSEgoEdHlwZRgEIAEoCVIEdHlwZRIYCgdzdWJqZWN0GAUgASgJUgdzdWJqZW'
    'N0IkUKBlN0YXR1cxIWChJTVEFUVVNfVU5TUEVDSUZJRUQQABIJCgVLTk9XThABEgsKB1VOS05P'
    'V04QAhILCgdDSEFOR0VEEAM=');

@$core.Deprecated('Use trustRequestDescriptor instead')
const TrustRequest$json = {
  '1': 'TrustRequest',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'key', '3': 2, '4': 1, '5': 9, '10': 'key'},
    {'1': 'replace', '3': 3, '4': 1, '5': 8, '10': 'replace'},
  ],
};

/// Descriptor for `TrustRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List trustRequestDescriptor = $convert.base64Decode(
    'CgxUcnVzdFJlcXVlc3QSDgoCaWQYASABKAlSAmlkEhAKA2tleRgCIAEoCVIDa2V5EhgKB3JlcG'
    'xhY2UYAyABKAhSB3JlcGxhY2U=');

@$core.Deprecated('Use shellInDescriptor instead')
const ShellIn$json = {
  '1': 'ShellIn',
  '2': [
    {
      '1': 'open',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.ShellIn.Open',
      '9': 0,
      '10': 'open'
    },
    {'1': 'data', '3': 2, '4': 1, '5': 12, '9': 0, '10': 'data'},
    {
      '1': 'resize',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.ShellIn.Resize',
      '9': 0,
      '10': 'resize'
    },
  ],
  '3': [ShellIn_Open$json, ShellIn_Resize$json],
  '8': [
    {'1': 'msg'},
  ],
};

@$core.Deprecated('Use shellInDescriptor instead')
const ShellIn_Open$json = {
  '1': 'Open',
  '2': [
    {'1': 'host_id', '3': 1, '4': 1, '5': 9, '10': 'hostId'},
    {'1': 'cols', '3': 2, '4': 1, '5': 13, '10': 'cols'},
    {'1': 'rows', '3': 3, '4': 1, '5': 13, '10': 'rows'},
  ],
};

@$core.Deprecated('Use shellInDescriptor instead')
const ShellIn_Resize$json = {
  '1': 'Resize',
  '2': [
    {'1': 'cols', '3': 1, '4': 1, '5': 13, '10': 'cols'},
    {'1': 'rows', '3': 2, '4': 1, '5': 13, '10': 'rows'},
  ],
};

/// Descriptor for `ShellIn`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shellInDescriptor = $convert.base64Decode(
    'CgdTaGVsbEluEjcKBG9wZW4YASABKAsyIS5zZWxmaG9sZC5wb3N0ZXJuLnYxLlNoZWxsSW4uT3'
    'BlbkgAUgRvcGVuEhQKBGRhdGEYAiABKAxIAFIEZGF0YRI9CgZyZXNpemUYAyABKAsyIy5zZWxm'
    'aG9sZC5wb3N0ZXJuLnYxLlNoZWxsSW4uUmVzaXplSABSBnJlc2l6ZRpHCgRPcGVuEhcKB2hvc3'
    'RfaWQYASABKAlSBmhvc3RJZBISCgRjb2xzGAIgASgNUgRjb2xzEhIKBHJvd3MYAyABKA1SBHJv'
    'd3MaMAoGUmVzaXplEhIKBGNvbHMYASABKA1SBGNvbHMSEgoEcm93cxgCIAEoDVIEcm93c0IFCg'
    'Ntc2c=');

@$core.Deprecated('Use shellOutDescriptor instead')
const ShellOut$json = {
  '1': 'ShellOut',
  '2': [
    {'1': 'opened', '3': 1, '4': 1, '5': 8, '9': 0, '10': 'opened'},
    {'1': 'data', '3': 2, '4': 1, '5': 12, '9': 0, '10': 'data'},
    {'1': 'closed', '3': 3, '4': 1, '5': 9, '9': 0, '10': 'closed'},
  ],
  '8': [
    {'1': 'msg'},
  ],
};

/// Descriptor for `ShellOut`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shellOutDescriptor = $convert.base64Decode(
    'CghTaGVsbE91dBIYCgZvcGVuZWQYASABKAhIAFIGb3BlbmVkEhQKBGRhdGEYAiABKAxIAFIEZG'
    'F0YRIYCgZjbG9zZWQYAyABKAlIAFIGY2xvc2VkQgUKA21zZw==');

@$core.Deprecated('Use desktopInDescriptor instead')
const DesktopIn$json = {
  '1': 'DesktopIn',
  '2': [
    {
      '1': 'open',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.DesktopIn.Open',
      '9': 0,
      '10': 'open'
    },
    {
      '1': 'pointer',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.DesktopIn.Pointer',
      '9': 0,
      '10': 'pointer'
    },
    {
      '1': 'key',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.DesktopIn.Key',
      '9': 0,
      '10': 'key'
    },
    {'1': 'release_all', '3': 4, '4': 1, '5': 8, '9': 0, '10': 'releaseAll'},
    {'1': 'clipboard', '3': 5, '4': 1, '5': 9, '9': 0, '10': 'clipboard'},
    {
      '1': 'clipboard_png',
      '3': 6,
      '4': 1,
      '5': 12,
      '9': 0,
      '10': 'clipboardPng'
    },
  ],
  '3': [DesktopIn_Open$json, DesktopIn_Pointer$json, DesktopIn_Key$json],
  '8': [
    {'1': 'msg'},
  ],
};

@$core.Deprecated('Use desktopInDescriptor instead')
const DesktopIn_Open$json = {
  '1': 'Open',
  '2': [
    {'1': 'host_id', '3': 1, '4': 1, '5': 9, '10': 'hostId'},
    {'1': 'width', '3': 2, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 3, '4': 1, '5': 13, '10': 'height'},
  ],
};

@$core.Deprecated('Use desktopInDescriptor instead')
const DesktopIn_Pointer$json = {
  '1': 'Pointer',
  '2': [
    {'1': 'x', '3': 1, '4': 1, '5': 5, '10': 'x'},
    {'1': 'y', '3': 2, '4': 1, '5': 5, '10': 'y'},
    {'1': 'buttons', '3': 3, '4': 1, '5': 13, '10': 'buttons'},
    {'1': 'wheel', '3': 4, '4': 1, '5': 5, '10': 'wheel'},
    {'1': 'hwheel', '3': 5, '4': 1, '5': 5, '10': 'hwheel'},
  ],
};

@$core.Deprecated('Use desktopInDescriptor instead')
const DesktopIn_Key$json = {
  '1': 'Key',
  '2': [
    {'1': 'usage', '3': 1, '4': 1, '5': 13, '10': 'usage'},
    {'1': 'down', '3': 2, '4': 1, '5': 8, '10': 'down'},
  ],
};

/// Descriptor for `DesktopIn`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List desktopInDescriptor = $convert.base64Decode(
    'CglEZXNrdG9wSW4SOQoEb3BlbhgBIAEoCzIjLnNlbGZob2xkLnBvc3Rlcm4udjEuRGVza3RvcE'
    'luLk9wZW5IAFIEb3BlbhJCCgdwb2ludGVyGAIgASgLMiYuc2VsZmhvbGQucG9zdGVybi52MS5E'
    'ZXNrdG9wSW4uUG9pbnRlckgAUgdwb2ludGVyEjYKA2tleRgDIAEoCzIiLnNlbGZob2xkLnBvc3'
    'Rlcm4udjEuRGVza3RvcEluLktleUgAUgNrZXkSIQoLcmVsZWFzZV9hbGwYBCABKAhIAFIKcmVs'
    'ZWFzZUFsbBIeCgljbGlwYm9hcmQYBSABKAlIAFIJY2xpcGJvYXJkEiUKDWNsaXBib2FyZF9wbm'
    'cYBiABKAxIAFIMY2xpcGJvYXJkUG5nGk0KBE9wZW4SFwoHaG9zdF9pZBgBIAEoCVIGaG9zdElk'
    'EhQKBXdpZHRoGAIgASgNUgV3aWR0aBIWCgZoZWlnaHQYAyABKA1SBmhlaWdodBptCgdQb2ludG'
    'VyEgwKAXgYASABKAVSAXgSDAoBeRgCIAEoBVIBeRIYCgdidXR0b25zGAMgASgNUgdidXR0b25z'
    'EhQKBXdoZWVsGAQgASgFUgV3aGVlbBIWCgZod2hlZWwYBSABKAVSBmh3aGVlbBovCgNLZXkSFA'
    'oFdXNhZ2UYASABKA1SBXVzYWdlEhIKBGRvd24YAiABKAhSBGRvd25CBQoDbXNn');

@$core.Deprecated('Use desktopOutDescriptor instead')
const DesktopOut$json = {
  '1': 'DesktopOut',
  '2': [
    {
      '1': 'opened',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.DesktopOut.Size',
      '9': 0,
      '10': 'opened'
    },
    {
      '1': 'resized',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.DesktopOut.Size',
      '9': 0,
      '10': 'resized'
    },
    {
      '1': 'frame',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.Frame',
      '9': 0,
      '10': 'frame'
    },
    {'1': 'closed', '3': 4, '4': 1, '5': 9, '9': 0, '10': 'closed'},
    {'1': 'clipboard', '3': 5, '4': 1, '5': 9, '9': 0, '10': 'clipboard'},
    {
      '1': 'clipboard_png',
      '3': 6,
      '4': 1,
      '5': 12,
      '9': 0,
      '10': 'clipboardPng'
    },
  ],
  '3': [DesktopOut_Size$json],
  '8': [
    {'1': 'msg'},
  ],
};

@$core.Deprecated('Use desktopOutDescriptor instead')
const DesktopOut_Size$json = {
  '1': 'Size',
  '2': [
    {'1': 'width', '3': 1, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 2, '4': 1, '5': 13, '10': 'height'},
  ],
};

/// Descriptor for `DesktopOut`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List desktopOutDescriptor = $convert.base64Decode(
    'CgpEZXNrdG9wT3V0Ej4KBm9wZW5lZBgBIAEoCzIkLnNlbGZob2xkLnBvc3Rlcm4udjEuRGVza3'
    'RvcE91dC5TaXplSABSBm9wZW5lZBJACgdyZXNpemVkGAIgASgLMiQuc2VsZmhvbGQucG9zdGVy'
    'bi52MS5EZXNrdG9wT3V0LlNpemVIAFIHcmVzaXplZBIyCgVmcmFtZRgDIAEoCzIaLnNlbGZob2'
    'xkLnBvc3Rlcm4udjEuRnJhbWVIAFIFZnJhbWUSGAoGY2xvc2VkGAQgASgJSABSBmNsb3NlZBIe'
    'CgljbGlwYm9hcmQYBSABKAlIAFIJY2xpcGJvYXJkEiUKDWNsaXBib2FyZF9wbmcYBiABKAxIAF'
    'IMY2xpcGJvYXJkUG5nGjQKBFNpemUSFAoFd2lkdGgYASABKA1SBXdpZHRoEhYKBmhlaWdodBgC'
    'IAEoDVIGaGVpZ2h0QgUKA21zZw==');

@$core.Deprecated('Use frameDescriptor instead')
const Frame$json = {
  '1': 'Frame',
  '2': [
    {
      '1': 'rects',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.selfhold.postern.v1.Rect',
      '10': 'rects'
    },
  ],
};

/// Descriptor for `Frame`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List frameDescriptor = $convert.base64Decode(
    'CgVGcmFtZRIvCgVyZWN0cxgBIAMoCzIZLnNlbGZob2xkLnBvc3Rlcm4udjEuUmVjdFIFcmVjdH'
    'M=');

@$core.Deprecated('Use rectDescriptor instead')
const Rect$json = {
  '1': 'Rect',
  '2': [
    {'1': 'x', '3': 1, '4': 1, '5': 13, '10': 'x'},
    {'1': 'y', '3': 2, '4': 1, '5': 13, '10': 'y'},
    {'1': 'width', '3': 3, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 4, '4': 1, '5': 13, '10': 'height'},
    {'1': 'pixels', '3': 5, '4': 1, '5': 12, '10': 'pixels'},
  ],
};

/// Descriptor for `Rect`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rectDescriptor = $convert.base64Decode(
    'CgRSZWN0EgwKAXgYASABKA1SAXgSDAoBeRgCIAEoDVIBeRIUCgV3aWR0aBgDIAEoDVIFd2lkdG'
    'gSFgoGaGVpZ2h0GAQgASgNUgZoZWlnaHQSFgoGcGl4ZWxzGAUgASgMUgZwaXhlbHM=');

@$core.Deprecated('Use vmConfigDescriptor instead')
const VmConfig$json = {
  '1': 'VmConfig',
  '2': [
    {'1': 'disk', '3': 1, '4': 1, '5': 9, '10': 'disk'},
    {'1': 'memory_mib', '3': 2, '4': 1, '5': 13, '10': 'memoryMib'},
    {'1': 'cpus', '3': 3, '4': 1, '5': 13, '10': 'cpus'},
    {'1': 'window', '3': 4, '4': 1, '5': 8, '10': 'window'},
    {'1': 'share', '3': 5, '4': 1, '5': 8, '10': 'share'},
    {'1': 'bios', '3': 6, '4': 1, '5': 8, '10': 'bios'},
    {'1': 'uefi_vars', '3': 7, '4': 1, '5': 9, '10': 'uefiVars'},
    {'1': 'guest_port', '3': 8, '4': 1, '5': 13, '10': 'guestPort'},
    {'1': 'extra_args', '3': 9, '4': 1, '5': 9, '10': 'extraArgs'},
    {
      '1': 'disk_passphrase',
      '3': 10,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'diskPassphrase',
      '17': true
    },
    {
      '1': 'disk_passphrase_set',
      '3': 11,
      '4': 1,
      '5': 8,
      '10': 'diskPassphraseSet'
    },
  ],
  '8': [
    {'1': '_disk_passphrase'},
  ],
};

/// Descriptor for `VmConfig`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List vmConfigDescriptor = $convert.base64Decode(
    'CghWbUNvbmZpZxISCgRkaXNrGAEgASgJUgRkaXNrEh0KCm1lbW9yeV9taWIYAiABKA1SCW1lbW'
    '9yeU1pYhISCgRjcHVzGAMgASgNUgRjcHVzEhYKBndpbmRvdxgEIAEoCFIGd2luZG93EhQKBXNo'
    'YXJlGAUgASgIUgVzaGFyZRISCgRiaW9zGAYgASgIUgRiaW9zEhsKCXVlZmlfdmFycxgHIAEoCV'
    'IIdWVmaVZhcnMSHQoKZ3Vlc3RfcG9ydBgIIAEoDVIJZ3Vlc3RQb3J0Eh0KCmV4dHJhX2FyZ3MY'
    'CSABKAlSCWV4dHJhQXJncxIsCg9kaXNrX3Bhc3NwaHJhc2UYCiABKAlIAFIOZGlza1Bhc3NwaH'
    'Jhc2WIAQESLgoTZGlza19wYXNzcGhyYXNlX3NldBgLIAEoCFIRZGlza1Bhc3NwaHJhc2VTZXRC'
    'EgoQX2Rpc2tfcGFzc3BocmFzZQ==');

@$core.Deprecated('Use vmDescriptor instead')
const Vm$json = {
  '1': 'Vm',
  '2': [
    {'1': 'host_id', '3': 1, '4': 1, '5': 9, '10': 'hostId'},
    {
      '1': 'config',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.selfhold.postern.v1.VmConfig',
      '10': 'config'
    },
    {
      '1': 'state',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.selfhold.postern.v1.Vm.State',
      '10': 'state'
    },
    {'1': 'error', '3': 4, '4': 1, '5': 9, '10': 'error'},
  ],
  '4': [Vm_State$json],
};

@$core.Deprecated('Use vmDescriptor instead')
const Vm_State$json = {
  '1': 'State',
  '2': [
    {'1': 'STATE_UNSPECIFIED', '2': 0},
    {'1': 'STOPPED', '2': 1},
    {'1': 'RUNNING', '2': 2},
    {'1': 'PAUSED', '2': 3},
    {'1': 'STOPPING', '2': 4},
  ],
};

/// Descriptor for `Vm`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List vmDescriptor = $convert.base64Decode(
    'CgJWbRIXCgdob3N0X2lkGAEgASgJUgZob3N0SWQSNQoGY29uZmlnGAIgASgLMh0uc2VsZmhvbG'
    'QucG9zdGVybi52MS5WbUNvbmZpZ1IGY29uZmlnEjMKBXN0YXRlGAMgASgOMh0uc2VsZmhvbGQu'
    'cG9zdGVybi52MS5WbS5TdGF0ZVIFc3RhdGUSFAoFZXJyb3IYBCABKAlSBWVycm9yIlIKBVN0YX'
    'RlEhUKEVNUQVRFX1VOU1BFQ0lGSUVEEAASCwoHU1RPUFBFRBABEgsKB1JVTk5JTkcQAhIKCgZQ'
    'QVVTRUQQAxIMCghTVE9QUElORxAE');

@$core.Deprecated('Use vmListDescriptor instead')
const VmList$json = {
  '1': 'VmList',
  '2': [
    {
      '1': 'vms',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.selfhold.postern.v1.Vm',
      '10': 'vms'
    },
    {'1': 'unavailable', '3': 2, '4': 1, '5': 9, '10': 'unavailable'},
  ],
};

/// Descriptor for `VmList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List vmListDescriptor = $convert.base64Decode(
    'CgZWbUxpc3QSKQoDdm1zGAEgAygLMhcuc2VsZmhvbGQucG9zdGVybi52MS5WbVIDdm1zEiAKC3'
    'VuYXZhaWxhYmxlGAIgASgJUgt1bmF2YWlsYWJsZQ==');

@$core.Deprecated('Use powerRequestDescriptor instead')
const PowerRequest$json = {
  '1': 'PowerRequest',
  '2': [
    {'1': 'host_id', '3': 1, '4': 1, '5': 9, '10': 'hostId'},
    {
      '1': 'action',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.selfhold.postern.v1.PowerRequest.Action',
      '10': 'action'
    },
  ],
  '4': [PowerRequest_Action$json],
};

@$core.Deprecated('Use powerRequestDescriptor instead')
const PowerRequest_Action$json = {
  '1': 'Action',
  '2': [
    {'1': 'ACTION_UNSPECIFIED', '2': 0},
    {'1': 'START', '2': 1},
    {'1': 'STOP', '2': 2},
    {'1': 'RESTART', '2': 3},
    {'1': 'FORCE_STOP', '2': 4},
  ],
};

/// Descriptor for `PowerRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List powerRequestDescriptor = $convert.base64Decode(
    'CgxQb3dlclJlcXVlc3QSFwoHaG9zdF9pZBgBIAEoCVIGaG9zdElkEkAKBmFjdGlvbhgCIAEoDj'
    'IoLnNlbGZob2xkLnBvc3Rlcm4udjEuUG93ZXJSZXF1ZXN0LkFjdGlvblIGYWN0aW9uIlIKBkFj'
    'dGlvbhIWChJBQ1RJT05fVU5TUEVDSUZJRUQQABIJCgVTVEFSVBABEggKBFNUT1AQAhILCgdSRV'
    'NUQVJUEAMSDgoKRk9SQ0VfU1RPUBAE');

@$core.Deprecated('Use entryDescriptor instead')
const Entry$json = {
  '1': 'Entry',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'dir', '3': 2, '4': 1, '5': 8, '10': 'dir'},
    {'1': 'link', '3': 3, '4': 1, '5': 8, '10': 'link'},
    {'1': 'size', '3': 4, '4': 1, '5': 3, '10': 'size'},
    {'1': 'modified_ms', '3': 5, '4': 1, '5': 3, '10': 'modifiedMs'},
    {'1': 'mode', '3': 6, '4': 1, '5': 13, '10': 'mode'},
  ],
};

/// Descriptor for `Entry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List entryDescriptor = $convert.base64Decode(
    'CgVFbnRyeRISCgRuYW1lGAEgASgJUgRuYW1lEhAKA2RpchgCIAEoCFIDZGlyEhIKBGxpbmsYAy'
    'ABKAhSBGxpbmsSEgoEc2l6ZRgEIAEoA1IEc2l6ZRIfCgttb2RpZmllZF9tcxgFIAEoA1IKbW9k'
    'aWZpZWRNcxISCgRtb2RlGAYgASgNUgRtb2Rl');

@$core.Deprecated('Use dirRequestDescriptor instead')
const DirRequest$json = {
  '1': 'DirRequest',
  '2': [
    {'1': 'side', '3': 1, '4': 1, '5': 9, '10': 'side'},
    {'1': 'path', '3': 2, '4': 1, '5': 9, '10': 'path'},
  ],
};

/// Descriptor for `DirRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dirRequestDescriptor = $convert.base64Decode(
    'CgpEaXJSZXF1ZXN0EhIKBHNpZGUYASABKAlSBHNpZGUSEgoEcGF0aBgCIAEoCVIEcGF0aA==');

@$core.Deprecated('Use dirListingDescriptor instead')
const DirListing$json = {
  '1': 'DirListing',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {
      '1': 'entries',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.selfhold.postern.v1.Entry',
      '10': 'entries'
    },
  ],
};

/// Descriptor for `DirListing`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dirListingDescriptor = $convert.base64Decode(
    'CgpEaXJMaXN0aW5nEhIKBHBhdGgYASABKAlSBHBhdGgSNAoHZW50cmllcxgCIAMoCzIaLnNlbG'
    'Zob2xkLnBvc3Rlcm4udjEuRW50cnlSB2VudHJpZXM=');

@$core.Deprecated('Use pathRequestDescriptor instead')
const PathRequest$json = {
  '1': 'PathRequest',
  '2': [
    {'1': 'side', '3': 1, '4': 1, '5': 9, '10': 'side'},
    {'1': 'path', '3': 2, '4': 1, '5': 9, '10': 'path'},
  ],
};

/// Descriptor for `PathRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pathRequestDescriptor = $convert.base64Decode(
    'CgtQYXRoUmVxdWVzdBISCgRzaWRlGAEgASgJUgRzaWRlEhIKBHBhdGgYAiABKAlSBHBhdGg=');

@$core.Deprecated('Use pathsRequestDescriptor instead')
const PathsRequest$json = {
  '1': 'PathsRequest',
  '2': [
    {'1': 'side', '3': 1, '4': 1, '5': 9, '10': 'side'},
    {'1': 'paths', '3': 2, '4': 3, '5': 9, '10': 'paths'},
  ],
};

/// Descriptor for `PathsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pathsRequestDescriptor = $convert.base64Decode(
    'CgxQYXRoc1JlcXVlc3QSEgoEc2lkZRgBIAEoCVIEc2lkZRIUCgVwYXRocxgCIAMoCVIFcGF0aH'
    'M=');

@$core.Deprecated('Use renameRequestDescriptor instead')
const RenameRequest$json = {
  '1': 'RenameRequest',
  '2': [
    {'1': 'side', '3': 1, '4': 1, '5': 9, '10': 'side'},
    {'1': 'from', '3': 2, '4': 1, '5': 9, '10': 'from'},
    {'1': 'to', '3': 3, '4': 1, '5': 9, '10': 'to'},
  ],
};

/// Descriptor for `RenameRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameRequestDescriptor = $convert.base64Decode(
    'Cg1SZW5hbWVSZXF1ZXN0EhIKBHNpZGUYASABKAlSBHNpZGUSEgoEZnJvbRgCIAEoCVIEZnJvbR'
    'IOCgJ0bxgDIAEoCVICdG8=');

@$core.Deprecated('Use transferRequestDescriptor instead')
const TransferRequest$json = {
  '1': 'TransferRequest',
  '2': [
    {'1': 'src_side', '3': 1, '4': 1, '5': 9, '10': 'srcSide'},
    {'1': 'src_paths', '3': 2, '4': 3, '5': 9, '10': 'srcPaths'},
    {'1': 'dst_side', '3': 3, '4': 1, '5': 9, '10': 'dstSide'},
    {'1': 'dst_dir', '3': 4, '4': 1, '5': 9, '10': 'dstDir'},
    {'1': 'move', '3': 5, '4': 1, '5': 8, '10': 'move'},
    {'1': 'overwrite', '3': 6, '4': 1, '5': 8, '10': 'overwrite'},
  ],
};

/// Descriptor for `TransferRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List transferRequestDescriptor = $convert.base64Decode(
    'Cg9UcmFuc2ZlclJlcXVlc3QSGQoIc3JjX3NpZGUYASABKAlSB3NyY1NpZGUSGwoJc3JjX3BhdG'
    'hzGAIgAygJUghzcmNQYXRocxIZCghkc3Rfc2lkZRgDIAEoCVIHZHN0U2lkZRIXCgdkc3RfZGly'
    'GAQgASgJUgZkc3REaXISEgoEbW92ZRgFIAEoCFIEbW92ZRIcCglvdmVyd3JpdGUYBiABKAhSCW'
    '92ZXJ3cml0ZQ==');

@$core.Deprecated('Use transferProgressDescriptor instead')
const TransferProgress$json = {
  '1': 'TransferProgress',
  '2': [
    {'1': 'done_bytes', '3': 1, '4': 1, '5': 3, '10': 'doneBytes'},
    {'1': 'total_bytes', '3': 2, '4': 1, '5': 3, '10': 'totalBytes'},
    {'1': 'done_files', '3': 3, '4': 1, '5': 5, '10': 'doneFiles'},
    {'1': 'total_files', '3': 4, '4': 1, '5': 5, '10': 'totalFiles'},
    {'1': 'current', '3': 5, '4': 1, '5': 9, '10': 'current'},
    {'1': 'finished', '3': 6, '4': 1, '5': 8, '10': 'finished'},
  ],
};

/// Descriptor for `TransferProgress`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List transferProgressDescriptor = $convert.base64Decode(
    'ChBUcmFuc2ZlclByb2dyZXNzEh0KCmRvbmVfYnl0ZXMYASABKANSCWRvbmVCeXRlcxIfCgt0b3'
    'RhbF9ieXRlcxgCIAEoA1IKdG90YWxCeXRlcxIdCgpkb25lX2ZpbGVzGAMgASgFUglkb25lRmls'
    'ZXMSHwoLdG90YWxfZmlsZXMYBCABKAVSCnRvdGFsRmlsZXMSGAoHY3VycmVudBgFIAEoCVIHY3'
    'VycmVudBIaCghmaW5pc2hlZBgGIAEoCFIIZmluaXNoZWQ=');

@$core.Deprecated('Use safeKeyDescriptor instead')
const SafeKey$json = {
  '1': 'SafeKey',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {'1': 'key_type', '3': 3, '4': 1, '5': 9, '10': 'keyType'},
    {'1': 'fingerprint', '3': 4, '4': 1, '5': 9, '10': 'fingerprint'},
    {'1': 'public_key', '3': 5, '4': 1, '5': 9, '10': 'publicKey'},
    {'1': 'comment', '3': 6, '4': 1, '5': 9, '10': 'comment'},
  ],
};

/// Descriptor for `SafeKey`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List safeKeyDescriptor = $convert.base64Decode(
    'CgdTYWZlS2V5Eg4KAmlkGAEgASgJUgJpZBIUCgV0aXRsZRgCIAEoCVIFdGl0bGUSGQoIa2V5X3'
    'R5cGUYAyABKAlSB2tleVR5cGUSIAoLZmluZ2VycHJpbnQYBCABKAlSC2ZpbmdlcnByaW50Eh0K'
    'CnB1YmxpY19rZXkYBSABKAlSCXB1YmxpY0tleRIYCgdjb21tZW50GAYgASgJUgdjb21tZW50');

@$core.Deprecated('Use safeKeyListDescriptor instead')
const SafeKeyList$json = {
  '1': 'SafeKeyList',
  '2': [
    {
      '1': 'keys',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.selfhold.postern.v1.SafeKey',
      '10': 'keys'
    },
    {'1': 'unavailable', '3': 2, '4': 1, '5': 9, '10': 'unavailable'},
  ],
};

/// Descriptor for `SafeKeyList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List safeKeyListDescriptor = $convert.base64Decode(
    'CgtTYWZlS2V5TGlzdBIwCgRrZXlzGAEgAygLMhwuc2VsZmhvbGQucG9zdGVybi52MS5TYWZlS2'
    'V5UgRrZXlzEiAKC3VuYXZhaWxhYmxlGAIgASgJUgt1bmF2YWlsYWJsZQ==');
