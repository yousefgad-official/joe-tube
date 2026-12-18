import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/platform/storage_permission_service.dart';

/// Reading the user's media needs a permission on Android. These tests pin down
/// how the three answers are read, because a wrong "denied" hides the user's own
/// files and a wrong "granted" makes the app look broken with no explanation.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('joetube/storage');

  void answer(String? value) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async => value,
    );
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('the native answers map to the three states the UI tells apart', () {
    expect(StoragePermissionState.fromNative('granted'), StoragePermissionState.granted);
    expect(StoragePermissionState.fromNative('denied'), StoragePermissionState.denied);
    expect(StoragePermissionState.fromNative('permanently_denied'), StoragePermissionState.permanentlyDenied);
    // Anything else must not silently become "granted".
    expect(StoragePermissionState.fromNative(null), StoragePermissionState.unknown);
    expect(StoragePermissionState.fromNative('weird'), StoragePermissionState.unknown);
  });

  test('only a refusal blocks a scan; unknown is not a refusal', () {
    expect(StoragePermissionState.granted.blocksAccess, isFalse);
    expect(StoragePermissionState.unknown.blocksAccess, isFalse);
    expect(StoragePermissionState.denied.blocksAccess, isTrue);
    expect(StoragePermissionState.permanentlyDenied.blocksAccess, isTrue);
  });

  test('state reads the platform channel', () async {
    answer('denied');
    final StoragePermissionService service = StoragePermissionService(isAndroid: () => true);
    expect(await service.state(), StoragePermissionState.denied);

    answer('permanently_denied');
    expect(await service.state(), StoragePermissionState.permanentlyDenied);
  });

  test('request returns what the system answered', () async {
    answer('granted');
    final StoragePermissionService service = StoragePermissionService(isAndroid: () => true);
    expect(await service.request(), StoragePermissionState.granted);
  });

  test('a platform error is unknown, never a block', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async => throw PlatformException(code: 'boom'),
    );
    final StoragePermissionService service = StoragePermissionService(isAndroid: () => true);
    expect(await service.state(), StoragePermissionState.unknown);
  });

  test('off Android there is nothing to ask for', () async {
    final StoragePermissionService service = StoragePermissionService(isAndroid: () => false);
    expect(await service.state(), StoragePermissionState.granted);
    expect(await service.request(), StoragePermissionState.granted);
  });
}
