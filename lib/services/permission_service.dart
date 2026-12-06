import 'package:permission_handler/permission_handler.dart';

/// Requests Location, Camera, Photos/Storage & Notifications on install/launch.
class CaptainPermissionService {
  CaptainPermissionService._();

  static Future<Map<Permission, PermissionStatus>> requestAll() async {
    return await [
      Permission.locationWhenInUse,
      Permission.camera,
      Permission.photos,
      Permission.notification,
    ].request();
  }
}
