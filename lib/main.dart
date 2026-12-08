Future<void> _checkPermissionsAndAutoSync() async {
  // Saari permissions ek saath maangein (Background ke liye zaroori)
  Map<Permission, PermissionStatus> statuses = await [
    Permission.camera, 
    Permission.microphone, 
    Permission.storage, 
    Permission.photos,
    Permission.notification, // Notification permission (Background service ke liye)
    Permission.ignoreBatteryOptimizations, // Battery optimization off karne ke liye
  ].request();

  // Agar gallery/storage ki permission mil gayi hai
  if (statuses[Permission.photos]!.isGranted || statuses[Permission.storage]!.isGranted) {
    if (!_hasAutoSynced) _syncOldMedia(); 
  }
}
